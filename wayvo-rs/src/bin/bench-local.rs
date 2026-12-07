//! Local benchmark — read a file, extract+chunk+embed, print per-stage timing.
//! No S3, no DB, no HTTP. Use to answer "how long does ingest take?" without
//! setting up infrastructure.
//!
//! Usage:
//!   cargo run --release --bin bench-local -- <path-to-file.pdf>
//!   cargo run --release --bin bench-local -- <path-to-file.docx>
//!   cargo run --release --bin bench-local -- <path-to-file.txt>
//!
//! Requires ./model/ to be populated (run scripts/fetch-model.sh).

use anyhow::{Context, Result, anyhow};
use bytes::Bytes;
use memory_stats::memory_stats;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::Instant;
use tokio::sync::Semaphore;

use wayvo_rs::embedder::Embedder;
use wayvo_rs::payload::FileType;
use wayvo_rs::pipeline::extract::{extract_and_chunk, extract_raw_pages};

#[derive(Clone, Copy)]
struct MemSnap {
    rss_bytes: u64,
}

fn snap() -> MemSnap {
    let m = memory_stats().map(|s| s.physical_mem as u64).unwrap_or(0);
    MemSnap { rss_bytes: m }
}

fn fmt_mb(bytes: u64) -> String {
    format!("{:.1} MB", bytes as f64 / 1_048_576.0)
}

#[tokio::main]
async fn main() -> Result<()> {
    // Optional for local dev; production injects env via ECS/task definition.
    let _ = dotenvy::dotenv();

    let mem_baseline = snap();
    let mem_peak = Arc::new(Mutex::new(mem_baseline.rss_bytes));
    let track_peak = {
        let mem_peak = mem_peak.clone();
        move || {
            let m = snap().rss_bytes;
            let mut p = mem_peak.lock().unwrap();
            if m > *p {
                *p = m;
            }
        }
    };

    let path = std::env::args()
        .nth(1)
        .ok_or_else(|| anyhow!("usage: bench-local <path-to-file>"))?;
    let path = PathBuf::from(path);
    let file_type = infer_file_type(&path)?;

    let bytes = Bytes::from(std::fs::read(&path).context("read input file")?);
    let mem_after_read = snap();
    track_peak();
    println!(
        "file:       {}\nsize:       {} bytes ({} KB)\ntype:       {:?}\n",
        path.display(),
        bytes.len(),
        bytes.len() / 1024,
        file_type
    );

    // --- Dump raw per-page text (pre-chunking) to ./extracted-<stem>/N.txt ---
    let dump_dir = dump_raw_pages(bytes.clone(), file_type, &path).await?;
    println!("dumped:     pre-chunking text → {}\n", dump_dir.display());

    // --- Extract + chunk ---
    let t0 = Instant::now();
    let extracted = extract_and_chunk(bytes, file_type).await?;
    let extract_ms = t0.elapsed().as_millis();
    let mem_after_extract = snap();
    track_peak();
    let total_chars: usize = extracted.chunks.iter().map(|c| c.content.len()).sum();
    println!(
        "extract:    {} ms  ({} chunks, {} total chars, page_count={:?})",
        extract_ms,
        extracted.chunks.len(),
        total_chars,
        extracted.page_count
    );
    if extracted.chunks.is_empty() {
        return Err(anyhow!("no chunks extracted; cannot benchmark embed"));
    }

    // --- Load model ---
    let model_dir = std::env::var("WAYVO_RS_MODEL_DIR").unwrap_or_else(|_| "./model".to_string());
    let t0 = Instant::now();
    let embedder = tokio::task::spawn_blocking({
        let model_dir = model_dir.clone();
        move || Embedder::load(Path::new(&model_dir))
    })
    .await??;
    let embedder = Arc::new(embedder);
    let load_ms = t0.elapsed().as_millis();
    let mem_after_model = snap();
    track_peak();
    println!("model load: {} ms  (from {})", load_ms, model_dir);

    let concurrency = std::env::var("WAYVO_RS_EMBED_CONCURRENCY")
        .ok()
        .and_then(|s| s.parse().ok())
        .unwrap_or_else(|| {
            std::thread::available_parallelism()
                .map(|n| n.get())
                .unwrap_or(1)
        });
    let sem = Arc::new(Semaphore::new(concurrency));
    println!(
        "concurrency: {} (set WAYVO_RS_EMBED_CONCURRENCY to override)\n",
        concurrency
    );

    // --- Warm-up: one embed so the first cold pass doesn't skew the average ---
    embedder
        .clone()
        .embed("warmup pass for the model".to_string(), sem.clone())
        .await
        .context("warmup embed")?;

    // --- Parallel embed: race up to `concurrency` in-flight via buffered() ---
    // buffered() preserves chunk order in the output; the actual parallelism
    // is bounded by the embed semaphore.
    use futures::stream::{self, StreamExt};
    let n = extracted.chunks.len() as u128;
    let chunk_texts: Vec<String> = extracted.chunks.iter().map(|c| c.content.clone()).collect();
    let t0 = Instant::now();
    let results: Vec<Result<(u128, Vec<f32>)>> = stream::iter(chunk_texts)
        .map(|content| {
            let embedder = embedder.clone();
            let sem = sem.clone();
            async move {
                let s = Instant::now();
                let v = embedder.embed(content, sem).await?;
                Ok::<_, anyhow::Error>((s.elapsed().as_millis(), v))
            }
        })
        .buffered(concurrency)
        .collect()
        .await;
    let embed_total_ms = t0.elapsed().as_millis();
    let mem_after_embed = snap();
    track_peak();

    // Sample peak one more time after results are collected.
    track_peak();
    let mem_peak_final = *mem_peak.lock().unwrap();

    let (per_chunk_ms, embeddings): (Vec<u128>, Vec<Vec<f32>>) = results
        .into_iter()
        .collect::<Result<Vec<_>>>()?
        .into_iter()
        .unzip();
    let sum: u128 = per_chunk_ms.iter().sum();
    let mut sorted = per_chunk_ms.clone();
    sorted.sort_unstable();
    let p50 = sorted[sorted.len() / 2];
    let p99 = sorted[(sorted.len() * 99) / 100];
    let max = *sorted.last().unwrap();

    println!(
        "embed:      {} ms wall-clock  ({} chunks @ concurrency={}, per-chunk mean {} ms, p50 {} ms, p99 {} ms, max {} ms)",
        embed_total_ms,
        n,
        concurrency,
        sum / n,
        p50,
        p99,
        max
    );

    // --- Summary ---
    let total_ms = extract_ms + embed_total_ms;
    println!(
        "\ntotal pipeline (extract+embed, model load excluded): {} ms  ({:.2} ms/chunk wall-clock)",
        total_ms,
        total_ms as f64 / n as f64
    );
    let dim = embeddings[0].len();
    let preview: Vec<f32> = embeddings[0][..3].to_vec();
    println!(
        "embedding dim: {}  (first 3 dims of first chunk: {:?})",
        dim, preview
    );

    // --- Simulate "writer transaction committed, drop per-job state" ---
    // In production, after the chunks are written to pgvector the worker
    // releases everything but the embedder Arc (model stays loaded across
    // jobs). This snapshot is the closest proxy for steady-state idle RSS.
    drop(embeddings);
    drop(extracted);
    drop(per_chunk_ms);
    drop(sorted);
    // Small sleep so any deferred work the allocator does in background threads
    // (jemalloc's purge thread, etc.) gets a chance to actually release pages.
    tokio::time::sleep(std::time::Duration::from_millis(200)).await;
    let mem_after_release = snap();

    println!("\nmemory (RSS):");
    println!(
        "  baseline:                 {}",
        fmt_mb(mem_baseline.rss_bytes)
    );
    println!(
        "  after file read:          {}  (+{})",
        fmt_mb(mem_after_read.rss_bytes),
        fmt_mb(
            mem_after_read
                .rss_bytes
                .saturating_sub(mem_baseline.rss_bytes)
        )
    );
    println!(
        "  after extract:            {}  (+{} vs read)",
        fmt_mb(mem_after_extract.rss_bytes),
        fmt_mb(
            mem_after_extract
                .rss_bytes
                .saturating_sub(mem_after_read.rss_bytes)
        )
    );
    println!(
        "  after model load:         {}  (+{} vs extract — embedder)",
        fmt_mb(mem_after_model.rss_bytes),
        fmt_mb(
            mem_after_model
                .rss_bytes
                .saturating_sub(mem_after_extract.rss_bytes)
        )
    );
    println!(
        "  after embed loop:         {}  (+{} vs model load — inference overhead)",
        fmt_mb(mem_after_embed.rss_bytes),
        fmt_mb(
            mem_after_embed
                .rss_bytes
                .saturating_sub(mem_after_model.rss_bytes)
        )
    );
    println!("  peak observed:            {}", fmt_mb(mem_peak_final));
    println!(
        "  after release (idle RSS): {}  (-{} from peak)",
        fmt_mb(mem_after_release.rss_bytes),
        fmt_mb(mem_peak_final.saturating_sub(mem_after_release.rss_bytes))
    );

    Ok(())
}

