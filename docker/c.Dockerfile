# Test image for the c port: gcc + python3 (template expander).
# Run through docker-compose.yml. NOTE: not built or run by the author (tested with gcc locally).
FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends gcc libc6-dev python3 && rm -rf /var/lib/apt/lists/*
ENV PYTHONDONTWRITEBYTECODE=1 ONLY=c
WORKDIR /work
CMD ["bash", "./verify.sh"]
