//! Recovery scanner — DB-backed durability for the /ingest pipeline.
//!
//! Runs at process startup (before serving) and every 60s thereafter.
//! Covers two classes of stale rows:
//!   1. `status='processing'` with NULL or expired lease — worker crashed/orphaned.
//!   2. `status='pending'` older than 30s — upload route succeeded, dispatch
//!      never landed (consumer crashed or wayvo-rs was down).
//!
//! Race safety: the CAS UPDATE includes the staleness predicate so a worker
//! that heartbeats between SELECT and CAS keeps its claim, and the
//! `object_generation` read by the SELECT so a row re-approved in between is
//! never dispatched with a stale generation.
//!
//! GCS: the read is pinned to `object_generation` (written by core's
//! scan gate with the `pending` promotion). A row without one is skipped before
//! the CAS — it is never read live.

use anyhow::{Context, Result};
use std::sync::Arc;
use std::time::Duration;
use uuid::Uuid;

use crate::payload::{FileType, IngestPayload};
use crate::pipeline::{IngestJob, spawn_job};
use crate::state::AppState;
use crate::storage::StorageProvider;

const SCAN_INTERVAL: Duration = Duration::from_secs(60);
// LIMIT in Postgres takes bigint (int8) — must be i64.
const SCAN_BATCH: i64 = 32;
const MAX_ATTEMPTS: i32 = 3;

pub fn spawn(state: Arc<AppState>) {
    tokio::spawn(async move {
        loop {
            if let Err(err) = scan_once(&state).await {
                tracing::error!(error = ?err, "recovery scan failed");
            }
            tokio::time::sleep(SCAN_INTERVAL).await;
        }
    });
}

/// Run a single scan pass. Public so the startup sequence can `await` it
/// before opening the HTTP listener.
pub async fn scan_once(state: &Arc<AppState>) -> Result<()> {
    let conn = state.pool.get().await.context("recovery: pool.get")?;

    let rows = conn
        .query(
            // Only scan document types this service can actually (re)process.
            // KB video docs (file_type in mp4/mov/webm/mkv) are owned by core's
            // video processor, which runs its own transcribe → dispatch retry
            // loop with its own lease. Excluding them here prevents this scanner
            // from re-claiming a video row (it would skip on parse_file_type
            // anyway) and avoids per-tick "unknown file_type" warnings.
            "SELECT doc_id, kb_id, file_url, file_type, file_name, created_by,
                    status, processing_attempt_id, processing_attempt_count,
                    object_generation
               FROM cc_kb_documents
              WHERE processing_attempt_count < $1
                AND file_type = ANY(ARRAY['pdf','txt','md','docx'])
                AND (
                  (status = 'processing' AND (processing_lease_until IS NULL OR processing_lease_until < NOW()))
                  OR
                  (status = 'pending' AND created_at < NOW() - INTERVAL '30 seconds')
                )
              ORDER BY created_at ASC
              LIMIT $2",
            &[&MAX_ATTEMPTS, &SCAN_BATCH],
        )
        .await
        .context("recovery: scan SELECT")?;

    if rows.is_empty() {
        return Ok(());
    }

    tracing::info!(candidates = rows.len(), "recovery: candidates found");

    for row in rows {
        let doc_id: Uuid = row.get(0);
        let _status: String = row.get(6);
        let prior_attempt: Option<Uuid> = row.get(7);
        let _count: i32 = row.get(8);
        let object_generation: Option<String> = row.get(9);

        let candidate = Candidate {
            doc_id,
            kb_id: row.get(1),
            file_url: row.get(2),
            file_type: row.get(3),
            file_name: row.get(4),
            created_by: row.get(5),
            object_generation: object_generation.clone(),
        };
        let file_type = candidate.file_type.clone();
        let payload = match build_recovery_payload(
            state.config.storage_provider,
            &state.config.kb_bucket,
            candidate,
        ) {
            Ok(payload) => payload,
            Err(reason) => {
                tracing::warn!(%doc_id, %file_type, "recovery: {reason}; skipping");
                continue;
            }
        };

        let new_attempt = Uuid::new_v4();
        let n = conn
            .execute(
                "UPDATE cc_kb_documents
                    SET status = 'processing',
                        processing_attempt_id = $2,
                        processing_lease_until = NOW() + INTERVAL '5 minutes',
                        processing_attempt_count = processing_attempt_count + 1,
                        updated_at = NOW(),
                        updated_by = 'wayvo-rs:recovery'
                  WHERE doc_id = $1
                    AND processing_attempt_count < $3
                    AND (processing_attempt_id = $4 OR ($4::uuid IS NULL AND processing_attempt_id IS NULL))
                    AND object_generation IS NOT DISTINCT FROM $5
                    AND (
                      (status = 'processing' AND (processing_lease_until IS NULL OR processing_lease_until < NOW()))
                      OR
                      (status = 'pending' AND created_at < NOW() - INTERVAL '30 seconds')
                    )",
                &[
                    &doc_id,
                    &new_attempt,
                    &MAX_ATTEMPTS,
                    &prior_attempt,
                    &object_generation,
                ],
            )
            .await
            .context("recovery: CAS UPDATE")?;

        if n == 0 {
            tracing::debug!(%doc_id, "recovery: lost race; skipping");
            continue;
        }

        tracing::info!(%doc_id, %new_attempt, "recovery: re-claimed and dispatching");
        spawn_job(
            state.clone(),
            IngestJob {
                payload,
                attempt_id: new_attempt,
            },
        );
    }

    Ok(())
}

