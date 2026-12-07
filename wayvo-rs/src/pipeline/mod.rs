pub mod chunker;
pub mod docx;
pub mod extract;
pub mod pdf;
pub mod video;
pub mod writer;

use std::sync::Arc;
use tracing::Instrument;
use uuid::Uuid;

use crate::payload::IngestPayload;
use crate::state::AppState;

/// A unit of work — payload plus the attempt_id the validation gate (or
/// recovery scanner) already claimed for it.
#[derive(Debug, Clone)]
pub struct IngestJob {
    pub payload: IngestPayload,
    pub attempt_id: Uuid,
}

/// Spawn this job onto the runtime. Returns immediately. CPU work inside the
/// pipeline is bounded by the embed semaphore in `state.embed_semaphore` so a
/// burst of jobs cannot thrash the model.
pub fn spawn_job(state: Arc<AppState>, job: IngestJob) {
    // `.instrument`, not `span.enter()`: an entered guard held across `.await`
    // leaks the span onto whatever else runs on that worker thread.
    let span = tracing::info_span!(
        "ingest_job",
        doc_id = %job.payload.doc_id,
        attempt_id = %job.attempt_id,
    );
    tokio::spawn(
        async move {
            if let Err(err) = writer::run_pipeline(&state, job).await {
                tracing::error!(error = ?err, "ingest pipeline failed");
            }
        }
        .instrument(span),
    );
}
