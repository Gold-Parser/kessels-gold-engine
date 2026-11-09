# Test image for the php port: toolchain + python3 (template expander). Run through docker-compose.yml.
FROM php:8.3-cli
RUN apt-get update && apt-get install -y --no-install-recommends python3 && rm -rf /var/lib/apt/lists/*
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 PYTHONDONTWRITEBYTECODE=1 ONLY=php
WORKDIR /work
CMD ["bash", "./verify.sh"]