/// The columns of a recovery candidate needed to rebuild its ingest payload.
struct Candidate {
    doc_id: Uuid,
    kb_id: Uuid,
    file_url: Option<String>,
    file_type: String,
    file_name: String,
    created_by: String,
    object_generation: Option<String>,
}

/// Rebuilds the `/ingest` payload from a DB row, or says why the row must be
/// skipped. Runs before the CAS claim, so a skipped row consumes no attempt.
fn build_recovery_payload(
    provider: StorageProvider,
    kb_bucket: &str,
    row: Candidate,
) -> Result<IngestPayload, &'static str> {
    let file_url = row.file_url.ok_or("row has NULL file_url")?;
    let file_type = parse_file_type(&row.file_type).ok_or("unknown file_type")?;
    if provider.requires_pinned_version() && row.object_generation.is_none() {
        return Err("row has NULL object_generation on a pinned-read provider (never read live)");
    }
    Ok(IngestPayload {
        doc_id: row.doc_id,
        kb_id: row.kb_id,
        s3_bucket: kb_bucket.to_string(),
        s3_key: file_url,
        file_type,
        file_name: row.file_name,
        user_name: row.created_by,
        storage_provider: provider,
        object_generation: row.object_generation,
    })
}

fn parse_file_type(s: &str) -> Option<FileType> {
    match s {
        "pdf" => Some(FileType::Pdf),
        "txt" => Some(FileType::Txt),
        "md" => Some(FileType::Md),
        "docx" => Some(FileType::Docx),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_document_file_types() {
        assert_eq!(parse_file_type("pdf"), Some(FileType::Pdf));
        assert_eq!(parse_file_type("txt"), Some(FileType::Txt));
        assert_eq!(parse_file_type("md"), Some(FileType::Md));
        assert_eq!(parse_file_type("docx"), Some(FileType::Docx));
    }

    fn candidate(file_url: Option<&str>, generation: Option<&str>) -> Candidate {
        Candidate {
            doc_id: Uuid::nil(),
            kb_id: Uuid::nil(),
            file_url: file_url.map(str::to_string),
            file_type: "pdf".into(),
            file_name: "a.pdf".into(),
            created_by: "u".into(),
            object_generation: generation.map(str::to_string),
        }
    }

    #[test]
    fn gcs_recovery_skips_null_generation() {
        let err = build_recovery_payload(StorageProvider::Gcs, "kb", candidate(Some("k"), None))
            .unwrap_err();
        assert!(err.contains("object_generation"), "{err}");
    }

    /// With scanning disabled, core still persists the current generation
    /// (spec §5.2.3). Recovery must pin its read to exactly that value.
    #[test]
    fn gcs_recovery_reads_generation_written_with_scanning_disabled() {
        let p = build_recovery_payload(
            StorageProvider::Gcs,
            "kb",
            candidate(Some("k"), Some("1712")),
        )
        .unwrap();
        assert_eq!(p.storage_provider, StorageProvider::Gcs);
        assert_eq!(p.object_generation.as_deref(), Some("1712"));
        let loc = crate::storage::resolve_location(
            p.storage_provider,
            &p.s3_bucket,
            &p.s3_key,
            p.object_generation.as_deref(),
        )
        .unwrap();
        assert_eq!(loc.version, Some(crate::storage::ObjectVersion::Gcs(1712)));
    }

    #[test]
    fn recovery_skips_null_file_url() {
        assert!(
            build_recovery_payload(StorageProvider::Gcs, "kb", candidate(None, Some("1712")))
                .is_err()
        );
    }

    /// Invariant: KB video docs are owned by core's video processor and must
    /// never be re-claimed by this recovery scanner. Their file_type values
    /// must therefore stay unknown to `parse_file_type` (and excluded by the
    /// scan SELECT's `file_type = ANY(...)` filter). If this list ever needs to
    /// include a video type, revisit `scan_once`'s WHERE clause first.
    #[test]
    fn skips_video_file_types() {
        for ft in ["mp4", "mov", "webm", "mkv"] {
            assert_eq!(parse_file_type(ft), None, "video type {ft} must not parse");
        }
    }
}
