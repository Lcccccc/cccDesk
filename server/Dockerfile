FROM rust:1-bookworm AS builder

WORKDIR /src

RUN apt-get update && apt-get install -y --no-install-recommends \
    pkg-config libssl-dev \
    && rm -rf /var/lib/apt/lists/*

COPY Cargo.toml Cargo.lock ./
COPY src ./src

RUN cargo build --release --bin ccc-server

FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates libssl3 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY --from=builder /src/target/release/ccc-server /usr/local/bin/ccc-server

ENV SIGNALING_HOST=0.0.0.0 \
    SIGNALING_PORT=8877 \
    RELAY_PORT=21117 \
    DATA_FILE=/app/data/db.json \
    UPDATES_DIR=/app/updates

EXPOSE 8877 21117

CMD ["ccc-server"]
