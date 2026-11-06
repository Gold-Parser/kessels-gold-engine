"""Optional debug trace sink.

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
"""

from __future__ import annotations

import sys
from typing import Protocol, TextIO


class ParseTrace(Protocol):
    """Receives one finished trace line (no trailing newline) per call."""

    def write(self, line: str) -> None: ...


class ConsoleTrace:
    """Writes each line plus ``\\n`` to a text stream (stdout by default)."""

    def __init__(self, stream: TextIO | None = None) -> None:
        self._stream = stream

    def write(self, line: str) -> None:
        (self._stream or sys.stdout).write(line + "\n")
