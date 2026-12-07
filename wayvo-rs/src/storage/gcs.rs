//! Google Cloud Storage reads, always pinned to an object generation.
//!
//! Credentials come from Application Default Credentials: Workload Identity on
//! GKE, the attached service account on Cloud Run, `GOOGLE_APPLICATION_CREDENTIALS`
//! (a service-account key or an external-account / federation config), or
//! `gcloud auth application-default login` locally. The identity needs
//! `storage.objects.get` on the KB bucket (e.g. `roles/storage.objectViewer`).
//!
//! Automatic decompression stays off (the client default), so the bytes are the
//! stored bytes — the same as S3, which never decodes `Content-Encoding`.

use anyhow::{Context, Result, anyhow};
use bytes::{Bytes, BytesMut};
use google_cloud_storage::client::Storage;

use super::StorageError;

pub async fn build_client() -> Result<Storage> {
    Storage::builder()
        .build()
        .await
        .context("build GCS client (Application Default Credentials)")
}

/// Reads exactly `generation` of `gs://{bucket}/{key}`. `NotFound` when that
/// generation no longer exists — the object was overwritten or deleted after
/// the scan gate approved it.
pub async fn get_object(
    client: &Storage,
    bucket: &str,
    key: &str,
    generation: i64,
) -> Result<Bytes, StorageError> {
    let map_err = |err: google_cloud_storage::Error| {
        if err.http_status_code() == Some(404) {
            StorageError::NotFound
        } else {
            StorageError::Other(anyhow!(err).context(format!(
                "GCS read failed for gs://{bucket}/{key}#{generation}"
            )))
        }
    };

    let mut resp = client
        .read_object(format!("projects/_/buckets/{bucket}"), key)
        .set_generation(generation)
        .send()
        .await
        .map_err(map_err)?;

    let mut buf = BytesMut::new();
    while let Some(chunk) = resp.next().await {
        buf.extend_from_slice(&chunk.map_err(map_err)?);
    }
    Ok(buf.freeze())
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum::Router;
    use axum::extract::{Path, Query};
    use axum::http::StatusCode;
    use axum::response::{IntoResponse, Response};
    use axum::routing::get;
    use google_cloud_auth::credentials::anonymous::Builder as Anonymous;
    use std::collections::HashMap;

    /// Minimal stand-in for the GCS JSON media endpoint. Serves generation 1712
    /// of `kb-bucket/kb/a.pdf`; any other generation is 404, like GCS. The
    /// object `forbidden.pdf` answers 403.
    async fn media(
        Path((bucket, object)): Path<(String, String)>,
        Query(q): Query<HashMap<String, String>>,
    ) -> Response {
        if q.get("alt").map(String::as_str) != Some("media") || bucket != "kb-bucket" {
            return StatusCode::BAD_REQUEST.into_response();
        }
        if object == "forbidden.pdf" {
            return (StatusCode::FORBIDDEN, "forbidden").into_response();
        }
        match (object.as_str(), q.get("generation").map(String::as_str)) {
            ("kb/a.pdf", Some("1712")) => {
                ([("x-goog-generation", "1712")], "pdf-bytes").into_response()
            }
            _ => (StatusCode::NOT_FOUND, "No such object").into_response(),
        }
    }

    async fn mock_client() -> Storage {
        let app = Router::new().route("/storage/v1/b/{bucket}/o/{*object}", get(media));
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        tokio::spawn(async move { axum::serve(listener, app).await.unwrap() });
        Storage::builder()
            .with_endpoint(format!("http://{addr}"))
            .with_credentials(Anonymous::new().build())
            .build()
            .await
            .unwrap()
    }

    #[tokio::test]
    async fn reads_the_pinned_generation() {
        let client = mock_client().await;
        let bytes = get_object(&client, "kb-bucket", "kb/a.pdf", 1712)
            .await
            .unwrap();
        assert_eq!(&bytes[..], b"pdf-bytes");
    }

    #[tokio::test]
    async fn overwritten_generation_is_not_found() {
        let client = mock_client().await;
        let err = get_object(&client, "kb-bucket", "kb/a.pdf", 1713)
            .await
            .unwrap_err();
        assert!(matches!(err, StorageError::NotFound), "{err:?}");
    }

    #[tokio::test]
    async fn forbidden_is_not_reported_as_not_found() {
        let client = mock_client().await;
        let err = get_object(&client, "kb-bucket", "forbidden.pdf", 1712)
            .await
            .unwrap_err();
        match err {
            StorageError::Other(e) => {
                assert!(
                    format!("{e:#}").contains("gs://kb-bucket/forbidden.pdf#1712"),
                    "{e:#}"
                )
            }
            StorageError::NotFound => panic!("403 must not map to NotFound"),
        }
    }
}
