use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::storage::StorageProvider;

/// Ingest payload — matches the consumer-side TS interface for
/// `POST {WAYVO_RS_URL}/ingest`. The TS side hand-mirrors this struct.
///
/// `s3Bucket` / `s3Key` are core's wire names; they carry the GCS bucket/object.
#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct IngestPayload {
    #[serde(rename = "docId")]
    pub doc_id: Uuid,
    #[serde(rename = "kbId")]
    pub kb_id: Uuid,
    #[serde(rename = "s3Bucket")]
    pub s3_bucket: String,
    #[serde(rename = "s3Key")]
    pub s3_key: String,
    #[serde(rename = "fileType")]
    pub file_type: FileType,
    #[serde(rename = "fileName")]
    pub file_name: String,
    #[serde(rename = "userName")]
    pub user_name: String,
    /// Which store to read; only `gcs` (the default when absent) is accepted.
    /// `/ingest` rejects a value that differs from `WAYVO_STORAGE_PROVIDER`.
    #[serde(rename = "storageProvider", default)]
    pub storage_provider: StorageProvider,
    /// The version core's scan gate approved (`cc_kb_documents.object_generation`):
    /// a GCS generation. Required: a missing one is refused, never read live.
    #[serde(rename = "objectGeneration", default)]
    pub object_generation: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Deserialize, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum FileType {
    Pdf,
    Txt,
    Md,
    Docx,
}

impl FileType {
    pub fn as_str(&self) -> &'static str {
        match self {
            FileType::Pdf => "pdf",
            FileType::Txt => "txt",
            FileType::Md => "md",
            FileType::Docx => "docx",
        }
    }
}

