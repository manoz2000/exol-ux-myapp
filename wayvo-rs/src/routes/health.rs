use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use serde::Serialize;
use std::sync::Arc;

use crate::db;
use crate::state::AppState;

#[derive(Serialize)]
pub struct HealthResponse {
    pub embed: ModuleHealth,
    pub utils: ModuleHealth,
    pub db: ModuleHealth,
}

#[derive(Serialize)]
#[serde(rename_all = "lowercase")]
pub enum ModuleHealth {
    Disabled,
    Ready,
    NotReady,
}

pub async fn handler(State(state): State<Arc<AppState>>) -> (StatusCode, Json<HealthResponse>) {
    let embed = if !state.config.embed_enabled() {
        ModuleHealth::Disabled
    } else if state.embedder.is_some() {
        ModuleHealth::Ready
    } else {
        ModuleHealth::NotReady
    };

    let utils = if state.config.utils_enabled() {
        ModuleHealth::Ready
    } else {
        ModuleHealth::Disabled
    };

    let db = match db::ping(&state.pool).await {
        Ok(()) => ModuleHealth::Ready,
        Err(err) => {
            tracing::warn!(error = ?err, "health: db ping failed");
            ModuleHealth::NotReady
        }
    };

    let all_ready = matches!(embed, ModuleHealth::Ready | ModuleHealth::Disabled)
        && matches!(utils, ModuleHealth::Ready | ModuleHealth::Disabled)
        && matches!(db, ModuleHealth::Ready);

    let code = if all_ready {
        StatusCode::OK
    } else {
        StatusCode::SERVICE_UNAVAILABLE
    };
    (code, Json(HealthResponse { embed, utils, db }))
}
