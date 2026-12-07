use anyhow::{Context, Result};
use bb8::Pool;
use bb8_postgres::PostgresConnectionManager;
use std::sync::Arc;
use tokio_postgres::GenericClient;
use tokio_postgres_rustls::MakeRustlsConnect;
use uuid::Uuid;

pub type PgPool = Pool<PostgresConnectionManager<MakeRustlsConnect>>;
pub type PgConn<'a> = bb8::PooledConnection<'a, PostgresConnectionManager<MakeRustlsConnect>>;

/// Build a connection pool from `url` (the app's `DATABASE_URL`).
///
/// Tenant schema resolution uses Postgres `search_path` from the URL, e.g.
/// `options=-c%20search_path%3Dtenant,public`.
///
/// TLS via rustls, per the URL's `sslmode` (`disable`, `prefer` (the default) or
/// `require`). With `prefer`, TLS is used when the server supports it and plaintext
/// when it does not. The server certificate is verified against the OS CA store, or,
/// when `WAYVO_RS_PG_TLS_PIN_SHA256` is set, against that pinned fingerprint (see
/// `build_tls_connector`). There is no mode that accepts an unverified certificate.
///
/// `max_size` defaults to 8 — enough headroom for the recovery scanner +
/// worker pool + occasional health probes. Bump via WAYVO_RS_DB_MAX.
pub async fn build_pool(url: &str) -> Result<PgPool> {
    let max_size: u32 = std::env::var("WAYVO_RS_DB_MAX")
        .ok()
        .and_then(|s| s.parse().ok())
        .unwrap_or(8);

    let tls = build_tls_connector().context("build TLS connector")?;
    let manager =
        PostgresConnectionManager::new_from_stringlike(url, tls).context("invalid DATABASE_URL")?;

    let pool = Pool::builder()
        .max_size(max_size)
        .build(manager)
        .await
        .context("failed to build pg pool")?;

    Ok(pool)
}

/// Publish a `cc_kb_documents` status transition the way core's `publishSSE` does:
/// `pg_notify('wayvo_events', '["sse", {channel, data, timestamp}]')`. Core's singleton
/// listener fans it out to browsers subscribed to `custom:kb-doc-status:<doc_id>`, which is
/// how the Knowledge Base page learns that a row left `processing` without reloading. Core
/// itself publishes the earlier transitions (scan gate → `pending`/`processing`); the two
/// terminal ones (`ready`, `error`) are written only here, so only wayvo-rs can announce them.
///
/// This is NOT a webhook back to core — the DB stays the single source of truth; the
/// notification only tells listeners to re-read the row. Call it on the same transaction as
/// the status UPDATE: NOTIFY is transactional, so it is delivered only if the UPDATE commits,
/// and never before the new status is visible to the re-read.
pub async fn notify_doc_status<C: GenericClient>(
    client: &C,
    doc_id: Uuid,
    status: &str,
    error_message: Option<&str>,
) -> Result<()> {
    let payload = serde_json::json!([
        "sse",
        {
            "channel": format!("custom:kb-doc-status:{doc_id}"),
            "data": { "docId": doc_id, "status": status, "errorMessage": error_message },
            "timestamp": chrono::Utc::now().timestamp_millis(),
        }
    ])
    .to_string();
    client
        .execute("SELECT pg_notify('wayvo_events', $1)", &[&payload])
        .await
        .context("pg_notify kb-doc-status")?;
    Ok(())
}

/// Round-trip the pool to confirm DB is healthy. Used by /health and by the
/// startup gate.
pub async fn ping(pool: &PgPool) -> Result<()> {
    let conn = pool.get().await.context("pool.get failed")?;
    conn.simple_query("SELECT 1")
        .await
        .context("simple_query failed")?;
    Ok(())
}

fn build_tls_connector() -> Result<MakeRustlsConnect> {
    // Install the default crypto provider exactly once. Safe to call repeatedly;
    // subsequent calls error-but-don't-panic, which we swallow.
    let _ = rustls::crypto::CryptoProvider::install_default(
        rustls::crypto::aws_lc_rs::default_provider(),
    );

    let mut root_store = rustls::RootCertStore::empty();

    // The OS CA store, used when the URL asks for TLS and no certificate is pinned.
    let native = rustls_native_certs::load_native_certs();
    if !native.errors.is_empty() {
        tracing::debug!(
            error_count = native.errors.len(),
            "rustls-native-certs reported {} non-fatal errors while loading CAs",
            native.errors.len()
        );
    }
    for cert in native.certs {
        let _ = root_store.add(cert);
    }

    let pins = match std::env::var(PIN_ENV) {
        Ok(value) if !value.trim().is_empty() => parse_pins(&value)?,
        _ => Vec::new(),
    };
    let config = if pins.is_empty() {
        rustls::ClientConfig::builder()
            .with_root_certificates(root_store)
            .with_no_client_auth()
    } else {
        // Exol's app database presents a self-signed certificate that is valid for no name
        // the app connects by, so a CA store cannot verify it. Pinning verifies it instead:
        // the connection is accepted only when the server presents exactly the certificate
        // whose SHA-256 fingerprint is configured, and proves it holds that certificate's key.
        tracing::info!(
            pins = pins.len(),
            "Postgres server certificate is pinned by SHA-256 fingerprint ({PIN_ENV})"
        );
        rustls::ClientConfig::builder()
            .dangerous()
            .with_custom_certificate_verifier(Arc::new(PinnedServerCert { pins }))
            .with_no_client_auth()
    };
    Ok(MakeRustlsConnect::new(config))
}

