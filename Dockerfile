# Toolchains for every port, so ./verify.sh runs all samples and template tests without installing anything locally.
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive \
    DOTNET_CLI_TELEMETRY_OPTOUT=1 \
    DOTNET_NOLOGO=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    GOTOOLCHAIN=local \
    RUSTUP_HOME=/usr/local/rustup \
    CARGO_HOME=/usr/local/cargo \
    PATH=/usr/local/cargo/bin:/usr/local/go/bin:$PATH

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        ca-certificates curl bash diffutils zip unzip git \
        python3 python-is-python3 ruby php-cli php-mbstring \
        nodejs npm \
        openjdk-21-jdk-headless \
        g++ make \
        dotnet-sdk-8.0 \
        fpc \
    && rm -rf /var/lib/apt/lists/*

# TypeScript compiler (the TypeScript sample needs tsc and installs @types/node itself).
RUN npm install -g typescript@5 && npm cache clean --force

# Current stable Rust (Ubuntu's apt cargo is 1.75, too old for this crate).
RUN curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable

# Go 1.24 (go/go.mod requires it; Ubuntu 24.04 ships 1.22).
ARG GO_VERSION=1.24.5
RUN curl -fsSL "https://go.dev/dl/go${GO_VERSION}.linux-$(dpkg --print-architecture).tar.gz" | tar -C /usr/local -xz

WORKDIR /work
CMD ["./verify.sh"]
