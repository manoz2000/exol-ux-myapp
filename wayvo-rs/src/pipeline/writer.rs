//! End-to-end pipeline: version-pinned GCS object fetch → extract → chunk → embed → write.
//! Plus the lease heartbeat that runs concurrently with the slow CPU work.
//!
//! All terminal status writes are conditional on `processing_attempt_id` so
//! a stale worker can never overwrite a newer attempt.

use anyhow::{Context, Result};
use pgvector::Vector;
use std::sync::Arc;
use std::time::Duration;
use tokio::sync::watch;
use uuid::Uuid;

use crate::db::notify_doc_status;
use crate::pipeline::IngestJob;
use crate::pipeline::extract::extract_and_chunk;
use crate::state::AppState;
use crate::storage::{StorageError, resolve_location};

const HEARTBEAT_INTERVAL: Duration = Duration::from_secs(60);
const HEARTBEAT_EXTEND: &str = "5 minutes";

pub async fn run_pipeline(state: &Arc<AppState>, job: IngestJob) -> Result<()> {
    let IngestJob {
        payload,
        attempt_id,
    } = job;

    // Spawn the heartbeat. Aborts when the receiver is dropped at the end of
    // this function, or when the heartbeat itself detects the attempt has
    // been stolen (lease no longer ours).
    let (stop_tx, stop_rx) = watch::channel(false);
    let hb_state = state.clone();
    let hb_handle = tokio::spawn(heartbeat(hb_state, payload.doc_id, attempt_id, stop_rx));

    let res = run_inner(state, &payload, attempt_id).await;

    let _ = stop_tx.send(true);
    // Wait briefly for heartbeat to exit. Don't .await? — its error is logged inside.
    let _ = hb_handle.await;

    match res {
        Ok(()) => Ok(()),
        Err(err) => {
            let msg = format!("{err:#}");
            tracing::error!(error = ?err, doc_id = %payload.doc_id, "pipeline error");
            if let Err(mark_err) = mark_error(state, payload.doc_id, attempt_id, &msg).await {
                tracing::error!(error = ?mark_err, "failed to mark doc as error");
            }
            Err(err)
        }
    }
}

async fn run_inner(
    state: &Arc<AppState>,
    payload: &crate::payload::IngestPayload,
    attempt_id: Uuid,
) -> Result<()> {
    let embedder = state
        .embedder
        .as_ref()
        .ok_or_else(|| anyhow::anyhow!("embed module not enabled — cannot run ingest pipeline"))?
        .clone();

    // 1. Fetch the object. The read is pinned to the scan-approved version.
    let bucket = if payload.s3_bucket.is_empty() {
        &state.config.kb_bucket
    } else {
        &payload.s3_bucket
    };
    let location = resolve_location(
        state.storage.provider(),
        bucket,
        &payload.s3_key,
        payload.object_generation.as_deref(),
    )
    .map_err(|msg| anyhow::anyhow!(msg))?;
    let bytes = state
        .storage
        .get_object(&location)
        .await
        .map_err(|err| fetch_error(err, location.version.is_some()))?;

    // 2. Extract + chunk
    let extracted = extract_and_chunk(bytes, payload.file_type).await?;
    if extracted.chunks.is_empty() {
        // "No text extractable" is a terminal user-visible error, not a retryable failure.
        return Err(anyhow::anyhow!("No text content could be extracted"));
    }

    // 3. Embed every chunk in parallel (CPU heavy; outside any DB txn).
    // Each embed runs via spawn_blocking, so the blocking thread pool handles
    // them truly in parallel. The embed semaphore caps how many forward passes
    // are in flight at once.
    use futures::stream::{self, StreamExt};
    let concurrency = state.config.embed_concurrency.max(1);
    let chunk_texts: Vec<String> = extracted.chunks.iter().map(|c| c.content.clone()).collect();
    let results: Vec<anyhow::Result<Vec<f32>>> = stream::iter(chunk_texts)
        .map(|content| {
            let embedder = embedder.clone();
            let sem = state.embed_semaphore.clone();
            async move { embedder.embed(content, sem).await }
        })
        .buffered(concurrency)
        .collect()
        .await;
    let embeddings: Vec<Vec<f32>> = results.into_iter().collect::<anyhow::Result<_>>()?;

    // 4. Writer transaction (re-lock + DELETE + INSERT + UPDATE status='ready')
    write_chunks(
        state,
        payload.doc_id,
        payload.kb_id,
        attempt_id,
        &payload.user_name,
        extracted.page_count,
        &extracted.chunks,
        &embeddings,
    )
    .await?;

    Ok(())
}

