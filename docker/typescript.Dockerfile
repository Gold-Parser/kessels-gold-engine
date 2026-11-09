# Test image for the typescript port: toolchain + python3 (template expander). Run through docker-compose.yml.
FROM node:22-slim
RUN apt-get update && apt-get install -y --no-install-recommends python3 && rm -rf /var/lib/apt/lists/*
RUN npm install -g typescript@5 && npm cache clean --force
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 PYTHONDONTWRITEBYTECODE=1 ONLY=typescript
WORKDIR /work
CMD ["bash", "./verify.sh"]
