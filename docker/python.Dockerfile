# Test image for the python port: toolchain + python3 (template expander). Run through docker-compose.yml.
FROM python:3.13-slim
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 PYTHONDONTWRITEBYTECODE=1 ONLY=python
WORKDIR /work
CMD ["bash", "./verify.sh"]
