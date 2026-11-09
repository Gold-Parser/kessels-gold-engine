# Test image for the csharp port: toolchain + python3 (template expander). Run through docker-compose.yml.
FROM mcr.microsoft.com/dotnet/sdk:8.0
RUN apt-get update && apt-get install -y --no-install-recommends python3 && rm -rf /var/lib/apt/lists/*
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 PYTHONDONTWRITEBYTECODE=1 ONLY=csharp
WORKDIR /work
CMD ["bash", "./verify.sh"]
