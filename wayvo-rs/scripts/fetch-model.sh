#!/usr/bin/env bash
# Download nomic-embed-text-v1.5 model artifacts into ./model/
# Run during Docker build so the runtime image is self-contained (Lambda/Fargate
# VPC has no HF Hub egress). Idempotent — skips files that already exist.

set -euo pipefail

MODEL_REPO="${MODEL_REPO:-nomic-ai/nomic-embed-text-v1.5}"
# Pinned commit of nomic-ai/nomic-embed-text-v1.5. tests/fixtures/ts_embeddings.json
# (the parity snapshot) and the CI model cache key both depend on it. Changing it
# means regenerating the snapshot: see README "Parity testing".
MODEL_REVISION="${MODEL_REVISION:-e9b6763023c676ca8431644204f50c2b100d9aab}"
MODEL_DIR="${MODEL_DIR:-./model}"
BASE_URL="https://huggingface.co/${MODEL_REPO}/resolve/${MODEL_REVISION}"

mkdir -p "${MODEL_DIR}"

fetch() {
  local name="$1"
  local dest="${MODEL_DIR}/${name}"
  if [[ -f "${dest}" ]]; then
    echo "[fetch-model] ${name} already present, skipping"
    return
  fi
  echo "[fetch-model] ${name} from ${BASE_URL}/${name}"
  curl --fail --location --show-error --silent \
       --output "${dest}.tmp" \
       "${BASE_URL}/${name}"
  mv "${dest}.tmp" "${dest}"
}

fetch "config.json"
fetch "tokenizer.json"
fetch "model.safetensors"

echo "[fetch-model] done"
ls -lh "${MODEL_DIR}"
