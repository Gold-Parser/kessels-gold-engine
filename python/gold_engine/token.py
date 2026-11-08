"""Parse tree node.

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
"""

from __future__ import annotations

from dataclasses import dataclass, field

from .text import decode_units


@dataclass(slots=True)
class Token:
    """Terminal (``reduction_rule == -1``) or reduction node.

    ``line``/``column`` are 1-based and mark the first unit of the token.
    """

    reduction_rule: int
    symbol: int
    data: memoryview | None  # zero-copy view into the input text
    line: int
    column: int
    children: list["Token"] = field(default_factory=list)
    # Span: ``offset``/``end_offset`` are UTF-16 code-unit indexes from the start of the input
    # (end exclusive); ``end_line``/``end_column`` is the position just after the last unit.
    # A reduction spans its first to its last child (an empty reduction sits at the lookahead).
    offset: int = 0
    end_line: int = 0
    end_column: int = 0
    end_offset: int = 0

    @property
    def is_reduction(self) -> bool:
        return self.reduction_rule >= 0

    @property
    def data_text(self) -> str | None:
        """The token text as ``str`` (allocates), or ``None`` when absent."""
        return None if self.data is None else decode_units(self.data)
