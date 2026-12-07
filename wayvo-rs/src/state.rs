use std::sync::Arc;
use tokio::sync::Semaphore;

use crate::config::Config;
use crate::db::PgPool;
use crate::embedder::Embedder;
use crate::storage::ObjectReader;

/// Process-wide application state shared via `Arc` to all handlers.
pub struct AppState {
    pub config: Config,
    pub pool: PgPool,
    /// Reader for the configured `WAYVO_STORAGE_PROVIDER` (GCS).
    pub storage: ObjectReader,
    /// Caps concurrent model forward passes (CPU-bound work). Shared by
    /// `/embed` and the ingest workers so a flood of ingest jobs cannot
    /// starve search-time embeds (and vice versa).
    pub embed_semaphore: Arc<Semaphore>,
    /// `None` when the embed module is disabled.
    pub embedder: Option<Arc<Embedder>>,
}
