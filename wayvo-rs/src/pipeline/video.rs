//! Embed pre-chunked video transcript text and write cc_kb_chunks.

use anyhow::{Context, Result};
use pgvector::Vector;
use serde_json::to_value;
use std::sync::Arc;
use tokio::sync::watch;
use uuid::Uuid;

use crate::db::notify_doc_status;
use crate::payload::{VideoChunkInput, VideoEmbeddingsPayload};
use crate::pipeline::writer;
use crate::state::AppState;

/// Embed the chunks and write them in one transaction. Returns `true` if the
/// writer committed; `false` if it aborted without writing because another
/// attempt now owns the row (lost lease) or the row vanished. The caller must
/// NOT report success on `false`.
pub async fn write_video_chunks(
    state: &Arc<AppState>,
    payload: &VideoEmbeddingsPayload,
    attempt_id: Uuid,
) -> Result<bool> {
    // Keep the lease alive while we embed. A long transcript can outlive core's
    // 10-minute lease (already eroded by the transcribe poll budget before
    // dispatch); without this, core's 5-minute reaper could re-claim the row
    // mid-embed and re-transcribe/re-dispatch. Same heartbeat /ingest uses.
    let (stop_tx, stop_rx) = watch::channel(false);
    let hb_handle = tokio::spawn(writer::heartbeat(
        state.clone(),
        payload.doc_id,
        attempt_id,
        stop_rx,
    ));

    let res = write_video_chunks_inner(state, payload, attempt_id).await;

    let _ = stop_tx.send(true);
    let _ = hb_handle.await;
    res
}

async fn write_video_chunks_inner(
    state: &Arc<AppState>,
    payload: &VideoEmbeddingsPayload,
    attempt_id: Uuid,
) -> Result<bool> {
    let embedder = state
        .embedder
        .as_ref()
        .ok_or_else(|| anyhow::anyhow!("embed module not enabled"))?
        .clone();

    use futures::stream::{self, StreamExt};
    let concurrency = state.config.embed_concurrency.max(1);
    let chunk_texts: Vec<String> = payload.chunks.iter().map(|c| c.content.clone()).collect();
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

    write_video_chunks_txn(
        state,
        payload.doc_id,
        payload.kb_id,
        attempt_id,
        &payload.user_name,
        &payload.chunks,
        &embeddings,
    )
    .await
}

async fn write_video_chunks_txn(
    state: &Arc<AppState>,
    doc_id: Uuid,
    kb_id: Uuid,
    attempt_id: Uuid,
    user_name: &str,
    chunks: &[VideoChunkInput],
    embeddings: &[Vec<f32>],
) -> Result<bool> {
    let mut conn = state
        .pool
        .get()
        .await
        .context("pool.get for video writer")?;
    let txn = conn.transaction().await.context("BEGIN video writer")?;

    let row = txn
        .query_opt(
            "SELECT kb_id, status, processing_attempt_id FROM cc_kb_documents WHERE doc_id = $1 FOR UPDATE",
            &[&doc_id],
        )
        .await
        .context("SELECT FOR UPDATE")?;
    let Some(row) = row else {
        tracing::warn!(%doc_id, "video writer: doc row vanished");
        txn.rollback().await.ok();
        return Ok(false);
    };
    let db_kb_id: Uuid = row.get(0);
    let status: String = row.get(1);
    let current_attempt: Option<Uuid> = row.get(2);

    // kbId mismatch is a genuine invariant violation (the row can never change
    // kb_id) — surface it as an error. The other two are lost-race aborts: a
    // newer attempt re-claimed the row, so we wrote nothing and report `false`.
    if db_kb_id != kb_id {
        txn.rollback().await.ok();
        return Err(anyhow::anyhow!("kbId does not match document"));
    }
    if status != "processing" {
        tracing::warn!(
            %doc_id, %attempt_id, %status,
            "video writer: status no longer 'processing' — aborting without write"
        );
        txn.rollback().await.ok();
        return Ok(false);
    }
    if current_attempt != Some(attempt_id) {
        tracing::warn!(
            %doc_id, %attempt_id, ?current_attempt,
            "video writer: attempt_id mismatch — aborting"
        );
        txn.rollback().await.ok();
        return Ok(false);
    }

    txn.execute("DELETE FROM cc_kb_chunks WHERE doc_id = $1", &[&doc_id])
        .await
        .context("DELETE chunks")?;

    let insert_stmt = txn
        .prepare(
            "INSERT INTO cc_kb_chunks
                (chunk_id, doc_id, kb_id, chunk_index, content, embedding, page_number,
                 section_title, metadata, created_at, created_by, updated_at, updated_by)
             VALUES ($1, $2, $3, $4, $5, $6, NULL, NULL, $7, NOW(), $8, NOW(), $8)",
        )
        .await
        .context("PREPARE insert")?;

    for (chunk, embedding) in chunks.iter().zip(embeddings.iter()) {
        let chunk_id = Uuid::new_v4();
        let vec = Vector::from(embedding.clone());
        let metadata_json = to_value(&chunk.metadata).context("serialize chunk metadata")?;
        txn.execute(
            &insert_stmt,
            &[
                &chunk_id,
                &doc_id,
                &kb_id,
                &chunk.chunk_index,
                &chunk.content,
                &vec,
                &metadata_json,
                &user_name,
            ],
        )
        .await
        .context("INSERT video chunk")?;
    }

    let n = txn
        .execute(
            "UPDATE cc_kb_documents
                SET status = 'ready',
                    error_message = NULL,
                    processing_attempt_id = NULL,
                    processing_lease_until = NULL,
                    processing_attempt_count = 0,
                    transcribe_job_name = NULL,
                    updated_at = NOW(),
                    updated_by = $3
              WHERE doc_id = $1 AND processing_attempt_id = $2",
            &[&doc_id, &attempt_id, &user_name],
        )
        .await
        .context("UPDATE status=ready")?;

    if n == 0 {
        tracing::warn!(%doc_id, %attempt_id, "video writer: terminal UPDATE matched 0 rows");
        txn.rollback().await.ok();
        return Ok(false);
    }

    notify_doc_status(&txn, doc_id, "ready", None).await?;
    txn.commit().await.context("COMMIT video writer")?;
    tracing::info!(%doc_id, chunks = chunks.len(), "video embeddings complete");
    Ok(true)
}

pub async fn mark_video_error(
    state: &Arc<AppState>,
    doc_id: Uuid,
    attempt_id: Uuid,
    message: &str,
) -> Result<()> {
    let conn = state
        .pool
        .get()
        .await
        .context("pool.get for mark_video_error")?;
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
        .context("mark_video_error UPDATE")?;
    if n == 0 {
        tracing::warn!(%doc_id, %attempt_id, "mark_video_error: 0 rows");
        return Ok(());
    }
    notify_doc_status(&*conn, doc_id, "error", Some(message)).await
}
