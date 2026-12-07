#!/usr/bin/env bash
# Download a prebuilt PDFium dynamic library into ./lib/.
# Source: github.com/bblanchon/pdfium-binaries (community builds of Google PDFium).
#
# wayvo-rs binds to this lib at runtime via WAYVO_RS_PDFIUM_LIB or ./lib (default).

set -euo pipefail

# Must match the pdfium-render feature in Cargo.toml (default: pdfium_latest, currently 7881).
# Override with PDFIUM_VERSION=chromium/<N> if you pin a different pdfium-render feature.
PDFIUM_VERSION="${PDFIUM_VERSION:-chromium/7881}"
LIB_DIR="${LIB_DIR:-./lib}"

uname_s="$(uname -s)"
uname_m="$(uname -m)"

case "${uname_s}/${uname_m}" in
  Darwin/arm64)        ASSET="pdfium-mac-arm64.tgz" ;;
  Darwin/x86_64)       ASSET="pdfium-mac-x64.tgz" ;;
  Linux/x86_64)        ASSET="pdfium-linux-x64.tgz" ;;
  Linux/aarch64)       ASSET="pdfium-linux-arm64.tgz" ;;
  MINGW*/x86_64|MSYS*/x86_64|CYGWIN*/x86_64) ASSET="pdfium-win-x64.tgz" ;;
  *)
    echo "[fetch-pdfium] unsupported platform: ${uname_s}/${uname_m}" >&2
    exit 1
    ;;
esac

URL="https://github.com/bblanchon/pdfium-binaries/releases/download/${PDFIUM_VERSION}/${ASSET}"

echo "[fetch-pdfium] platform: ${uname_s}/${uname_m}"
echo "[fetch-pdfium] version:  ${PDFIUM_VERSION}"
echo "[fetch-pdfium] asset:    ${ASSET}"
echo "[fetch-pdfium] url:      ${URL}"

mkdir -p "${LIB_DIR}"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

curl --fail --location --show-error --silent --output "${TMP}/${ASSET}" "${URL}"
tar -xzf "${TMP}/${ASSET}" -C "${TMP}"

# Layout in the tarball: lib/libpdfium.dylib (or .so), bin/pdfium.dll on Windows — copy that to LIB_DIR.
SRC_LIB="$(find "${TMP}" -mindepth 2 -maxdepth 2 -type f \( -name 'libpdfium.*' -o -name 'pdfium.dll' \) | head -n1)"
if [[ -z "${SRC_LIB}" ]]; then
  echo "[fetch-pdfium] could not find libpdfium.* in tarball" >&2
  ls -R "${TMP}" >&2
  exit 1
fi

cp -f "${SRC_LIB}" "${LIB_DIR}/"
echo "[fetch-pdfium] installed $(basename "${SRC_LIB}") → ${LIB_DIR}/"
ls -lh "${LIB_DIR}/"
