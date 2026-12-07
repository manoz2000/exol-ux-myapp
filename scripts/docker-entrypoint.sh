#!/bin/sh
# Exports every file in $SECRETS_DIR (default /mnt/secrets) as an environment variable named after the
# file, then runs the container command. The GKE Secret Manager CSI driver mounts secrets as files and
# this cluster does not sync them into a Kubernetes Secret, while the app reads them from the environment.
# A variable already set in the environment wins over the file; files whose names are not valid variable
# names are skipped.
set -eu

dir="${SECRETS_DIR:-/mnt/secrets}"
if [ -d "$dir" ]; then
  for file in "$dir"/*; do
    [ -f "$file" ] || continue
    name=$(basename "$file")
    case "$name" in
      [!A-Za-z_]* | *[!A-Za-z0-9_]*) continue ;;
    esac
    if eval "[ -z \"\${$name+set}\" ]"; then
      value=$(cat "$file")
      export "$name=$value"
    fi
  done
fi

# The app database from DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD (and DB_SSLMODE, DB_SEARCH_PATH) when DB_HOST is
# set: core and wayvo-rs both read it as DATABASE_URL. With DB_HOST unset, DATABASE_URL is used as given.
if [ -n "${DB_HOST:-}" ]; then
  DATABASE_URL=$(node /usr/local/lib/database-url.mjs)
  export DATABASE_URL
fi

# Interim: with WAYVO_RS_EMBEDDED=1, run the embedded wayvo-rs (Command Center embeddings) beside Next.js.
# It listens on loopback only, so the token that guards it never leaves the container: one is generated
# per start unless WAYVO_RS_TOKEN is already set, and Next.js inherits it with WAYVO_RS_URL. It shares the
# app's DATABASE_URL and KB_BUCKET. The loop restarts it if it exits; tini -g stops both on SIGTERM.
rs_bin=/opt/wayvo-rs/wayvo-rs
if [ "${WAYVO_RS_EMBEDDED:-0}" = 1 ] && [ -x "$rs_bin" ]; then
  rs_port="${WAYVO_RS_PORT:-8787}"
  if [ -z "${WAYVO_RS_TOKEN:-}" ]; then
    WAYVO_RS_TOKEN=$(od -An -N32 -tx1 /dev/urandom | tr -d ' \n')
  fi
  export WAYVO_RS_TOKEN
  export WAYVO_RS_URL="http://127.0.0.1:$rs_port"
  (
    cd /opt/wayvo-rs
    export WAYVO_RS_BIND="127.0.0.1:$rs_port"
    export WAYVO_STORAGE_PROVIDER="${WAYVO_STORAGE_PROVIDER:-gcs}"
    export WAYVO_RS_MODULES="${WAYVO_RS_MODULES:-embed,utils}"
    export LD_LIBRARY_PATH="/opt/wayvo-rs/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    # node-postgres' sslmode=no-verify (encrypted, certificate not checked) is not a value the Rust
    # driver parses, so wayvo-rs is given sslmode=require. It always verifies the server certificate:
    # against the system CA store, or against the fingerprint in WAYVO_RS_PG_TLS_PIN_SHA256 when the
    # database's certificate is one no CA vouches for (set it in the deployment's environment).
    case "${DATABASE_URL:-}" in
      *sslmode=no-verify*)
        export DATABASE_URL="$(printf '%s' "$DATABASE_URL" | sed 's/sslmode=no-verify/sslmode=require/')"
        ;;
    esac
    while :; do
      "$rs_bin" || echo "wayvo-rs exited with status $?; restarting in 5s" >&2
      sleep 5
    done
  ) &
fi

exec "$@"
