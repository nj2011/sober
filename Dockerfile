# ──────────────────────────────────────────────────────────────────────
# Cloudflare Challenge Solver — Docker image for Render
#
# Mirrors the GitHub Actions build:
#   cargo build --release --locked --bins --target <os>
#   (requires NASM installed)
#
# Stages:
#   1. BUILD  — compile Rust binaries (cf-solve, cf-request, cf-sites, cf-fetch)
#   2. RUNTIME — expose the four executables from the builder image
# ──────────────────────────────────────────────────────────────────────
FROM rust:latest AS builder

RUN apt-get update && apt-get install -y nasm \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY Cargo.toml .
COPY Cargo.lock .

# Build all four binaries into the target OS
RUN cargo build --release --locked --bins --target x86_64-unknown-linux-gnu

# ──────────────────────────────────────────────────────────────────────
# Runtime stage — slim Alpine, copies only what's needed
# ──────────────────────────────────────────────────────────────────────
FROM alpine:3.20 AS runtime

LABEL maintainer="nj2011 <nielsenhermosajandoc@gmail.com>"
LABEL version="0.1.0"

# Copy compiled binaries from builder
COPY --from=builder /usr/local/cargo/bin/cf-solve /usr/local/bin/cf-solve
COPY --from=builder /usr/local/cargo/bin/cf-request /usr/local/bin/cf-request
COPY --from=builder /usr/local/cargo/bin/cf-sites /usr/local/bin/cf-sites
COPY --from=builder /usr/local/cargo/bin/cf-fetch /usr/local/bin/cf-fetch

# Optional: copy README/docs if desired
# COPY README.md /usr/share/doc/Cloudflare-Challenge-Solver.md

ENTRYPOINT ["cf-solve"]
CMD [""]
