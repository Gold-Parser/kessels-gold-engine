# Test image for the ruby port: toolchain + python3 (template expander). Run through docker-compose.yml.
FROM ruby:3.3-slim
RUN apt-get update && apt-get install -y --no-install-recommends python3 && rm -rf /var/lib/apt/lists/*
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 PYTHONDONTWRITEBYTECODE=1 ONLY=ruby
WORKDIR /work
CMD ["bash", "./verify.sh"]
