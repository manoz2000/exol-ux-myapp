//! POST /ingest        — validation gate + 202.
//! POST /process-sync  — same gate, runs inline, returns 200 with final row.
//! GET  /ingest/status/:docId — read-only status poll.

use axum::Json;
use axum::extract::{Path, State};
use axum::http::StatusCode;
use chrono::{DateTime, Utc};
use serde::Serialize;
use std::sync::Arc;
use uuid::Uuid;

use crate::error::{AppError, AppResult};
use crate::payload::{IngestPayload, IngestResponse};
use crate::pipeline::{IngestJob, spawn_job};
use crate::state::AppState;
use crate::storage::{StorageProvider, resolve_location};

/// Storage checks that need no DB: the payload must name the provider this
/// service is configured for (a mismatch means core and wayvo-rs disagree, and
/// picking one would read the wrong store), and it must carry a valid GCS
/// generation — a missing one is refused, never read live. Runs before the claim,
/// so a rejected payload leaves the row `pending`.
pub(crate) fn check_ingest_storage(
    configured: StorageProvider,
    payload: &IngestPayload,
) -> Result<(), String> {
    if payload.storage_provider != configured {
        return Err(format!(
            "storageProvider '{}' does not match WAYVO_STORAGE_PROVIDER '{}'",
            payload.storage_provider.as_str(),
            configured.as_str()
        ));
    }
    resolve_location(
        configured,
        &payload.s3_bucket,
        &payload.s3_key,
        payload.object_generation.as_deref(),
    )
    .map(|_| ())
}

/// The payload's version must be exactly the one core's scan gate approved.
pub(crate) fn version_matches_approval(
    provider: StorageProvider,
    approved: Option<&str>,
    requested: Option<&str>,
) -> bool {
    !provider.requires_pinned_version() || (approved.is_some() && approved == requested)
}

/// Validation gate. Verifies the row exists, kbId/s3Key match (and
/// objectGeneration matches the row's `object_generation` exactly), status is
/// retryable, then atomically transitions to processing with a fresh
/// attempt_id + 5-minute lease. Returns the new attempt_id on success.
async fn claim_attempt(state: &Arc<AppState>, payload: &IngestPayload) -> AppResult<Uuid> {
    let mut conn = state
        .pool
        .get()
        .await
        .map_err(|e| AppError::Internal(anyhow::anyhow!("pool.get: {e}")))?;
    let txn = conn
        .transaction()
        .await
        .map_err(|e| AppError::Internal(anyhow::anyhow!("begin: {e}")))?;

    let row = txn
        .query_opt(
            "SELECT kb_id, file_url, status, object_generation
               FROM cc_kb_documents WHERE doc_id = $1 FOR UPDATE",
            &[&payload.doc_id],
        )
        .await
        .map_err(|e| AppError::Internal(anyhow::anyhow!("select: {e}")))?;
    let Some(row) = row else {
        return Err(AppError::NotFound);
    };

    let kb_id: Uuid = row.get(0);
    let file_url: Option<String> = row.get(1);
    let status: String = row.get(2);
    let object_generation: Option<String> = row.get(3);

    if kb_id != payload.kb_id {
        return Err(AppError::BadRequest("kbId does not match document".into()));
    }
    match file_url.as_deref() {
        Some(url) if url == payload.s3_key => {}
        _ => {
            return Err(AppError::BadRequest(
                "s3Key does not match document file_url".into(),
            ));
        }
    }
    // /ingest and the recovery scanner must read the same approved bytes.
    if !version_matches_approval(
        state.config.storage_provider,
        object_generation.as_deref(),
        payload.object_generation.as_deref(),
    ) {
        return Err(AppError::BadRequest(
            "objectGeneration does not match document object_generation".into(),
        ));
    }
    if status != "pending" && status != "error" {
        return Err(AppError::Conflict(format!(
            "document status is '{status}' — only 'pending' or 'error' rows can be (re)ingested"
        )));
    }

    let attempt_id = Uuid::new_v4();
    txn.execute(
        "UPDATE cc_kb_documents
            SET status = 'processing',
                processing_attempt_id = $2,
                processing_lease_until = NOW() + INTERVAL '5 minutes',
                processing_attempt_count = 1,
                updated_at = NOW(),
                updated_by = $3,
                error_message = NULL
          WHERE doc_id = $1",
        &[&payload.doc_id, &attempt_id, &payload.user_name],
    )
    .await
    .map_err(|e| AppError::Internal(anyhow::anyhow!("claim update: {e}")))?;

    txn.commit()
        .await
        .map_err(|e| AppError::Internal(anyhow::anyhow!("commit: {e}")))?;

    Ok(attempt_id)
}

