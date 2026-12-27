# syntax=docker/dockerfile:1
# ─────────────────────────────────────────────────────────────────────
# Cloudflare Challenge Solver — Render-ready image
#
# Why Docker: Render's native runtime is read-only, so libclang
# (required by bindgen in btls-sys) cannot be installed there.
# The build stage installs all native deps, then the runtime stage
# serves cf-solve through a small HTTP wrapper (server.py).
# ─────────────────────────────────────────────────────────────────────

# ── Stage 1: build the Rust binaries ────────────────────────────────
FROM rust:1-bookworm AS builder

# nasm       -> turbojpeg / libjpeg-turbe ASM
# libclang-dev -> bindgen (btls-sys)
# cmake      -> boringssl + libjpeg-turbo builds
RUN apt-get update && apt-get install -y --no-install-recommends \
      nasm \
      libclang-dev \
      clang \
      cmake \
      python3 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Cache dependencies first, then build
COPY Cargo.toml Cargo.lock ./
COPY src ./src
COPY data ./data
COPY profiles ./profiles
COPY build.rs ./
RUN mkdir -p src/bin && cargo build --release --locked --bins

# ── Stage 2: minimal runtime with the API wrapper ───────────────────
FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
      python3 \
      ca-certificates \
      libstdc++6 \
      libgcc-s1 \
    && rm -rf /var/lib/apt/lists/*

COPY --from=builder /app/target/release/cf-solve /usr/local/bin/cf-solve
COPY server.py /app/server.py

ENV CF_SOLVE=/usr/local/bin/cf-solve
ENV PORT=10000

EXPOSE 10000
CMD ["python3", "/app/server.py"]
