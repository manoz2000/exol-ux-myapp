//! POST /video/embeddings — embed pre-chunked transcript text from core.

use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use std::sync::Arc;
use uuid::Uuid;

use crate::error::{AppError, AppResult};
use crate::payload::{VideoEmbeddingsPayload, VideoEmbeddingsResponse};
use crate::pipeline::video;
use crate::state::AppState;

fn require_embed(state: &Arc<AppState>) -> AppResult<()> {
    if state.embedder.is_some() {
        Ok(())
    } else {
        Err(AppError::ModelNotReady)
    }
}

async fn verify_video_doc(
    state: &Arc<AppState>,
    payload: &VideoEmbeddingsPayload,
) -> AppResult<()> {
    let conn = state
        .pool
        .get()
        .await
        .map_err(|e| AppError::Internal(anyhow::anyhow!("pool.get: {e}")))?;
    let row = conn
        .query_opt(
            "SELECT kb_id, status, processing_attempt_id FROM cc_kb_documents WHERE doc_id = $1",
            &[&payload.doc_id],
        )
        .await
        .map_err(|e| AppError::Internal(anyhow::anyhow!("select: {e}")))?;
    let Some(row) = row else {
        return Err(AppError::NotFound);
    };
    let kb_id: Uuid = row.get(0);
    let status: String = row.get(1);
    let attempt_id: Option<Uuid> = row.get(2);

    if kb_id != payload.kb_id {
        return Err(AppError::BadRequest("kbId does not match document".into()));
    }
    if status != "processing" {
        return Err(AppError::Conflict(format!(
            "document status is '{status}' — expected 'processing'"
        )));
    }
    if attempt_id != Some(payload.processing_attempt_id) {
        return Err(AppError::Conflict(
            "processingAttemptId does not match document".into(),
        ));
    }
    Ok(())
}

pub async fn handler(
    State(state): State<Arc<AppState>>,
    Json(payload): Json<VideoEmbeddingsPayload>,
) -> AppResult<(StatusCode, Json<VideoEmbeddingsResponse>)> {
    require_embed(&state)?;
    if payload.chunks.is_empty() {
        return Err(AppError::BadRequest("chunks must not be empty".into()));
    }
    verify_video_doc(&state, &payload).await?;

    let attempt_id = payload.processing_attempt_id;
    let doc_id = payload.doc_id;
    let chunk_count = payload.chunks.len();

    match video::write_video_chunks(&state, &payload, attempt_id).await {
        Ok(true) => Ok((
            StatusCode::OK,
            Json(VideoEmbeddingsResponse {
                doc_id,
                status: "ready",
                chunk_count,
            }),
        )),
        // Aborted without writing: a newer attempt re-claimed the row (lost
        // lease), the row went terminal, or it vanished. Report a truthful
        // body (status="skipped") but keep HTTP 200 — the owning attempt will
        // finish the doc. Returning a non-2xx here would make core's
        // markVideoDocError clobber an already-`ready` row via its
        // `processing_attempt_id IS NULL` branch.
        Ok(false) => {
            tracing::warn!(%doc_id, %attempt_id, "video embeddings skipped — attempt no longer owns the row");
            Ok((
                StatusCode::OK,
                Json(VideoEmbeddingsResponse {
                    doc_id,
                    status: "skipped",
                    chunk_count: 0,
                }),
            ))
        }
        Err(err) => {
            let msg = format!("{err:#}");
            tracing::error!(error = ?err, %doc_id, "video embeddings pipeline error");
            if let Err(mark_err) = video::mark_video_error(&state, doc_id, attempt_id, &msg).await {
                tracing::error!(error = ?mark_err, "failed to mark video doc as error");
            }
            Err(AppError::Internal(anyhow::anyhow!(msg)))
        }
    }
}