/// A pinned read that finds nothing means the object was overwritten or deleted
/// after the scan gate approved that version. That is terminal: the row goes
/// to `error` (which recovery never re-claims) with a message telling the user
/// what to do, instead of retrying forever.
fn fetch_error(err: StorageError, pinned: bool) -> anyhow::Error {
    match err {
        StorageError::NotFound if pinned => {
            anyhow::anyhow!("document changed after scanning; re-upload")
        }
        StorageError::NotFound => anyhow::anyhow!("document object not found"),
        StorageError::Other(err) => err,
    }
}

/// Periodically extend the processing lease for `(doc_id, attempt_id)` until
/// `stop_rx` flips or the lease is lost. Shared by the `/ingest` pipeline and
/// the `/video/embeddings` writer so both keep their claim alive during slow
/// CPU work (see `pipeline::video::write_video_chunks`).
pub(crate) async fn heartbeat(
    state: Arc<AppState>,
    doc_id: Uuid,
    attempt_id: Uuid,
    mut stop_rx: watch::Receiver<bool>,
) {
    loop {
        tokio::select! {
            _ = stop_rx.changed() => return,
            _ = tokio::time::sleep(HEARTBEAT_INTERVAL) => {}
        }
        match extend_lease(&state, doc_id, attempt_id).await {
            Ok(0) => {
                tracing::warn!(
                    %doc_id, %attempt_id,
                    "lease lost — another attempt or the reaper took over; aborting heartbeat"
                );
                return;
            }
            Ok(_) => {}
            Err(err) => {
                tracing::error!(error = ?err, %doc_id, "heartbeat extend_lease failed");
            }
        }
    }
}

async fn extend_lease(state: &Arc<AppState>, doc_id: Uuid, attempt_id: Uuid) -> Result<u64> {
    let conn = state.pool.get().await.context("pool.get for heartbeat")?;
    let stmt = format!(
        "UPDATE cc_kb_documents
            SET processing_lease_until = NOW() + INTERVAL '{HEARTBEAT_EXTEND}',
                updated_at = NOW()
          WHERE doc_id = $1 AND processing_attempt_id = $2"
    );
    let n = conn
        .execute(stmt.as_str(), &[&doc_id, &attempt_id])
        .await
        .context("heartbeat UPDATE failed")?;
    Ok(n)
}