pub async fn handler_async(
    State(state): State<Arc<AppState>>,
    Json(payload): Json<IngestPayload>,
) -> AppResult<(StatusCode, Json<IngestResponse>)> {
    require_embed(&state)?;
    check_ingest_storage(state.config.storage_provider, &payload).map_err(AppError::BadRequest)?;
    let attempt_id = claim_attempt(&state, &payload).await?;
    spawn_job(
        state.clone(),
        IngestJob {
            payload: payload.clone(),
            attempt_id,
        },
    );
    Ok((
        StatusCode::ACCEPTED,
        Json(IngestResponse {
            doc_id: payload.doc_id,
            status: "processing",
        }),
    ))
}

#[derive(Serialize)]
pub struct ProcessSyncResponse {
    #[serde(rename = "docId")]
    pub doc_id: Uuid,
    pub status: String,
    #[serde(rename = "errorMessage", skip_serializing_if = "Option::is_none")]
    pub error_message: Option<String>,
    #[serde(rename = "pageCount", skip_serializing_if = "Option::is_none")]
    pub page_count: Option<i32>,
}

pub async fn handler_sync(
    State(state): State<Arc<AppState>>,
    Json(payload): Json<IngestPayload>,
) -> AppResult<(StatusCode, Json<ProcessSyncResponse>)> {
    require_embed(&state)?;
    check_ingest_storage(state.config.storage_provider, &payload).map_err(AppError::BadRequest)?;
    let attempt_id = claim_attempt(&state, &payload).await?;

    let job = IngestJob {
        payload: payload.clone(),
        attempt_id,
    };

    // Run inline rather than spawning. Errors are caught and surfaced via the
    // final row status — return 200 either way, matching the core upload route's
    // current synchronous behavior.
    let _ = crate::pipeline::writer::run_pipeline(&state, job).await;

    let conn = state
        .pool
        .get()
        .await
        .map_err(|e| AppError::Internal(anyhow::anyhow!("pool.get: {e}")))?;
    let row = conn
        .query_one(
            "SELECT status, error_message, page_count FROM cc_kb_documents WHERE doc_id = $1",
            &[&payload.doc_id],
        )
        .await
        .map_err(|e| AppError::Internal(anyhow::anyhow!("select final: {e}")))?;
    let status: String = row.get(0);
    let error_message: Option<String> = row.get(1);
    let page_count: Option<i32> = row.get(2);

    Ok((
        StatusCode::OK,
        Json(ProcessSyncResponse {
            doc_id: payload.doc_id,
            status,
            error_message,
            page_count,
        }),
    ))
}

fn require_embed(state: &Arc<AppState>) -> AppResult<()> {
    if state.embedder.is_some() {
        Ok(())
    } else {
        Err(AppError::ModelNotReady)
    }
}

/// GET /ingest/status/:docId — read-only status poll.
///
/// Returns the current row state plus the lease/attempt columns so callers
/// can distinguish "still working" from "abandoned, about to be reaped".
/// Auth via Bearer token, same as the other ingest routes. Note this does
/// NOT enforce KB-level permissions — anyone with the wayvo-rs token can
/// see status for any docId. The TS-side core/UI polling endpoint enforces
/// KB-membership auth before forwarding here; this route is the lower layer.
#[derive(Serialize)]
pub struct StatusResponse {
    #[serde(rename = "docId")]
    pub doc_id: Uuid,
    pub status: String,
    #[serde(rename = "errorMessage", skip_serializing_if = "Option::is_none")]
    pub error_message: Option<String>,
    #[serde(rename = "pageCount", skip_serializing_if = "Option::is_none")]
    pub page_count: Option<i32>,
    #[serde(rename = "processingAttemptCount")]
    pub processing_attempt_count: i32,
    #[serde(
        rename = "processingLeaseUntil",
        skip_serializing_if = "Option::is_none"
    )]
    pub processing_lease_until: Option<DateTime<Utc>>,
    #[serde(rename = "updatedAt")]
    pub updated_at: DateTime<Utc>,
}