/// SHA-256 fingerprints of the server certificates to accept, as hex (colons and
/// upper case allowed, as `openssl x509 -fingerprint -sha256` prints them), separated
/// by commas or spaces. More than one lets a certificate be rotated without downtime.
const PIN_ENV: &str = "WAYVO_RS_PG_TLS_PIN_SHA256";

type Fingerprint = [u8; 32];

fn parse_pins(value: &str) -> Result<Vec<Fingerprint>> {
    value
        .split(|c: char| c == ',' || c.is_whitespace())
        .filter(|part| !part.is_empty())
        .map(parse_pin)
        .collect()
}

fn parse_pin(text: &str) -> Result<Fingerprint> {
    let hex: Vec<u8> = text.bytes().filter(|b| *b != b':').collect();
    if hex.len() != 64 {
        anyhow::bail!(
            "{PIN_ENV}: a SHA-256 fingerprint is 64 hex characters, got {}",
            hex.len()
        );
    }
    let mut pin = [0u8; 32];
    for (i, pair) in hex.chunks(2).enumerate() {
        let digit = |b: u8| (b as char).to_digit(16);
        match (digit(pair[0]), digit(pair[1])) {
            (Some(high), Some(low)) => pin[i] = (high * 16 + low) as u8,
            _ => anyhow::bail!("{PIN_ENV}: a fingerprint may hold only hex characters and colons"),
        }
    }
    Ok(pin)
}

fn fingerprint(cert: &rustls::pki_types::CertificateDer<'_>) -> Fingerprint {
    use sha2::Digest;
    sha2::Sha256::digest(cert.as_ref()).into()
}

/// Accepts a server only when its certificate is one of the pinned ones. The handshake
/// signature is checked against that certificate, so the peer must also hold its key.
#[derive(Debug)]
struct PinnedServerCert {
    pins: Vec<Fingerprint>,
}

impl rustls::client::danger::ServerCertVerifier for PinnedServerCert {
    fn verify_server_cert(
        &self,
        end_entity: &rustls::pki_types::CertificateDer<'_>,
        _intermediates: &[rustls::pki_types::CertificateDer<'_>],
        _server_name: &rustls::pki_types::ServerName<'_>,
        _ocsp_response: &[u8],
        _now: rustls::pki_types::UnixTime,
    ) -> Result<rustls::client::danger::ServerCertVerified, rustls::Error> {
        if self.pins.contains(&fingerprint(end_entity)) {
            Ok(rustls::client::danger::ServerCertVerified::assertion())
        } else {
            Err(rustls::Error::InvalidCertificate(
                rustls::CertificateError::ApplicationVerificationFailure,
            ))
        }
    }

    fn verify_tls12_signature(
        &self,
        message: &[u8],
        cert: &rustls::pki_types::CertificateDer<'_>,
        dss: &rustls::DigitallySignedStruct,
    ) -> Result<rustls::client::danger::HandshakeSignatureValid, rustls::Error> {
        rustls::crypto::verify_tls12_signature(
            message,
            cert,
            dss,
            &rustls::crypto::aws_lc_rs::default_provider().signature_verification_algorithms,
        )
    }

    fn verify_tls13_signature(
        &self,
        message: &[u8],
        cert: &rustls::pki_types::CertificateDer<'_>,
        dss: &rustls::DigitallySignedStruct,
    ) -> Result<rustls::client::danger::HandshakeSignatureValid, rustls::Error> {
        rustls::crypto::verify_tls13_signature(
            message,
            cert,
            dss,
            &rustls::crypto::aws_lc_rs::default_provider().signature_verification_algorithms,
        )
    }

    fn supported_verify_schemes(&self) -> Vec<rustls::SignatureScheme> {
        rustls::crypto::aws_lc_rs::default_provider()
            .signature_verification_algorithms
            .supported_schemes()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use rustls::client::danger::ServerCertVerifier;
    use rustls::pki_types::{CertificateDer, ServerName, UnixTime};

    const HEX: &str = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08";

    fn verify(pins: Vec<Fingerprint>, cert: &[u8]) -> Result<(), rustls::Error> {
        PinnedServerCert { pins }
            .verify_server_cert(
                &CertificateDer::from(cert.to_vec()),
                &[],
                &ServerName::try_from("db.internal").unwrap(),
                &[],
                UnixTime::now(),
            )
            .map(|_| ())
    }

    #[test]
    fn parses_plain_and_openssl_style_fingerprints() {
        let plain = parse_pins(HEX).unwrap();
        let colons: String = HEX
            .to_uppercase()
            .as_bytes()
            .chunks(2)
            .map(|pair| std::str::from_utf8(pair).unwrap())
            .collect::<Vec<_>>()
            .join(":");
        assert_eq!(parse_pins(&colons).unwrap(), plain);
        assert_eq!(plain[0][0], 0x9f);
        assert_eq!(parse_pins(&format!("{HEX}, {colons}")).unwrap().len(), 2);
    }

    #[test]
    fn refuses_a_malformed_fingerprint() {
        assert!(parse_pins("abcd").is_err());
        assert!(parse_pins(&HEX.replace('9', "z")).is_err());
    }

    #[test]
    fn accepts_only_the_pinned_certificate() {
        // SHA-256("test") is HEX.
        let pins = parse_pins(HEX).unwrap();
        assert!(verify(pins.clone(), b"test").is_ok());
        assert!(matches!(
            verify(pins, b"another certificate"),
            Err(rustls::Error::InvalidCertificate(
                rustls::CertificateError::ApplicationVerificationFailure
            ))
        ));
    }
}
