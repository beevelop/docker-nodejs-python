# syntax=docker/dockerfile:1
# check=error=true
ARG TARGETARCH

FROM node:24.23.0-trixie-slim@sha256:83079001d4ca6bf276035aa1c7b819b9542fc87a858a4fdc52ccc014bbf92143 AS node-24
FROM node-24 AS node-amd64
FROM node-24 AS node-arm64
# Use Node 22 Bookworm where the official Node 24 images omit arm/v7.
FROM node:22.23.5-bookworm-slim@sha256:be979e5523c76fa4d5ca4ebd3099078f220aa47ec39c48ad5b5df9314debd6eb AS node-arm

FROM node-${TARGETARCH} AS runtime
ARG TARGETARCH

LABEL org.opencontainers.image.title="Beevelop Node.js and Python" \
      org.opencontainers.image.description="Node.js, npm, Yarn Classic, and Debian Python tooling" \
      org.opencontainers.image.source="https://github.com/beevelop/docker-nodejs-python" \
      org.opencontainers.image.licenses="MIT"

# Keep these version-specific ports until the official Node images bundle npm with tar 8.
RUN --mount=type=bind,source=patches,target=/tmp/npm-patches \
    set -eu; \
    apt-get update; \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        gnupg \
        lsb-release \
        patch \
        python-is-python3 \
        python3 \
        python3-dev \
        python3-pip \
        python3-venv \
        python3-virtualenv; \
    case "$TARGETARCH" in \
        amd64|arm64) npm_version=11.21.3 ;; \
        arm) npm_version=10.9.9 ;; \
        *) echo "Unsupported npm archive patch architecture: $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    npm_dir=/usr/local/lib/node_modules/npm; \
    npm_tar_dir="$npm_dir/node_modules/tar"; \
    test "$(npm --version)" = "$npm_version"; \
    test "$(node -p "require('$npm_tar_dir/package.json').version")" = 7.5.22; \
    tmp_dir=$(mktemp -d); \
    trap 'rm -rf "$tmp_dir"' EXIT; \
    curl --fail --silent --show-error --location --retry 4 \
        https://registry.npmjs.org/tar/-/tar-8.1.2.tgz \
        --output "$tmp_dir/npm-tar.tgz"; \
    printf '%s  %s\n' cb37600ca3ea445944601b532553fdd614f6cf24f069d4730002e519c7261a1358b9c576889c928502d3752021fd863d79f2e68cd8e492db2f03085583a4a27f "$tmp_dir/npm-tar.tgz" \
        | sha512sum --check --strict; \
    patch --batch --forward --fuzz=0 -p1 -d "$npm_dir" < "/tmp/npm-patches/npm-$npm_version-tar-8.patch"; \
    rm -rf "$npm_tar_dir"; \
    mkdir "$npm_tar_dir"; \
    tar -xzf "$tmp_dir/npm-tar.tgz" -C "$npm_tar_dir" --strip-components=1 --no-same-owner; \
    apt-get purge -y patch; \
    rm -rf /var/lib/apt/lists/*

ENV TERM=xterm

ENTRYPOINT []
CMD ["/bin/bash"]
