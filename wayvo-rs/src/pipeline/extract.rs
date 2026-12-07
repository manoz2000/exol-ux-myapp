use anyhow::Result;
use bytes::Bytes;

use crate::payload::FileType;
use crate::pipeline::chunker::{ChunkOptions, TextChunk, chunk_text};
use crate::pipeline::{docx, pdf};

pub struct ExtractedChunks {
    pub chunks: Vec<TextChunk>,
    pub page_count: Option<i32>,
}

/// Pre-chunking per-"page" text. For PDFs this is real pages (or one chunk
/// with page_number=None on the pdf-extract fallback). For TXT/MD/DOCX it's
/// a single entry with no page number.
pub struct RawPage {
    pub page_number: Option<i32>,
    pub text: String,
}

/// Debug helper: produce the raw extractor output before the chunker touches it.
/// Used by `bench-local` to dump per-page text to disk.
pub async fn extract_raw_pages(buffer: Bytes, file_type: FileType) -> Result<Vec<RawPage>> {
    match file_type {
        FileType::Pdf => pdf::extract_raw_pages(buffer).await,
        FileType::Docx => Ok(vec![RawPage {
            page_number: None,
            text: docx::extract_raw_text(buffer).await?,
        }]),
        FileType::Txt | FileType::Md => Ok(vec![RawPage {
            page_number: None,
            text: String::from_utf8_lossy(&buffer).into_owned(),
        }]),
    }
}

/// Top-level dispatcher mirroring kb-processor/src/extract.ts.
pub async fn extract_and_chunk(buffer: Bytes, file_type: FileType) -> Result<ExtractedChunks> {
    let opts = ChunkOptions::default();
    match file_type {
        FileType::Pdf => pdf::extract(buffer, opts).await,
        FileType::Docx => docx::extract(buffer, opts).await,
        FileType::Txt | FileType::Md => {
            let text = String::from_utf8_lossy(&buffer).to_string();
            Ok(ExtractedChunks {
                chunks: chunk_text(&text, opts),
                page_count: None,
            })
        }
    }
}