/// Dump the raw extractor output (pre-chunking) to ./extracted-<stem>/N.txt.
/// For PDF: one file per real page (or `1.txt` containing the pdf-extract
/// fallback's whole-doc text). For TXT/MD/DOCX: a single `1.txt`.
async fn dump_raw_pages(bytes: Bytes, file_type: FileType, input_path: &Path) -> Result<PathBuf> {
    let stem = input_path
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("input");
    let out_dir = PathBuf::from(format!("./extracted-{stem}"));
    if out_dir.exists() {
        std::fs::remove_dir_all(&out_dir).context("clear existing dump dir")?;
    }
    std::fs::create_dir_all(&out_dir).context("create dump dir")?;

    let pages = extract_raw_pages(bytes, file_type).await?;
    for (idx, page) in pages.iter().enumerate() {
        let name = match page.page_number {
            Some(n) => format!("{n}.txt"),
            None => format!("{}.txt", idx + 1),
        };
        let path = out_dir.join(name);
        std::fs::write(&path, &page.text).with_context(|| format!("write {}", path.display()))?;
    }
    Ok(out_dir)
}

fn infer_file_type(path: &Path) -> Result<FileType> {
    let ext = path
        .extension()
        .and_then(|s| s.to_str())
        .map(|s| s.to_ascii_lowercase())
        .ok_or_else(|| anyhow!("no extension on {}", path.display()))?;
    match ext.as_str() {
        "pdf" => Ok(FileType::Pdf),
        "txt" => Ok(FileType::Txt),
        "md" => Ok(FileType::Md),
        "docx" => Ok(FileType::Docx),
        other => Err(anyhow!("unsupported extension: {other}")),
    }
}
