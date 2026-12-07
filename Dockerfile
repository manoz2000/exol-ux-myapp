# syntax=docker/dockerfile:1.10
#
# Self-contained production image for Kubernetes (GKE). The app is baked in: nothing is downloaded at boot.
#
# Build (no secrets: the private @wayvo-ai/core package is installed from the tarball in vendor/):
#
#   docker build -t exol-ux-changeMe .
#
# Build on a machine of the target architecture (or expect a very slow emulated build): the image ships
# native bindings (@napi-rs/canvas, sharp) for the arch it was built on. `next build` needs ~10 GB of RAM.

FROM node:24-trixie-slim AS base
ENV PNPM_HOME=/pnpm \
    PATH=/pnpm:$PATH \
    NEXT_TELEMETRY_DISABLED=1
RUN corepack enable
WORKDIR /app

# --- wayvo-rs (Command Center embeddings) --------------------------------------------------------
# Interim: wayvo-rs/ is a GCS-only fork of the wayvo-rs service (see wayvo-rs/VENDORED.md). It runs in
# the same container as Next.js, on 127.0.0.1:8787, started by docker-entrypoint.sh. These stages
# come first: the Node stage below waits for the Rust build, so the two heavy builds run one after the other.
FROM debian:trixie-slim AS wayvo-rs-assets
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates tar && rm -rf /var/lib/apt/lists/*
COPY wayvo-rs/scripts/fetch-model.sh wayvo-rs/scripts/fetch-pdfium.sh /usr/local/bin/
# Pinned nomic embedding model (768 dims; keep the revision unchanged for existing vectors) + PDFium.
RUN MODEL_DIR=/out/model bash /usr/local/bin/fetch-model.sh \
    && LIB_DIR=/out/lib bash /usr/local/bin/fetch-pdfium.sh

# One RUN, for the same reason as the Node stage: the compiled dependencies (over 1 GB) are deleted in the step that
# made them, so the layer keeps only the binary.
FROM rust:1.98-trixie AS wayvo-rs-build
WORKDIR /src
# rust-toolchain.toml stays out: it names the channel "1.98", which rustup treats as a different toolchain from the
# image's 1.98.x and downloads again (0.5 GB), with rustfmt and clippy the build does not use. The image tag pins
# the same version.
COPY wayvo-rs/Cargo.toml wayvo-rs/Cargo.lock ./
COPY wayvo-rs/src ./src
RUN cargo build --release --locked --bin wayvo-rs \
    && cp target/release/wayvo-rs /wayvo-rs \
    && rm -rf target "$CARGO_HOME/registry" "$CARGO_HOME/git"

# --- build ---------------------------------------------------------------------------------------
# One stage and one RUN on purpose. A CI runner has about 14 GB of free disk, and every layer stays on it until the
# build ends: node_modules (3 GB) and .next (2 GB) in layers of their own left no room for the image scan that
# follows the build. Here they are installed, used and deleted inside one RUN, so the layer keeps only the
# standalone tree. The cost is that a source change reinstalls the dependencies; CI starts with no cache anyway.
FROM base AS builder
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*
# pnpm 11 checks node_modules against the lockfile before running a script and would reinstall; the install below
# is from the frozen lockfile already.
ENV pnpm_config_verify_deps_before_run=false
# Nothing keeps .next/cache past this stage, so skip writing Turbopack's build cache (see next.config.ts).
ENV TURBOPACK_BUILD_CACHE=off
# @wayvo-ai/core is installed from the tarball committed under vendor/ (package.json names the file), so the
# install needs no registry token and a plain `docker build .` works.
COPY . .
# Makes this stage wait for the Rust build. BuildKit runs independent stages at the same time, and on a CI runner
# (2 CPUs, about 8 GB of memory) cargo and `next build` together run out of memory and crawl. The file is not used
# here; the RUN below removes it with the rest of /tmp.
COPY --from=wayvo-rs-build /wayvo-rs /tmp/wayvo-rs-built
# The store is on the same filesystem as node_modules, so pnpm hard-links from it and the packages take their space
# once. postinstall copies core's migrations into migrations/. The standalone tree is then assembled (no docker.env:
# Kubernetes supplies the environment) and moved out before everything else is removed.
RUN pnpm install --frozen-lockfile --store-dir /pnpm/store \
    && pnpm build \
    && cp -rT public .next/standalone/public \
    && cp -rT .next/static .next/standalone/.next/static \
    && cp -rT config .next/standalone/config \
    && cp -rT migrations .next/standalone/migrations \
    && cp -rT email-templates .next/standalone/email-templates \
    && mv .next/standalone /standalone \
    && cd / && rm -rf /app /pnpm/store /root/.cache /tmp/*

# --- runtime -------------------------------------------------------------------------------------
FROM node:24-trixie-slim AS runner
WORKDIR /app
# libssl3t64 is for wayvo-rs.
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates tini libssl3t64 && rm -rf /var/lib/apt/lists/* \
    && groupadd --system --gid 1001 nodejs \
    && useradd --system --uid 1001 --gid nodejs --home-dir /app nextjs

ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    PORT=3000 \
    HOSTNAME=0.0.0.0 \
    NODE_OPTIONS="--max-old-space-size=3072 --enable-source-maps"

COPY --from=builder --chown=nextjs:nodejs /standalone ./
COPY --chmod=755 scripts/docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
# The entrypoint builds DATABASE_URL from the DB_* variables with it.
COPY scripts/database-url.mjs /usr/local/lib/database-url.mjs

# Straight from the stages that made them: an intermediate stage would store the 0.5 GB model once more.
COPY --from=wayvo-rs-build  /wayvo-rs                    /opt/wayvo-rs/wayvo-rs
COPY --from=wayvo-rs-assets /out/model                   /opt/wayvo-rs/model
COPY --from=wayvo-rs-assets /out/lib                     /opt/wayvo-rs/lib
ENV WAYVO_RS_MODEL_DIR=/opt/wayvo-rs/model \
    WAYVO_RS_PDFIUM_LIB=/opt/wayvo-rs/lib

USER 1001:1001
EXPOSE 3000
# The entrypoint script loads mounted secret files into the environment, starts wayvo-rs in the
# background when WAYVO_RS_EMBEDDED=1, and execs node, so node stays tini's direct child. -g makes
# tini forward SIGTERM to the whole process group: core's shutdown handler drains node, and wayvo-rs
# (with its restart loop) stops too.
ENTRYPOINT ["/usr/bin/tini", "-g", "--", "/usr/local/bin/docker-entrypoint.sh"]
CMD ["node", "server.js"]
