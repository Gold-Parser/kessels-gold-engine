# Test image for the go port: toolchain + python3 (template expander). Run through docker-compose.yml.
FROM golang:1.24
RUN apt-get update && apt-get install -y --no-install-recommends python3 && rm -rf /var/lib/apt/lists/*
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 PYTHONDONTWRITEBYTECODE=1 ONLY=go
WORKDIR /work
CMD ["bash", "./verify.sh"]
