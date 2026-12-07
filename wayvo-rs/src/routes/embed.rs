use axum::Json;
use axum::extract::State;
use serde::{Deserialize, Serialize};
use std::sync::Arc;

use crate::error::{AppError, AppResult};
use crate::state::AppState;

#[derive(Deserialize)]
pub struct EmbedRequest {
    pub text: String,
}

#[derive(Serialize)]
pub struct EmbedResponse {
    pub embedding: Vec<f32>,
}

pub async fn handler_single(
    State(state): State<Arc<AppState>>,
    Json(req): Json<EmbedRequest>,
) -> AppResult<Json<EmbedResponse>> {
    if req.text.is_empty() {
        return Err(AppError::BadRequest("text is empty".into()));
    }
    let embedder = state
        .embedder
        .as_ref()
        .ok_or(AppError::ModelNotReady)?
        .clone();
    let embedding = embedder
        .embed(req.text, state.embed_semaphore.clone())
        .await
        .map_err(AppError::Internal)?;
    Ok(Json(EmbedResponse { embedding }))
}
