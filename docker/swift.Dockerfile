# Test image for the swift port: the official Swift image + python3 (template expander). Run through docker-compose.yml.
# NOTE: not built or run by the author (the port was tested with a locally installed Swift 6.0.3).
FROM swift:6.0
RUN apt-get update && apt-get install -y --no-install-recommends python3 && rm -rf /var/lib/apt/lists/*
ENV PYTHONDONTWRITEBYTECODE=1 ONLY=swift
WORKDIR /work
CMD ["bash", "./verify.sh"]
