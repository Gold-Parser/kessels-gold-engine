# Test image for the d port: LDC + python3 (template expander). Run through docker-compose.yml.
FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends ldc python3 ca-certificates && rm -rf /var/lib/apt/lists/*
ENV PYTHONDONTWRITEBYTECODE=1 ONLY=d
WORKDIR /work
CMD ["bash", "./verify.sh"]
