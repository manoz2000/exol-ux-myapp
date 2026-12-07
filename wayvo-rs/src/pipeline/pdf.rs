//! PDF extraction via `pdfium-render` (Google's PDFium — the engine in Chrome).
//!
//! Pdfium is loaded as a dynamic library at runtime. Search order for the
//! native lib:
//!   1. `WAYVO_RS_PDFIUM_LIB` env var (full path to dylib/so/dll, OR dir
//!      containing the standard-named library)
//!   2. `./lib/` relative to CWD (where `scripts/fetch-pdfium.sh` drops it)
//!   3. system default (`Pdfium::bind_to_system_library`) — e.g. macOS
//!      Homebrew install at `/opt/homebrew/lib/libpdfium.dylib` if present
//!
//! See `scripts/fetch-pdfium.sh` for the platform-appropriate download.

use anyhow::{Context, Result, anyhow};
use bytes::Bytes;
use pdfium_render::prelude::*;
use std::path::Path;
use std::sync::{Mutex, OnceLock};

use crate::pipeline::chunker::{ChunkOptions, chunk_pdf_text};
use crate::pipeline::extract::{ExtractedChunks, RawPage};

/// Pdfium holds a global state per process — load once, share via Mutex.
/// The Mutex protects against concurrent FFI calls, which Pdfium does not
/// guarantee is thread-safe.
static PDFIUM: OnceLock<Mutex<Pdfium>> = OnceLock::new();

fn pdfium() -> Result<&'static Mutex<Pdfium>> {
    if let Some(p) = PDFIUM.get() {
        return Ok(p);
    }
    let bindings = load_pdfium_bindings()?;
    let mutex = Mutex::new(Pdfium::new(bindings));
    let _ = PDFIUM.set(mutex);
    Ok(PDFIUM.get().expect("PDFIUM initialized"))
}

fn load_pdfium_bindings() -> Result<Box<dyn PdfiumLibraryBindings>> {
    // 1. Explicit override via env
    if let Ok(p) = std::env::var("WAYVO_RS_PDFIUM_LIB")
        && let Ok(b) = try_bind(&p)
    {
        tracing::info!(path = %p, "pdfium: bound via WAYVO_RS_PDFIUM_LIB");
        return Ok(b);
    }
    // 2. ./lib/ (where fetch-pdfium.sh drops it)
    if let Ok(b) = try_bind("./lib") {
        tracing::info!("pdfium: bound from ./lib");
        return Ok(b);
    }
    // 3. system library
    match Pdfium::bind_to_system_library() {
        Ok(b) => {
            tracing::info!("pdfium: bound to system library");
            Ok(b)
        }
        Err(err) => Err(anyhow!(
            "pdfium not found. Tried WAYVO_RS_PDFIUM_LIB, ./lib, and system. \
             Run scripts/fetch-pdfium.sh to download the native library. \
             Last error: {err}"
        )),
    }
}

fn try_bind(path: &str) -> Result<Box<dyn PdfiumLibraryBindings>> {
    let p = Path::new(path);
    // If a directory, construct the platform-appropriate filename inside it.
    let lib_path = if p.is_dir() {
        Pdfium::pdfium_platform_library_name_at_path(p)
    } else {
        p.to_path_buf()
    };
    Pdfium::bind_to_library(&lib_path)
        .map_err(|e| anyhow!("bind_to_library({}): {e}", lib_path.display()))
}

pub async fn extract(buffer: Bytes, opts: ChunkOptions) -> Result<ExtractedChunks> {
    tokio::task::spawn_blocking(move || extract_blocking(&buffer, opts))
        .await
        .context("spawn_blocking join failed")?
}

fn extract_blocking(buffer: &[u8], opts: ChunkOptions) -> Result<ExtractedChunks> {
    let pages = extract_pages_blocking(buffer)?;
    let page_count = pages.len() as i32;

    let nonempty: Vec<(i32, String)> = pages
        .into_iter()
        .filter(|(_, t)| !t.trim().is_empty())
        .collect();

    if nonempty.is_empty() {
        // Likely a scanned/image-only PDF. Return empty chunks but preserve
        // page_count so the row UI shows the doc was at least readable.
        return Ok(ExtractedChunks {
            chunks: Vec::new(),
            page_count: Some(page_count),
        });
    }

    Ok(ExtractedChunks {
        chunks: chunk_pdf_text(&nonempty, opts),
        page_count: Some(page_count),
    })
}

/// Pre-chunking per-page extraction (debug helper, used by bench-local).
pub async fn extract_raw_pages(buffer: Bytes) -> Result<Vec<RawPage>> {
    tokio::task::spawn_blocking(move || {
        extract_pages_blocking(&buffer).map(|pages| {
            pages
                .into_iter()
                .map(|(n, text)| RawPage {
                    page_number: Some(n),
                    text,
                })
                .collect()
        })
    })
    .await
    .context("spawn_blocking join failed")?
}

fn extract_pages_blocking(buffer: &[u8]) -> Result<Vec<(i32, String)>> {
    let pdfium = pdfium()?;
    let guard = pdfium
        .lock()
        .map_err(|_| anyhow!("pdfium mutex poisoned"))?;
    let doc = guard
        .load_pdf_from_byte_slice(buffer, None)
        .map_err(|e| anyhow!("pdfium load_pdf_from_byte_slice: {e}"))?;
    let mut out: Vec<(i32, String)> = Vec::new();
    for (idx, page) in doc.pages().iter().enumerate() {
        let page_number = (idx + 1) as i32;
        let text = page.text().map(|t| t.all()).unwrap_or_default();
        out.push((page_number, text));
    }
    Ok(out)
}
