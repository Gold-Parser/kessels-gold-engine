#!/usr/bin/env python3
"""Writes a large deterministic Calc expression: gen_calc_input.py OUT [megabytes=6]."""
import random
import sys

random.seed(7)
target = int(float(sys.argv[2] if len(sys.argv) > 2 else 6) * 1_000_000)
parts, size = [], 0
while size < target:
    line = (f"{random.randint(1, 99999)} + {random.randint(1, 999)} * ({random.randint(1, 99)} - "
            f"{random.randint(1, 99)}) / -{random.randint(1, 9)}\n    + ")
    parts.append(line)
    size += len(line)
open(sys.argv[1], "w").write("".join(parts) + "1\n")
