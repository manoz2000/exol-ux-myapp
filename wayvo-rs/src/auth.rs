use axum::extract::{Request, State};
use axum::http::{StatusCode, header};
use axum::middleware::Next;
use axum::response::Response;
use std::sync::Arc;
use subtle::ConstantTimeEq;

use crate::state::AppState;

/// Bearer-token auth middleware. Constant-time compare. Header value never logged.
pub async fn require_bearer(
    State(state): State<Arc<AppState>>,
    req: Request,
    next: Next,
) -> Result<Response, StatusCode> {
    let header_val = req
        .headers()
        .get(header::AUTHORIZATION)
        .and_then(|v| v.to_str().ok());

    let supplied = match header_val.and_then(strip_bearer) {
        Some(t) => t,
        None => {
            tracing::warn!("auth: missing or malformed bearer token");
            return Err(StatusCode::UNAUTHORIZED);
        }
    };

    let expected = state.config.token.as_bytes();
    let provided = supplied.as_bytes();

    if expected.len() != provided.len() {
        return Err(StatusCode::UNAUTHORIZED);
    }

    if expected.ct_eq(provided).unwrap_u8() != 1 {
        return Err(StatusCode::UNAUTHORIZED);
    }

    Ok(next.run(req).await)
}

fn strip_bearer(header: &str) -> Option<&str> {
    let prefix = "Bearer ";
    if header.len() <= prefix.len() {
        return None;
    }
    let (tag, rest) = header.split_at(prefix.len());
    if !tag.eq_ignore_ascii_case(prefix) {
        return None;
    }
    let token = rest.trim();
    if token.is_empty() { None } else { Some(token) }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn strip_bearer_happy() {
        assert_eq!(strip_bearer("Bearer abc"), Some("abc"));
        assert_eq!(strip_bearer("bearer abc"), Some("abc"));
        assert_eq!(strip_bearer("BEARER xyz "), Some("xyz"));
    }

    #[test]
    fn strip_bearer_rejects() {
        assert_eq!(strip_bearer(""), None);
        assert_eq!(strip_bearer("Bearer"), None);
        assert_eq!(strip_bearer("Token abc"), None);
        assert_eq!(strip_bearer("Bearer "), None);
    }
}