#[allow(clippy::too_many_arguments)]
async fn write_chunks(
    state: &Arc<AppState>,
    doc_id: Uuid,
    kb_id: Uuid,
    attempt_id: Uuid,
    user_name: &str,
    page_count: Option<i32>,
    chunks: &[crate::pipeline::chunker::TextChunk],
    embeddings: &[Vec<f32>],
) -> Result<()> {
    let mut conn = state.pool.get().await.context("pool.get for writer")?;
    let txn = conn.transaction().await.context("BEGIN writer")?;

    // Re-lock the doc row by attempt_id. Exit silently if changed.
    let row = txn
        .query_opt(
            "SELECT processing_attempt_id FROM cc_kb_documents WHERE doc_id = $1 FOR UPDATE",
            &[&doc_id],
        )
        .await
        .context("SELECT FOR UPDATE")?;
    let Some(row) = row else {
        tracing::warn!(%doc_id, "writer: doc row vanished mid-pipeline");
        txn.rollback().await.ok();
        return Ok(());
    };
    let current_attempt: Option<Uuid> = row.get(0);
    if current_attempt != Some(attempt_id) {
        tracing::warn!(
            %doc_id, %attempt_id, ?current_attempt,
            "writer: attempt_id changed — aborting silently (reaper or newer attempt won)"
        );
        txn.rollback().await.ok();
        return Ok(());
    }

    // Idempotency: clear any prior chunks before writing fresh ones.
    txn.execute("DELETE FROM cc_kb_chunks WHERE doc_id = $1", &[&doc_id])
        .await
        .context("DELETE chunks")?;

    if let Some(pc) = page_count {
        txn.execute(
            "UPDATE cc_kb_documents
                SET page_count = $1
              WHERE doc_id = $2 AND processing_attempt_id = $3",
            &[&pc, &doc_id, &attempt_id],
        )
        .await
        .context("UPDATE page_count")?;
    }

    let insert_stmt = txn
        .prepare(
            "INSERT INTO cc_kb_chunks
                (chunk_id, doc_id, kb_id, chunk_index, content, embedding, page_number,
                 section_title, metadata, created_at, created_by, updated_at, updated_by)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, '{}'::jsonb, NOW(), $9, NOW(), $9)",
        )
        .await
        .context("PREPARE insert")?;

    for (chunk, embedding) in chunks.iter().zip(embeddings.iter()) {
        let chunk_id = Uuid::new_v4();
        let vec = Vector::from(embedding.clone());
        let chunk_index = chunk.chunk_index as i32;
        let page_number_i64: Option<i32> = chunk.page_number;
        txn.execute(
            &insert_stmt,
            &[
                &chunk_id,
                &doc_id,
                &kb_id,
                &chunk_index,
                &chunk.content,
                &vec,
                &page_number_i64,
                &chunk.section_title,
                &user_name,
            ],
        )
        .await
        .context("INSERT chunk")?;
    }

    let n = txn
        .execute(
            "UPDATE cc_kb_documents
                SET status = 'ready',
                    error_message = NULL,
                    processing_attempt_id = NULL,
                    processing_lease_until = NULL,
                    processing_attempt_count = 0,
                    updated_at = NOW(),
                    updated_by = $3
              WHERE doc_id = $1 AND processing_attempt_id = $2",
            &[&doc_id, &attempt_id, &user_name],
        )
        .await
        .context("UPDATE status=ready")?;

    if n == 0 {
        tracing::warn!(%doc_id, %attempt_id, "writer: terminal UPDATE matched 0 rows — rolling back");
        txn.rollback().await.ok();
        return Ok(());
    }

    notify_doc_status(&txn, doc_id, "ready", None).await?;
    txn.commit().await.context("COMMIT writer")?;
    tracing::info!(%doc_id, chunks = chunks.len(), "ingest pipeline complete");
    Ok(())
}

async fn mark_error(
    state: &Arc<AppState>,
    doc_id: Uuid,
    attempt_id: Uuid,
    message: &str,
) -> Result<()> {
    let conn = state.pool.get().await.context("pool.get for mark_error")?;
    // attempt_count is NOT reset on error — recovery scanner respects the retry cap.
    let n = conn
        .execute(
            "UPDATE cc_kb_documents
                SET status = 'error',
                    error_message = $3,
                    processing_attempt_id = NULL,
                    processing_lease_until = NULL,
                    updated_at = NOW(),
                    updated_by = 'wayvo-rs'
              WHERE doc_id = $1 AND processing_attempt_id = $2",
            &[&doc_id, &attempt_id, &message],
        )
        .await
        .context("mark_error UPDATE")?;
    if n == 0 {
        tracing::warn!(%doc_id, %attempt_id, "mark_error: 0 rows (attempt was stolen)");
        return Ok(());
    }
    notify_doc_status(&*conn, doc_id, "error", Some(message)).await
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pinned_not_found_asks_for_a_reupload() {
        let msg = format!("{:#}", fetch_error(StorageError::NotFound, true));
        assert_eq!(msg, "document changed after scanning; re-upload");
    }

    #[test]
    fn other_errors_keep_their_message() {
        let err = StorageError::Other(anyhow::anyhow!("GCS read failed for gs://b/k#7"));
        assert_eq!(
            format!("{:#}", fetch_error(err, false)),
            "GCS read failed for gs://b/k#7"
        );
        let msg = format!("{:#}", fetch_error(StorageError::NotFound, false));
        assert_ne!(msg, "document changed after scanning; re-upload");
    }
}
