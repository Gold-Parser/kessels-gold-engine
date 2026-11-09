# Test image for the delphi port: toolchain + python3 (template expander). Run through docker-compose.yml.
FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends python3 fpc && rm -rf /var/lib/apt/lists/*
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 PYTHONDONTWRITEBYTECODE=1 ONLY=delphi
WORKDIR /work
CMD ["bash", "./verify.sh"]
