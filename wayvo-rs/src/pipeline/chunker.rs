//! Sliding-window chunker with bounded boundary search.
//!
//! Diverges deliberately from `kb-processor/src/chunker.ts`: overlap is
//! owned by a single layer (this loop, not split-oversize + reassemble), and
//! chunk starts are aligned to heading > paragraph > sentence > whitespace
//! boundaries within a bounded window so we never start a chunk mid-word.
//! See CLAUDE.md "Chunker output" contract.

pub const DEFAULT_CHUNK_SIZE: usize = 2000;
pub const DEFAULT_OVERLAP: usize = 400;

/// Half-width of the window we search around a target position for a better
/// boundary. Roughly 10% of the default chunk size.
const BOUNDARY_WINDOW: usize = 200;

// Scoring constants. A higher-priority kind at modest distance should still
// beat a lower-priority kind at distance 0, but proximity matters: a kind-1
// boundary at distance 0 beats a kind-2 boundary at distance ~20.
const W_HEADING: f64 = 20.0;
const W_PARAGRAPH: f64 = 10.0;
const W_SENTENCE: f64 = 4.0;
const W_WHITESPACE: f64 = 1.0;
const DISTANCE_PENALTY: f64 = 0.05;

#[derive(Debug, Clone, PartialEq)]
pub struct TextChunk {
    pub content: String,
    pub chunk_index: usize,
    pub page_number: Option<i32>,
    pub section_title: Option<String>,
}

#[derive(Debug, Clone, Copy)]
pub struct ChunkOptions {
    pub chunk_size: usize,
    pub overlap: usize,
}

