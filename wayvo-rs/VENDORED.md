# Vendored wayvo-rs (interim)

This folder is an Exol fork of the wayvo-rs service (Command Center embeddings and KB document
ingestion), taken from `wayvo-ai/wayvo-rs` at commit `adee09e` ("Notify core when a document reaches
ready or error"). Only what the build needs is copied: `Cargo.toml`, `Cargo.lock`,
`rust-toolchain.toml`, `src/` and the two fetch scripts.

Changes from upstream:

- GCS only. The S3 and Azure Blob readers, the AWS Secrets Manager lookup for the database URL
  (`DATABASE_URL` is required), the baked-in AWS RDS CA bundle (`certs/`) and their crates (aws-*,
  azure_*, reqwest, hmac, sha2, base64, url, async-trait, rustls-pemfile) are removed.
  `WAYVO_STORAGE_PROVIDER` and the payload's `storageProvider` accept only `gcs`.
- `WAYVO_RS_PG_TLS_PIN_SHA256` (Exol only): the SHA-256 fingerprint of the Postgres server certificate to accept,
  several separated by commas. Exol's app database presents a self-signed certificate that no CA store can verify,
  and its `DATABASE_URL` says `sslmode=no-verify`, which the Rust driver cannot parse. The entrypoint rewrites that
  to `sslmode=require`, and wayvo-rs then accepts only the pinned certificate. There is no mode that skips
  verification (upstream's local `WAYVO_RS_PG_TLS_INSECURE` change is not carried). When the database's
  certificate is replaced, add the new fingerprint before the switch and remove the old one after.

It is an interim measure until wayvo-rs gets its own Exol repo and image. Until then:

- The root `Dockerfile` builds it (the `wayvo-rs-*` stages) and puts the binary, the pinned nomic model and
  PDFium under `/opt/wayvo-rs` in the app image. Nothing is downloaded at container start.
- `scripts/docker-entrypoint.sh` starts it beside Next.js on `127.0.0.1:8787` when
  `WAYVO_RS_EMBEDDED=1` (set in the app's `deploy/values-<env>.yaml`). It generates a per-start `WAYVO_RS_TOKEN`
  unless one is set, points `WAYVO_RS_URL` at itself, reuses the app's `DATABASE_URL` and `KB_BUCKET`,
  and defaults `WAYVO_STORAGE_PROVIDER` to `gcs`. Once wayvo-rs runs as its own service, drop
  `WAYVO_RS_EMBEDDED` and set `WAYVO_RS_URL` and `WAYVO_RS_TOKEN` to that service instead.
- Locally, `pnpm dev` (`scripts/dev.mjs`) does the same when `WAYVO_RS_EMBEDDED=1` is in the environment
  or a `.env` file: it fetches the model and PDFium into `wayvo-rs/model` and `wayvo-rs/lib` on first run,
  builds with `cargo`, and runs wayvo-rs beside `next dev`. `pnpm dev:next` runs Next.js alone.
- To take upstream fixes, apply them here by hand (or diff against the commit above): a straight
  re-copy would bring back the removed AWS and Azure code.

Keep the model revision in `scripts/fetch-model.sh` unchanged: stored vectors depend on it.
