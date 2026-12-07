use anyhow::{Context, Result};
use axum::Router;
use axum::routing::{get, post};
use std::path::Path;
use std::sync::Arc;
use tokio::net::TcpListener;
use tokio::sync::Semaphore;
use tracing_subscriber::EnvFilter;

use wayvo_rs::{auth, config, db, embedder, recovery, routes, state::AppState, storage};

#[tokio::main]
async fn main() -> Result<()> {
    // Optional for local dev; production injects env via ECS/task definition.
    let _ = dotenvy::dotenv();

    init_tracing();

    let config = config::Config::from_env().context("load config")?;
    tracing::info!(
        bind = %config.bind_addr,
        modules = ?config.modules,
        storage_provider = config.storage_provider.as_str(),
        embed_concurrency = config.embed_concurrency,
        "wayvo-rs starting"
    );

    let database_url = std::env::var("DATABASE_URL").context("DATABASE_URL is required")?;

    let pool = db::build_pool(&database_url)
        .await
        .context("build pg pool")?;
    db::ping(&pool).await.context("db ping")?;

    // After build_pool: db.rs installs the process-wide rustls crypto provider,
    // which must happen before the GCS client sets up its own TLS.
    let storage = storage::ObjectReader::build(config.storage_provider)
        .await
        .context("build object storage client")?;

    let embed_semaphore = Arc::new(Semaphore::new(config.embed_concurrency.max(1)));

    let embedder = if config.embed_enabled() {
        let model_dir = Path::new(&config.model_dir).to_path_buf();
        tracing::info!(model_dir = %model_dir.display(), "loading embedder");
        let e = tokio::task::spawn_blocking(move || embedder::Embedder::load(&model_dir))
            .await
            .context("spawn_blocking embedder::load")??;
        Some(Arc::new(e))
    } else {
        None
    };

    let state = Arc::new(AppState {
        config: config.clone(),
        pool,
        storage,
        embed_semaphore,
        embedder,
    });

    // Run an initial recovery scan before serving traffic. Any rows orphaned by
    // a previous process get re-claimed and dispatched onto the runtime.
    if config.embed_enabled() {
        if let Err(err) = recovery::scan_once(&state).await {
            tracing::error!(error = ?err, "startup recovery scan failed");
        }
        recovery::spawn(state.clone());
    }

    let app = build_router(state.clone(), &config);

    let listener = TcpListener::bind(&config.bind_addr)
        .await
        .with_context(|| format!("bind {}", config.bind_addr))?;
    tracing::info!(addr = %config.bind_addr, "wayvo-rs serving");

    axum::serve(listener, app)
        .with_graceful_shutdown(shutdown_signal())
        .await
        .context("axum::serve")?;

    Ok(())
}

fn build_router(state: Arc<AppState>, cfg: &config::Config) -> Router {
    // /health is unauthenticated.
    let public = Router::new()
        .route("/health", get(routes::health::handler))
        .with_state(state.clone());

    // Authenticated routes — assembled conditionally by enabled module.
    let mut authed = Router::new();
    if cfg.embed_enabled() {
        authed = authed
            .route("/embed", post(routes::embed::handler_single))
            .route("/ingest", post(routes::ingest::handler_async))
            .route("/process-sync", post(routes::ingest::handler_sync))
            .route(
                "/ingest/status/{doc_id}",
                get(routes::ingest::handler_status),
            )
            .route("/video/embeddings", post(routes::video::handler));
    }

    let authed = authed
        .route_layer(axum::middleware::from_fn_with_state(
            state.clone(),
            auth::require_bearer,
        ))
        .with_state(state);

    public.merge(authed)
}

fn init_tracing() {
    let filter = EnvFilter::try_from_default_env()
        .unwrap_or_else(|_| EnvFilter::new("info,tower_http=warn,hyper=warn"));
    tracing_subscriber::fmt()
        .with_env_filter(filter)
        .json()
        .with_target(true)
        .init();
}

async fn shutdown_signal() {
    let ctrl_c = async {
        tokio::signal::ctrl_c()
            .await
            .expect("install Ctrl+C handler");
    };
    #[cfg(unix)]
    let terminate = async {
        tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())
            .expect("install SIGTERM handler")
            .recv()
            .await;
    };
    #[cfg(not(unix))]
    let terminate = std::future::pending::<()>();

    tokio::select! {
        _ = ctrl_c => {},
        _ = terminate => {},
    }
    tracing::info!("shutdown signal received");
}