#[derive(Debug, Clone, Serialize)]
pub struct IngestResponse {
    #[serde(rename = "docId")]
    pub doc_id: Uuid,
    pub status: &'static str,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct VideoChunkMetadata {
    #[serde(rename = "startTime")]
    pub start_time: String,
    #[serde(rename = "endTime")]
    pub end_time: String,
    #[serde(rename = "speakerLabels", skip_serializing_if = "Option::is_none")]
    pub speaker_labels: Option<Vec<String>>,
    #[serde(rename = "segmentIds", skip_serializing_if = "Option::is_none")]
    pub segment_ids: Option<Vec<i64>>,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct VideoChunkInput {
    #[serde(rename = "chunkIndex")]
    pub chunk_index: i32,
    pub content: String,
    pub metadata: VideoChunkMetadata,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct VideoEmbeddingsPayload {
    #[serde(rename = "docId")]
    pub doc_id: Uuid,
    #[serde(rename = "kbId")]
    pub kb_id: Uuid,
    #[serde(rename = "userName")]
    pub user_name: String,
    #[serde(rename = "processingAttemptId")]
    pub processing_attempt_id: Uuid,
    pub chunks: Vec<VideoChunkInput>,
}

#[derive(Debug, Clone, Serialize)]
pub struct VideoEmbeddingsResponse {
    #[serde(rename = "docId")]
    pub doc_id: Uuid,
    pub status: &'static str,
    #[serde(rename = "chunkCount")]
    pub chunk_count: usize,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn payload_deserializes_camel_case() {
        let json = serde_json::json!({
            "docId": "00000000-0000-0000-0000-000000000001",
            "kbId":  "00000000-0000-0000-0000-000000000002",
            "s3Bucket": "wayvo-kb-dev",
            "s3Key": "kb/abc/def/sample.pdf",
            "fileType": "pdf",
            "fileName": "sample.pdf",
            "userName": "sreeni@wayvo.ai"
        });
        let p: IngestPayload = serde_json::from_value(json).unwrap();
        assert_eq!(p.s3_bucket, "wayvo-kb-dev");
        assert_eq!(p.file_type, FileType::Pdf);
        assert_eq!(p.user_name, "sreeni@wayvo.ai");
        // A payload without the storage fields defaults to GCS.
        assert_eq!(p.storage_provider, StorageProvider::Gcs);
        assert_eq!(p.object_generation, None);
    }

    #[test]
    fn payload_deserializes_gcs_fields() {
        let json = serde_json::json!({
            "docId": "00000000-0000-0000-0000-000000000001",
            "kbId":  "00000000-0000-0000-0000-000000000002",
            "s3Bucket": "wayvo-kb-gcs",
            "s3Key": "kb/abc/def/sample.pdf",
            "fileType": "pdf",
            "fileName": "sample.pdf",
            "userName": "u",
            "storageProvider": "gcs",
            "objectGeneration": "1712"
        });
        let p: IngestPayload = serde_json::from_value(json).unwrap();
        assert_eq!(p.storage_provider, StorageProvider::Gcs);
        assert_eq!(p.object_generation.as_deref(), Some("1712"));
    }

    #[test]
    fn payload_accepts_null_generation() {
        let json = serde_json::json!({
            "docId": "00000000-0000-0000-0000-000000000001",
            "kbId":  "00000000-0000-0000-0000-000000000002",
            "s3Bucket": "b",
            "s3Key": "k",
            "fileType": "pdf",
            "fileName": "a.pdf",
            "userName": "u",
            "storageProvider": "gcs",
            "objectGeneration": null
        });
        let p: IngestPayload = serde_json::from_value(json).unwrap();
        assert_eq!(p.storage_provider, StorageProvider::Gcs);
        assert_eq!(p.object_generation, None);
    }

    /// S3 and Azure were removed from this build, so core's other provider names fail
    /// to deserialize like any unknown value.
    #[test]
    fn unknown_storage_provider_fails() {
        for provider in ["abs", "s3", "azure"] {
            let json = serde_json::json!({
                "docId": "00000000-0000-0000-0000-000000000001",
                "kbId":  "00000000-0000-0000-0000-000000000002",
                "s3Bucket": "b",
                "s3Key": "k",
                "fileType": "pdf",
                "fileName": "a.pdf",
                "userName": "u",
                "storageProvider": provider
            });
            let r: Result<IngestPayload, _> = serde_json::from_value(json);
            assert!(r.is_err(), "{provider}");
        }
    }

    #[test]
    fn file_type_round_trip() {
        for ft in [FileType::Pdf, FileType::Txt, FileType::Md, FileType::Docx] {
            let s = serde_json::to_string(&ft).unwrap();
            let back: FileType = serde_json::from_str(&s).unwrap();
            assert_eq!(ft, back);
        }
    }

    #[test]
    fn video_embeddings_payload_deserializes_camel_case() {
        let json = serde_json::json!({
            "docId": "00000000-0000-0000-0000-000000000001",
            "kbId": "00000000-0000-0000-0000-000000000002",
            "userName": "user@example.com",
            "processingAttemptId": "00000000-0000-0000-0000-000000000003",
            "chunks": [{
                "chunkIndex": 0,
                "content": "Hello from video",
                "metadata": {
                    "startTime": "0.1",
                    "endTime": "2.5",
                    "speakerLabels": ["spk_0"],
                    "segmentIds": [0, 1]
                }
            }]
        });
        let p: VideoEmbeddingsPayload = serde_json::from_value(json).unwrap();
        assert_eq!(p.chunks.len(), 1);
        assert_eq!(p.chunks[0].content, "Hello from video");
        assert_eq!(p.chunks[0].metadata.start_time, "0.1");
    }

    #[test]
    fn unknown_file_type_fails() {
        let json = serde_json::json!({
            "docId": "00000000-0000-0000-0000-000000000001",
            "kbId":  "00000000-0000-0000-0000-000000000002",
            "s3Bucket": "b",
            "s3Key": "k",
            "fileType": "xlsx",
            "fileName": "x.xlsx",
            "userName": "u"
        });
        let r: Result<IngestPayload, _> = serde_json::from_value(json);
        assert!(r.is_err());
    }
}
