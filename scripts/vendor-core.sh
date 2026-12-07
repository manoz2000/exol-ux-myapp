#!/bin/sh
# Upgrades the vendored @wayvo-ai/core: downloads the given version from GitHub Packages into vendor/, removes the
# previous tarball and points package.json and the lockfile at the new file.
#
#   pnpm core:vendor 2.11.4
#
# Needs a GitHub token with read:packages in your user-level ~/.npmrc (//npm.pkg.github.com/:_authToken=…). Only the
# person upgrading needs it: installs, CI and the Docker build read the committed tarball.
set -eu

version="${1:-}"
if [ -z "$version" ]; then
  echo "Usage: pnpm core:vendor <version>" >&2
  exit 1
fi

cd "$(dirname "$0")/.."
mkdir -p vendor
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Download first, so a failed download leaves the current tarball in place.
(cd "$tmp" && npm pack "@wayvo-ai/core@$version" --registry=https://npm.pkg.github.com >/dev/null)
file="wayvo-ai-core-$version.tgz"
[ -f "$tmp/$file" ] || { echo "npm pack did not produce $file" >&2; exit 1; }

rm -f vendor/wayvo-ai-core-*.tgz
mv "$tmp/$file" "vendor/$file"
pnpm add "@wayvo-ai/core@file:vendor/$file"
echo "Vendored @wayvo-ai/core $version as vendor/$file. Commit vendor/, package.json and pnpm-lock.yaml together."