impl Default for ChunkOptions {
    fn default() -> Self {
        Self {
            chunk_size: DEFAULT_CHUNK_SIZE,
            overlap: DEFAULT_OVERLAP,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum BoundaryKind {
    Heading,
    Paragraph,
    Sentence,
    Whitespace,
}

fn kind_weight(k: BoundaryKind) -> f64 {
    match k {
        BoundaryKind::Heading => W_HEADING,
        BoundaryKind::Paragraph => W_PARAGRAPH,
        BoundaryKind::Sentence => W_SENTENCE,
        BoundaryKind::Whitespace => W_WHITESPACE,
    }
}

type Boundaries = Vec<(usize, BoundaryKind)>;
type Headings = Vec<(usize, String)>;

/// A chunk produced by the sliding window along with its (start, end) char
/// positions in the source. Used internally and by tests.
type ChunkSpan = (TextChunk, usize, usize);

struct Source {
    chars: Vec<char>,
    /// (position, kind) — sorted ascending by position. A position here is
    /// where a chunk could *start* (and the previous chunk could *end*).
    boundaries: Boundaries,
    /// (heading_start_position, heading_text) — sorted ascending.
    headings: Headings,
    /// (page_start_position, page_number) — sorted ascending. Empty for text input.
    pages: Vec<(usize, i32)>,
}

impl Source {
    fn new_text(text: &str) -> Self {
        let chars: Vec<char> = text.chars().collect();
        let (boundaries, headings) = build_boundaries(&chars);
        Self {
            chars,
            boundaries,
            headings,
            pages: Vec::new(),
        }
    }

    fn new_pdf(pages_in: &[(i32, String)]) -> Self {
        let mut chars: Vec<char> = Vec::new();
        let mut pages: Vec<(usize, i32)> = Vec::new();
        for (page_num, text) in pages_in {
            if !chars.is_empty() {
                chars.push('\n');
                chars.push('\n');
            }
            pages.push((chars.len(), *page_num));
            for c in text.chars() {
                chars.push(c);
            }
        }
        let (boundaries, headings) = build_boundaries(&chars);
        Self {
            chars,
            boundaries,
            headings,
            pages,
        }
    }

    fn len(&self) -> usize {
        self.chars.len()
    }

    fn slice(&self, start: usize, end: usize) -> String {
        self.chars[start..end].iter().collect()
    }

    fn section_at(&self, pos: usize) -> Option<String> {
        let idx = match self.headings.binary_search_by_key(&pos, |&(p, _)| p) {
            Ok(i) => Some(i),
            Err(0) => None,
            Err(i) => Some(i - 1),
        };
        idx.map(|i| self.headings[i].1.clone())
    }

    fn page_at(&self, pos: usize) -> Option<i32> {
        if self.pages.is_empty() {
            return None;
        }
        let idx = match self.pages.binary_search_by_key(&pos, |&(p, _)| p) {
            Ok(i) => i,
            Err(0) => 0,
            Err(i) => i - 1,
        };
        Some(self.pages[idx].1)
    }
}

fn build_boundaries(chars: &[char]) -> (Boundaries, Headings) {
    let mut boundaries: Boundaries = Vec::new();
    let mut headings: Headings = Vec::new();
    let n = chars.len();

    let mut i = 0;
    while i < n {
        let c = chars[i];
        let at_line_start = i == 0 || chars[i - 1] == '\n';

        // ATX heading: 1-6 `#` followed by space at start of line.
        if at_line_start && c == '#' {
            let mut hashes = 0;
            let mut j = i;
            while j < n && chars[j] == '#' {
                hashes += 1;
                j += 1;
            }
            if (1..=6).contains(&hashes) && j < n && chars[j] == ' ' {
                let text_start = j + 1;
                let mut k = text_start;
                while k < n && chars[k] != '\n' {
                    k += 1;
                }
                let title: String = chars[text_start..k]
                    .iter()
                    .collect::<String>()
                    .trim()
                    .to_string();
                if !title.is_empty() {
                    boundaries.push((i, BoundaryKind::Heading));
                    headings.push((i, title));
                }
            }
        }

        // Paragraph: blank line. Record boundary at the start of the next
        // non-empty content. Pattern: `\n` followed by (zero or more
        // non-newline whitespace) then another `\n`.
        if c == '\n' {
            let mut j = i + 1;
            while j < n && chars[j].is_whitespace() && chars[j] != '\n' {
                j += 1;
            }
            if j < n && chars[j] == '\n' {
                j += 1;
                while j < n && chars[j].is_whitespace() {
                    j += 1;
                }
                if j < n {
                    boundaries.push((j, BoundaryKind::Paragraph));
                }
            }
        }

        // Sentence terminator followed by whitespace. Boundary is the first
        // non-whitespace char after the terminator.
        if (c == '.' || c == '!' || c == '?') && i + 1 < n && chars[i + 1].is_whitespace() {
            let mut j = i + 1;
            while j < n && chars[j].is_whitespace() {
                j += 1;
            }
            if j < n {
                boundaries.push((j, BoundaryKind::Sentence));
            }
        }

        // Whitespace boundary: position just after a whitespace run.
        if c.is_whitespace() && i + 1 < n && !chars[i + 1].is_whitespace() {
            boundaries.push((i + 1, BoundaryKind::Whitespace));
        }

        i += 1;
    }

    boundaries.sort_by_key(|&(p, _)| p);
    // Same-position duplicates are fine — pick_boundary picks the max-scoring one.
    headings.sort_by_key(|&(p, _)| p);
    (boundaries, headings)
}

/// Pick the best boundary in [lo, hi] near `target`. Falls back to `target`
/// (hard cut) if no boundary exists in range.
fn pick_boundary_in(src: &Source, target: usize, lo: usize, hi: usize) -> usize {
    let mut best_score = f64::NEG_INFINITY;
    let mut best_pos = target;

    let start_idx = src.boundaries.partition_point(|&(p, _)| p < lo);
    for &(pos, kind) in &src.boundaries[start_idx..] {
        if pos > hi {
            break;
        }
        let dist = pos.abs_diff(target);
        let score = kind_weight(kind) - DISTANCE_PENALTY * (dist as f64);
        if score > best_score {
            best_score = score;
            best_pos = pos;
        }
    }

    best_pos
}

/// Internal single-pass sliding window. Returns chunks paired with their
/// (start, end) char-positions in the source — the test-only entry points
/// expose the spans; the public API drops them.
fn sliding_window(src: &Source, options: ChunkOptions) -> Vec<ChunkSpan> {
    let len = src.len();
    if len == 0 {
        return Vec::new();
    }

    let chunk_size = options.chunk_size;

    // Degenerate options: emit a single chunk covering everything.
    if chunk_size <= 1 {
        let content = src.slice(0, len).trim().to_string();
        if content.is_empty() {
            return Vec::new();
        }
        return vec![(
            TextChunk {
                content,
                chunk_index: 0,
                page_number: src.page_at(0),
                section_title: src.section_at(0),
            },
            0,
            len,
        )];
    }

    let effective_overlap = options.overlap.min(chunk_size - 1);

    let mut out: Vec<ChunkSpan> = Vec::new();
    let mut start = 0usize;
    let mut first_new_content = 0usize;
    let mut chunk_index = 0usize;

    loop {
        let target_end = (start + chunk_size).min(len);
        let end = if target_end >= len {
            len
        } else {
            let lo = target_end.saturating_sub(BOUNDARY_WINDOW).max(start + 1);
            let pick = pick_boundary_in(src, target_end, lo, target_end);
            pick.max(start + 1).min(len)
        };

        let content = src.slice(start, end).trim().to_string();
        if !content.is_empty() {
            out.push((
                TextChunk {
                    content,
                    chunk_index,
                    page_number: src.page_at(first_new_content),
                    section_title: src.section_at(first_new_content),
                },
                start,
                end,
            ));
            chunk_index += 1;
        }

        if end >= len {
            break;
        }

        let target_start = end.saturating_sub(effective_overlap);
        // Search forward, but never past `end` — that would skip source content.
        let hi = target_start.saturating_add(BOUNDARY_WINDOW).min(end);
        let lo = target_start;
        let pick = pick_boundary_in(src, target_start, lo, hi);
        let next_start = pick.max(start + 1).min(end);

        first_new_content = end;
        start = next_start;
    }

    out
}

/// Splits paragraph-formatted text into overlapping chunks with markdown
/// section-heading tracking.
pub fn chunk_text(text: &str, options: ChunkOptions) -> Vec<TextChunk> {
    if text.trim().is_empty() {
        return Vec::new();
    }
    let src = Source::new_text(text);
    sliding_window(&src, options)
        .into_iter()
        .map(|(c, _, _)| c)
        .collect()
}

/// Page-aware chunker for PDF input.
pub fn chunk_pdf_text(pages: &[(i32, String)], options: ChunkOptions) -> Vec<TextChunk> {
    if pages.iter().all(|(_, t)| t.trim().is_empty()) {
        return Vec::new();
    }
    let src = Source::new_pdf(pages);
    sliding_window(&src, options)
        .into_iter()
        .map(|(c, _, _)| c)
        .collect()
}

#[cfg(test)]
pub(crate) fn chunk_text_with_spans(text: &str, options: ChunkOptions) -> Vec<ChunkSpan> {
    if text.trim().is_empty() {
        return Vec::new();
    }
    let src = Source::new_text(text);
    sliding_window(&src, options)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn opts(size: usize, overlap: usize) -> ChunkOptions {
        ChunkOptions {
            chunk_size: size,
            overlap,
        }
    }

    fn unique_tokens(n: usize) -> String {
        let mut s = String::new();
        for i in 0..n {
            if i > 0 {
                s.push(' ');
            }
            s.push_str(&format!("w{:05}", i));
        }
        s
    }

    // ----- ported tests (kept) -----

    #[test]
    fn empty_returns_empty() {
        assert!(chunk_text("", ChunkOptions::default()).is_empty());
        assert!(chunk_text("   \n\n  ", ChunkOptions::default()).is_empty());
    }

    #[test]
    fn keeps_previous_chunk_labeled_with_its_own_section_after_heading_transition() {
        let big = "lorem ".repeat(40); // 240 chars
        let text = format!("# Old\n\n{big}\n\n{big}\n\n# New\n\n{big}");
        let chunks = chunk_text(&text, opts(600, 0));
        assert!(
            chunks.len() >= 2,
            "expected at least 2 chunks, got {}",
            chunks.len()
        );
        assert_eq!(chunks[0].section_title.as_deref(), Some("Old"));
        assert!(
            chunks
                .iter()
                .any(|c| c.section_title.as_deref() == Some("New"))
        );
    }

    #[test]
    fn splits_single_paragraph_exceeding_chunk_size() {
        let oversize = "a".repeat(5001);
        let chunks = chunk_text(&oversize, opts(2000, 0));
        assert!(chunks.len() > 1, "expected oversize paragraph to be split");
        for c in &chunks {
            assert!(
                c.content.chars().count() <= 2000,
                "chunk too large: {}",
                c.content.chars().count()
            );
        }
    }

    #[test]
    fn respects_chunk_size_across_normal_paragraphs() {
        let para = "word ".repeat(30); // 150 chars
        let text = (0..20)
            .map(|_| para.clone())
            .collect::<Vec<_>>()
            .join("\n\n");
        let chunks = chunk_text(&text, opts(500, 0));
        for c in &chunks {
            assert!(
                c.content.chars().count() <= 600,
                "chunk too large: {}",
                c.content.chars().count()
            );
        }
    }

    #[test]
    fn pdf_splits_single_page_exceeding_chunk_size() {
        let oversize = "b".repeat(5001);
        let chunks = chunk_pdf_text(&[(1, oversize)], opts(2000, 0));
        assert!(chunks.len() > 1);
        for c in &chunks {
            assert_eq!(c.page_number, Some(1));
            assert!(c.content.chars().count() <= 2000);
        }
    }

    #[test]
    fn pdf_assigns_page_numbers_based_on_starting_page() {
        let chunks = chunk_pdf_text(
            &[(1, "a".repeat(1500)), (2, "b".repeat(1500))],
            opts(2000, 0),
        );
        assert!(chunks.len() >= 2);
        assert_eq!(chunks[0].page_number, Some(1));
        assert_eq!(chunks[1].page_number, Some(2));
    }

    #[test]
    fn chunker_terminates_on_no_whitespace() {
        let s = "x".repeat(10_000);
        let chunks = chunk_text(&s, opts(1000, 200));
        assert!(!chunks.is_empty());
        for c in &chunks {
            assert!(c.content.chars().count() <= 1000 + BOUNDARY_WINDOW);
        }
    }

    // ----- new tests for the sliding-window fix -----

    #[test]
    fn no_chunk_starts_mid_word() {
        let text = unique_tokens(1000); // ~6 chars * 1000 = 6 KB
        let spans = chunk_text_with_spans(&text, opts(2000, 400));
        let chars: Vec<char> = text.chars().collect();
        assert!(spans.len() >= 3);
        for (chunk, start, _end) in spans.iter().skip(1) {
            assert!(
                *start > 0,
                "chunk {} has start 0 but is not chunk 0",
                chunk.chunk_index
            );
            assert!(
                chars[*start - 1].is_whitespace(),
                "chunk {} starts mid-word at pos {}: '{}...'",
                chunk.chunk_index,
                start,
                chunk.content.chars().take(40).collect::<String>(),
            );
        }
    }

    #[test]
    fn chunk_sizes_stay_bounded_with_overlap() {
        let text = unique_tokens(1000);
        let chunks = chunk_text(&text, opts(2000, 400));
        for c in &chunks {
            assert!(
                c.content.chars().count() <= 2000 + BOUNDARY_WINDOW,
                "chunk {} too large: {}",
                c.chunk_index,
                c.content.chars().count(),
            );
        }
    }

    #[test]
    fn starts_monotonic_in_source_order() {
        let text = unique_tokens(1000);
        let spans = chunk_text_with_spans(&text, opts(2000, 400));
        for w in spans.windows(2) {
            let (_, s_a, e_a) = w[0];
            let (_, s_b, e_b) = w[1];
            assert!(s_b > s_a, "starts not monotonic: {} <= {}", s_b, s_a);
            assert!(e_b > e_a, "ends not monotonic: {} <= {}", e_b, e_a);
        }
    }

    #[test]
    fn overlap_appears_at_most_in_neighbors() {
        // No unique token should appear in three or more consecutive chunks.
        let text = unique_tokens(1000);
        let chunks = chunk_text(&text, opts(2000, 400));
        for token_i in 0..1000 {
            let token = format!("w{:05}", token_i);
            let mut run = 0;
            let mut max_run = 0;
            for c in &chunks {
                if c.content.contains(&token) {
                    run += 1;
                    if run > max_run {
                        max_run = run;
                    }
                } else {
                    run = 0;
                }
            }
            assert!(
                max_run <= 2,
                "token {} appears in {} consecutive chunks",
                token,
                max_run
            );
        }
    }

    #[test]
    fn overlap_present_and_bounded() {
        let text = unique_tokens(1000);
        let spans = chunk_text_with_spans(&text, opts(2000, 400));
        assert!(spans.len() >= 2);
        for w in spans.windows(2) {
            let (_, _, end_a) = w[0];
            let (_, start_b, _) = w[1];
            assert!(
                start_b <= end_a,
                "no overlap between chunks: end_a={}, start_b={}",
                end_a,
                start_b,
            );
            let overlap = end_a - start_b;
            assert!(
                overlap <= 400 + BOUNDARY_WINDOW,
                "overlap too large: {} (cap {})",
                overlap,
                400 + BOUNDARY_WINDOW
            );
        }
    }

    #[test]
    fn prefers_sentence_boundary_when_in_window() {
        // Construct text where target_end ≈ 100 lies near both a whitespace
        // (many) and a sentence terminator. Use small chunk_size to make the
        // window arithmetic manageable.
        // Body: 20 words = "word " * 20 = 100 chars, then ". " then more words.
        let body = "word ".repeat(20); // 100 chars: "word word ... word "
        let extra = "more word here";
        let text = format!("{body}. {extra}"); // sentence terminator at pos 100
        // Force the cut to land near position 100 with a tight window.
        // chunk_size = 102, BOUNDARY_WINDOW = 200 (constant). So lo = 0, hi = 102.
        // Many whitespace candidates near pos 100; sentence boundary at pos
        // 102 (start of "more"). At target=102, sentence at 102 scores
        // W_SENTENCE = 4; nearest whitespace at pos 100 scores 1 - 0.05*2 = 0.9.
        // Sentence wins.
        let spans = chunk_text_with_spans(&text, opts(102, 0));
        assert!(spans.len() >= 2);
        let (_, _, end_0) = spans[0];
        assert_eq!(
            end_0, 102,
            "expected cut at sentence boundary (pos 102), got {}",
            end_0
        );
    }

    #[test]
    fn falls_back_to_whitespace_when_sentence_far() {
        // Long body of unique tokens with no sentence terminator anywhere in
        // the backward window. Cut should land on whitespace, not on a
        // distant sentence boundary.
        let body = unique_tokens(500); // ~3000 chars of "wNNNNN " tokens, no punctuation
        let spans = chunk_text_with_spans(&body, opts(1000, 0));
        assert!(spans.len() >= 2);
        let (_, _, end_0) = spans[0];
        let chars: Vec<char> = body.chars().collect();
        // End should land on or just past a whitespace (whitespace boundary
        // semantics: position right after whitespace run).
        assert!((1000 - BOUNDARY_WINDOW..=1000).contains(&end_0));
        assert!(
            chars[end_0 - 1].is_whitespace()
                || chars[end_0].is_whitespace()
                || end_0 == chars.len(),
            "end did not land on whitespace boundary: pos {}",
            end_0
        );
    }

    #[test]
    fn paragraph_boundary_far_loses_to_sentence_close() {
        // Paragraph break far from target; sentence terminator close to target.
        // Scoring: paragraph(10) - 0.05*180 = 1.0. Sentence(4) - 0.05*5 = 3.75.
        // Sentence wins.
        // Layout: paragraph break at pos ~120 (target_end - 180), sentence at
        // pos ~295 (target_end - 5), target_end = 300.
        let part_a = "x".repeat(118); // 0..118
        let part_b = "y ".repeat(85); // 120..290 (170 chars), ends mid
        // We need: "\n\n" at pos 118-119, then 170 chars of body, then ". " then more.
        // After "\n\n" (positions 118, 119), paragraph boundary at pos 120.
        // Then body of ~175 chars, then ". " (sentence terminator + space).
        let body = "y ".repeat(88); // 176 chars
        let tail = "more text here and more text and more text here and more";
        let text = format!("{part_a}\n\n{body}. {tail}");
        // pos: 0..117 = "x" * 118 (118 chars: 0-117).
        // pos 118 = '\n', pos 119 = '\n', pos 120 = paragraph boundary (start of body).
        // body is 176 chars: 120..296. pos 296 = '.', pos 297 = ' ',
        // pos 298 = sentence boundary (start of "more").
        let _ = part_b;
        let spans = chunk_text_with_spans(&text, opts(298, 0));
        assert!(spans.len() >= 2);
        let (_, _, end_0) = spans[0];
        // Expect sentence (pos 298) to win over paragraph (pos 120).
        assert_eq!(
            end_0, 298,
            "expected close-sentence to win; got {} (paragraph at 120)",
            end_0
        );
    }

    #[test]
    fn pdf_page_number_uses_first_non_overlap_content() {
        // Two pages, sized so chunk N straddles the page boundary, with
        // overlap > 0 so the overlap region reaches back into page 1.
        let page1 = unique_tokens(300); // ~1800 chars
        let page2 = unique_tokens(300);
        let chunks = chunk_pdf_text(&[(1, page1), (2, page2)], opts(2000, 400));
        // At least two chunks; the first should be page 1 (first_new_content=0).
        assert!(chunks.len() >= 2);
        assert_eq!(chunks[0].page_number, Some(1));
        // The last chunk's first non-overlap content is on page 2.
        let last = chunks.last().unwrap();
        assert_eq!(
            last.page_number,
            Some(2),
            "last chunk's page_number should be 2 (first new content is page 2)"
        );
    }

    #[test]
    fn heading_transition_starts_new_section_chunk() {
        let body1 = "lorem ".repeat(250); // 1500 chars
        let body2 = "ipsum ".repeat(250); // 1500 chars
        let text = format!("# Old\n\n{body1}\n\n# New\n\n{body2}");
        let chunks = chunk_text(&text, opts(2000, 400));
        assert!(
            chunks
                .iter()
                .any(|c| c.section_title.as_deref() == Some("New")),
            "expected at least one chunk with section 'New'"
        );
        assert_eq!(chunks[0].section_title.as_deref(), Some("Old"));
    }

    #[test]
    fn pathological_options_terminate() {
        // overlap >= chunk_size
        let text = unique_tokens(200);
        let chunks = chunk_text(&text, opts(2000, 5000));
        assert!(!chunks.is_empty());
        // chunk_size <= 1 → single-chunk degenerate output
        let chunks2 = chunk_text(&text, opts(1, 0));
        assert_eq!(chunks2.len(), 1);
        assert!(chunks2[0].content.contains("w00000"));
    }
}
