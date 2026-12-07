//! Object storage for KB ingestion. Exol fork: Google Cloud Storage only (the upstream
//! S3 and Azure Blob readers were removed; see VENDORED.md).
//!
//! `WAYVO_STORAGE_PROVIDER` and the payload's `storageProvider` keep core's names and
//! must be `gcs`. Every read is pinned to the object generation the core scan gate
//! approved (`cc_kb_documents.object_generation`): GCS has no bucket policy that blocks
//! unscanned bytes, so reading the live object could ingest a file replaced after
//! scanning.
//!
//! Spec: core/docs/superpowers/specs/2026-09-16-gcs-object-store-design.md §5.6.

pub mod gcs;

use anyhow::{Result, anyhow};
use bytes::Bytes;
use serde::{Deserialize, Serialize};

/// The only provider this build reads. Kept as an enum so the configured value and
/// the payload's `storageProvider` are still checked against core's names.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Deserialize, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum StorageProvider {
    #[default]
    Gcs,
}

impl StorageProvider {
    pub fn parse(s: &str) -> Result<Self> {
        match s.trim().to_ascii_lowercase().as_str() {
            "gcs" => Ok(StorageProvider::Gcs),
            other => Err(anyhow!(
                "unsupported storage provider: {other} (this build reads only 'gcs')"
            )),
        }
    }

    pub fn as_str(&self) -> &'static str {
        match self {
            StorageProvider::Gcs => "gcs",
        }
    }

    /// GCS has no bucket policy that blocks unscanned bytes, so every read is
    /// pinned to the version core's scan gate approved.
    pub fn requires_pinned_version(&self) -> bool {
        true
    }
}

/// The exact version to read: a GCS generation.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ObjectVersion {
    Gcs(i64),
}

/// Where to read a document from. Build it with [`resolve_location`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ObjectLocation {
    pub bucket: String,
    pub key: String,
    pub version: Option<ObjectVersion>,
}

#[derive(Debug, thiserror::Error)]
pub enum StorageError {
    #[error("object not found")]
    NotFound,
    #[error(transparent)]
    Other(#[from] anyhow::Error),
}

/// Validates the version for `provider` and builds the read location.
///
/// A missing version is refused instead of reading the live object.
pub fn resolve_location(
    provider: StorageProvider,
    bucket: &str,
    key: &str,
    version: Option<&str>,
) -> Result<ObjectLocation, String> {
    let raw = version.ok_or_else(|| {
        format!(
            "objectGeneration is required when storageProvider is {}",
            provider.as_str()
        )
    })?;
    let version = match raw.parse::<i64>() {
        Ok(g) if g > 0 => ObjectVersion::Gcs(g),
        _ => return Err(format!("invalid objectGeneration '{raw}'")),
    };
    Ok(ObjectLocation {
        bucket: bucket.to_string(),
        key: key.to_string(),
        version: Some(version),
    })
}

pub enum ObjectReader {
    // Boxed: the GCS client is ~288 bytes.
    Gcs(Box<google_cloud_storage::client::Storage>),
}

impl ObjectReader {
    /// Builds the client for the configured provider. Call after `db::build_pool()`
    /// so the process-wide rustls crypto provider is installed.
    pub async fn build(provider: StorageProvider) -> Result<Self> {
        Ok(match provider {
            StorageProvider::Gcs => ObjectReader::Gcs(Box::new(gcs::build_client().await?)),
        })
    }

    pub fn provider(&self) -> StorageProvider {
        match self {
            ObjectReader::Gcs(_) => StorageProvider::Gcs,
        }
    }

    pub async fn get_object(&self, loc: &ObjectLocation) -> Result<Bytes, StorageError> {
        match (self, &loc.version) {
            (ObjectReader::Gcs(client), Some(ObjectVersion::Gcs(generation))) => {
                gcs::get_object(client, &loc.bucket, &loc.key, *generation).await
            }
            (reader, None) => Err(StorageError::Other(anyhow!(
                "refusing unpinned {} read of {}/{}",
                reader.provider().as_str(),
                loc.bucket,
                loc.key
            ))),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_only_gcs() {
        assert_eq!(StorageProvider::parse("gcs").unwrap(), StorageProvider::Gcs);
        assert_eq!(
            StorageProvider::parse(" GCS ").unwrap(),
            StorageProvider::Gcs
        );
        assert_eq!(StorageProvider::Gcs.as_str(), "gcs");
        for other in ["s3", "azure", "abs", ""] {
            assert!(StorageProvider::parse(other).is_err(), "{other:?}");
        }
    }

    #[test]
    fn gcs_is_pinned() {
        assert!(StorageProvider::Gcs.requires_pinned_version());
    }

    #[test]
    fn gcs_requires_a_valid_generation() {
        let err = resolve_location(StorageProvider::Gcs, "b", "k", None).unwrap_err();
        assert!(err.contains("required"), "{err}");
        assert!(resolve_location(StorageProvider::Gcs, "b", "k", Some("abc")).is_err());
        assert!(resolve_location(StorageProvider::Gcs, "b", "k", Some("0")).is_err());
        assert!(resolve_location(StorageProvider::Gcs, "b", "k", Some("-5")).is_err());
    }

    #[test]
    fn gcs_pins_the_generation() {
        let loc = resolve_location(StorageProvider::Gcs, "b", "kb/a.pdf", Some("1712")).unwrap();
        assert_eq!(
            loc,
            ObjectLocation {
                bucket: "b".into(),
                key: "kb/a.pdf".into(),
                version: Some(ObjectVersion::Gcs(1712)),
            }
        );
    }
}
