use anyhow::{Context, Result};
use bytes::Bytes;
use std::io::Read;

use crate::pipeline::chunker::{ChunkOptions, chunk_text};
use crate::pipeline::extract::ExtractedChunks;

/// Pre-chunking whole-document text (debug helper, used by bench-local).
pub async fn extract_raw_text(buffer: Bytes) -> Result<String> {
    tokio::task::spawn_blocking(move || extract_raw_text_blocking(&buffer))
        .await
        .context("spawn_blocking join failed")?
}

fn extract_raw_text_blocking(buffer: &[u8]) -> Result<String> {
    let cursor = std::io::Cursor::new(buffer);
    let mut zip = zip::ZipArchive::new(cursor).context("docx zip parse failed")?;
    let mut xml = String::new();
    {
        let mut file = zip
            .by_name("word/document.xml")
            .context("docx missing word/document.xml")?;
        file.read_to_string(&mut xml)
            .context("docx document.xml read failed")?;
    }
    Ok(extract_text_from_wordml(&xml))
}

/// Extract text from a DOCX. We avoid `docx-rs` (heavy, sometimes mismatched
/// schemas) and parse `word/document.xml` directly — DOCX is a zip of XML.
pub async fn extract(buffer: Bytes, opts: ChunkOptions) -> Result<ExtractedChunks> {
    tokio::task::spawn_blocking(move || extract_blocking(&buffer, opts))
        .await
        .context("spawn_blocking join failed")?
}

fn extract_blocking(buffer: &[u8], opts: ChunkOptions) -> Result<ExtractedChunks> {
    let cursor = std::io::Cursor::new(buffer);
    let mut zip = zip::ZipArchive::new(cursor).context("docx zip parse failed")?;
    let mut xml = String::new();
    {
        let mut file = zip
            .by_name("word/document.xml")
            .context("docx missing word/document.xml")?;
        file.read_to_string(&mut xml)
            .context("docx document.xml read failed")?;
    }

    let text = extract_text_from_wordml(&xml);
    if text.trim().is_empty() {
        return Ok(ExtractedChunks {
            chunks: Vec::new(),
            page_count: None,
        });
    }

    Ok(ExtractedChunks {
        chunks: chunk_text(&text, opts),
        page_count: None,
    })
}

/// Pull text out of a WordprocessingML document. We concatenate text inside
/// `<w:t>` elements and insert a blank line between paragraphs (`<w:p>`).
/// Quick-and-dirty, but sufficient for chunker input.
fn extract_text_from_wordml(xml: &str) -> String {
    use quick_xml::escape::resolve_predefined_entity;
    use quick_xml::events::Event;
    use quick_xml::reader::Reader;

    let mut reader = Reader::from_str(xml);
    reader.config_mut().trim_text(false);

    let mut out = String::new();
    let mut current_para = String::new();
    let mut in_text = false;

    loop {
        match reader.read_event() {
            Ok(Event::Start(e)) => {
                if e.name().local_name().as_ref() == "t" {
                    in_text = true;
                }
            }
            Ok(Event::End(e)) => match e.name().local_name().as_ref() {
                "t" => in_text = false,
                "p" => {
                    // Paragraph break.
                    let para = current_para.trim_end_matches(' ').to_string();
                    if !para.is_empty() {
                        if !out.is_empty() {
                            out.push_str("\n\n");
                        }
                        out.push_str(&para);
                    }
                    current_para.clear();
                }
                "br" | "tab" => current_para.push(' '),
                _ => {}
            },
            Ok(Event::Text(t)) => {
                if in_text {
                    current_para.push_str(&t.xml10_content());
                }
            }
            // `&amp;`, `&#233;` etc. arrive as their own events between Text events.
            Ok(Event::GeneralRef(r)) => {
                if in_text {
                    if let Ok(Some(ch)) = r.resolve_char_ref() {
                        current_para.push(ch);
                    } else if let Some(s) = resolve_predefined_entity(&r) {
                        current_para.push_str(s);
                    }
                }
            }
            Ok(Event::Empty(e)) => {
                if matches!(e.name().local_name().as_ref(), "br" | "tab") {
                    current_para.push(' ');
                }
            }
            Ok(Event::Eof) => break,
            Ok(_) => {}
            Err(err) => {
                tracing::warn!(error = ?err, "docx xml parse error, returning best-effort text");
                break;
            }
        }
    }

    // Flush trailing paragraph if any
    let para = current_para.trim_end_matches(' ').to_string();
    if !para.is_empty() {
        if !out.is_empty() {
            out.push_str("\n\n");
        }
        out.push_str(&para);
    }

    out
}

#[cfg(test)]
mod tests {
    use super::extract_text_from_wordml;

    fn doc(body: &str) -> String {
        format!(
            r#"<?xml version="1.0" encoding="UTF-8"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>{body}</w:body></w:document>"#
        )
    }

    #[test]
    fn paragraphs_are_separated_by_blank_lines() {
        let xml = doc(
            "<w:p><w:r><w:t>First</w:t></w:r><w:r><w:t xml:space=\"preserve\"> para</w:t></w:r></w:p>\
             <w:p><w:r><w:t>Second</w:t></w:r></w:p>",
        );
        assert_eq!(extract_text_from_wordml(&xml), "First para\n\nSecond");
    }

    #[test]
    fn breaks_and_tabs_become_spaces() {
        let xml = doc("<w:p><w:r><w:t>a</w:t><w:br/><w:t>b</w:t><w:tab/><w:t>c</w:t></w:r></w:p>");
        assert_eq!(extract_text_from_wordml(&xml), "a b c");
    }

    #[test]
    fn text_outside_w_t_is_ignored() {
        let xml = doc(
            "<w:p><w:pPr><w:pStyle w:val=\"Heading1\"/></w:pPr><w:r><w:t>kept</w:t></w:r></w:p>",
        );
        assert_eq!(extract_text_from_wordml(&xml), "kept");
    }

    #[test]
    fn entity_and_char_references_are_decoded() {
        let xml =
            doc("<w:p><w:r><w:t>Tom &amp; Jerry &lt;3 caf&#233; &#x2014; end</w:t></w:r></w:p>");
        assert_eq!(extract_text_from_wordml(&xml), "Tom & Jerry <3 café — end");
    }
}
