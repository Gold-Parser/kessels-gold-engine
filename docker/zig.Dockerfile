# Test image for the zig port: Zig 0.17.1 from the PyPI package "ziglang" + python3 (template expander).
# Run through docker-compose.yml. NOTE: not built or run by the author (tested with the same pip package, installed locally).
FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends python3 python3-pip ca-certificates && rm -rf /var/lib/apt/lists/* \
 && pip3 install --no-cache-dir --break-system-packages ziglang==0.17.1 \
 && printf '#!/bin/sh\nexec python3 -m ziglang "$@"\n' > /usr/local/bin/zig && chmod +x /usr/local/bin/zig
ENV PYTHONDONTWRITEBYTECODE=1 ONLY=zig
WORKDIR /work
CMD ["bash", "./verify.sh"]
