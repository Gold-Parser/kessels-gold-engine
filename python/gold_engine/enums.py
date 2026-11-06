"""Enumerations shared by the engine.

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
Numeric values are identical to the ``#define`` constants of engine.h.
"""

from __future__ import annotations

from enum import IntEnum


class SymbolKind(IntEnum):
    """Kind of a grammar symbol (``SYMBOL*`` in engine.h)."""

    NON_TERMINAL = 0
    TERMINAL = 1
    WHITE_SPACE = 2
    EOF = 3
    COMMENT_START = 4
    COMMENT_END = 5
    COMMENT_LINE = 6
    ERROR = 7


class ActionKind(IntEnum):
    """Kind of an LALR table action (``ACTION*`` in engine.h)."""

    SHIFT = 1
    REDUCE = 2
    GOTO = 3
    ACCEPT = 4


class ParseStatus(IntEnum):
    """Outcome of a parse (``PARSE*`` in engine.h)."""

    ACCEPT = 0
    LEXICAL_ERROR = 1
    TOKEN_ERROR = 2
    SYNTAX_ERROR = 3
    COMMENT_ERROR = 4
    MEMORY_ERROR = 5  # kept for numeric parity; never produced in Python

    @property
    def display_name(self) -> str:
        """CamelCase name, e.g. ``LexicalError``."""
        return self.name.title().replace("_", "")


# GOLD convention hard-coded by the original engine.
EOF_SYMBOL = 0
ERROR_SYMBOL = 1
