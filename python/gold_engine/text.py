"""UTF-16 input text with zero-copy slices.

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
"""

from __future__ import annotations

import sys
from pathlib import Path

_NATIVE_CODEC = "utf-16-le" if sys.byteorder == "little" else "utf-16-be"


class Utf16Text:
    """Immutable sequence of UTF-16 code units backed by a ``memoryview``.

    The text is encoded once in native byte order and viewed as unsigned 16-bit
    integers; :meth:`slice` returns sub-views that share the same buffer.
    """

    __slots__ = ("_units",)

    def __init__(self, units: memoryview) -> None:
        self._units = units

    @classmethod
    def from_string(cls, text: str) -> "Utf16Text":
        raw = text.encode(_NATIVE_CODEC, "surrogatepass")
        return cls(memoryview(raw).cast("H"))

    @classmethod
    def from_file(cls, path: "str | Path") -> "Utf16Text":
        """Read a file; BOM sniffing: UTF-8 / UTF-16LE / UTF-16BE, default UTF-8."""
        data = Path(path).read_bytes()
        if data.startswith(b"\xef\xbb\xbf"):
            text = data[3:].decode("utf-8")
        elif data.startswith(b"\xff\xfe"):
            text = data[2:].decode("utf-16-le", "surrogatepass")
        elif data.startswith(b"\xfe\xff"):
            text = data[2:].decode("utf-16-be", "surrogatepass")
        else:
            text = data.decode("utf-8")
        return cls.from_string(text)

    @property
    def units(self) -> memoryview:
        return self._units

    def __len__(self) -> int:
        return len(self._units)

    def at(self, index: int) -> int:
        return self._units[index]

    def slice(self, start: int, length: int) -> memoryview:
        """Zero-copy view of ``length`` code units starting at ``start``."""
        return self._units[start : start + length]


def decode_units(view: memoryview) -> str:
    """Materialise a code-unit view as a ``str``."""
    return view.tobytes().decode(_NATIVE_CODEC, "surrogatepass")
