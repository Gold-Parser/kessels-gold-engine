# Test image for the dart port: the official Dart SDK image + python3 (template expander). Run through docker-compose.yml.
# NOTE: not built or run by the author (the port was tested with a locally installed Dart 3.14.2).
FROM dart:stable
RUN apt-get update && apt-get install -y --no-install-recommends python3 && rm -rf /var/lib/apt/lists/*
ENV PYTHONDONTWRITEBYTECODE=1 ONLY=dart
WORKDIR /work
CMD ["bash", "./verify.sh"]