pub async fn handler_status(
    State(state): State<Arc<AppState>>,
    Path(doc_id): Path<Uuid>,
) -> AppResult<Json<StatusResponse>> {
    let conn = state
        .pool
        .get()
        .await
        .map_err(|e| AppError::Internal(anyhow::anyhow!("pool.get: {e}")))?;
    let row = conn
        .query_opt(
            "SELECT doc_id, status, error_message, page_count,
                    processing_attempt_count, processing_lease_until, updated_at
               FROM cc_kb_documents
              WHERE doc_id = $1",
            &[&doc_id],
        )
        .await
        .map_err(|e| AppError::Internal(anyhow::anyhow!("select status: {e}")))?;
    let Some(row) = row else {
        return Err(AppError::NotFound);
    };
    Ok(Json(StatusResponse {
        doc_id: row.get(0),
        status: row.get(1),
        error_message: row.get(2),
        page_count: row.get(3),
        processing_attempt_count: row.get(4),
        processing_lease_until: row.get(5),
        updated_at: row.get(6),
    }))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::payload::FileType;
    use crate::storage::ObjectVersion;

    fn payload(provider: StorageProvider, generation: Option<&str>) -> IngestPayload {
        IngestPayload {
            doc_id: Uuid::nil(),
            kb_id: Uuid::nil(),
            s3_bucket: "kb-bucket".into(),
            s3_key: "kb/kb-1/doc-1/a.pdf".into(),
            file_type: FileType::Pdf,
            file_name: "a.pdf".into(),
            user_name: "u".into(),
            storage_provider: provider,
            object_generation: generation.map(str::to_string),
        }
    }

    #[test]
    fn gcs_refuses_a_null_generation() {
        let err = check_ingest_storage(StorageProvider::Gcs, &payload(StorageProvider::Gcs, None))
            .unwrap_err();
        assert!(err.contains("objectGeneration is required"), "{err}");
    }

    #[test]
    fn gcs_refuses_a_malformed_generation() {
        for bad in ["", "abc", "0", "-5", "2026-09-27T10:11:12Z"] {
            assert!(
                check_ingest_storage(
                    StorageProvider::Gcs,
                    &payload(StorageProvider::Gcs, Some(bad))
                )
                .is_err(),
                "{bad:?}"
            );
        }
    }

    /// Core resolves and dispatches the current generation even with scanning
    /// disabled (spec §5.2.3); /ingest must accept it and pin the read to it.
    #[test]
    fn gcs_ingest_pins_generation_written_with_scanning_disabled() {
        let p = payload(StorageProvider::Gcs, Some("1712"));
        assert!(check_ingest_storage(StorageProvider::Gcs, &p).is_ok());
        let loc = resolve_location(
            p.storage_provider,
            &p.s3_bucket,
            &p.s3_key,
            p.object_generation.as_deref(),
        )
        .unwrap();
        assert_eq!(loc.version, Some(ObjectVersion::Gcs(1712)));
    }

    #[test]
    fn approved_generation_must_match_exactly() {
        let provider = StorageProvider::Gcs;
        assert!(version_matches_approval(provider, Some("v1"), Some("v1")));
        assert!(!version_matches_approval(provider, Some("v1"), Some("v2")));
        assert!(!version_matches_approval(provider, None, Some("v1")));
        assert!(!version_matches_approval(provider, Some("v1"), None));
        assert!(!version_matches_approval(provider, None, None));
    }
}
