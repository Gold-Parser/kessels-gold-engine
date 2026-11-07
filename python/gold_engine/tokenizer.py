"""DFA tokenizer (``RetrieveToken`` / ``ReadString`` of the C engine).

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
"""

from __future__ import annotations

from .enums import EOF_SYMBOL, ERROR_SYMBOL
from .flat_tables import FlatTables
from .grammar import Grammar
from .text import Utf16Text

_CR = 13
_LF = 10


class DfaTokenizer:
    """Longest-match scanner that also tracks line and column."""

    __slots__ = ("_tables", "_initial", "_text", "_units", "_length", "_pos", "line", "column")

    def __init__(self, tables: "FlatTables | Grammar", text: Utf16Text) -> None:
        if not isinstance(tables, FlatTables):
            tables = FlatTables(tables)
        self._tables = tables
        self._initial = tables.grammar.initial_dfa_state
        self._text = text
        self._units = text.units
        self._length = len(text)
        self._pos = 0
        self.line = 1
        self.column = 1

    def next_token(self) -> tuple[int, memoryview | None]:
        """Return ``(symbol, data)``; EOF is ``(0, None)``."""
        pos, length, units = self._pos, self._length, self._units
        tables = self._tables
        accept, ascii_rows = tables.dfa_accept, tables.dfa_ascii
        if pos >= length:
            return EOF_SYMBOL, None

        dfa = self._initial
        run = 0
        accept_dfa = -1
        accept_len = 0
        while pos + run < length:
            if accept[dfa] >= 0:
                accept_dfa = dfa
                accept_len = run
            unit = units[pos + run]
            target = ascii_rows[dfa * 256 + unit] if unit < 256 else tables.dfa_next(dfa, unit)
            if target < 0:
                break
            dfa = target
            run += 1

        accept_symbol = accept[dfa]
        if accept_symbol >= 0:
            return accept_symbol, self._read(run)
        if accept_dfa >= 0:
            return accept[accept_dfa], self._read(accept_len)
        return ERROR_SYMBOL, self._read(1)

    def skip_line_comment(self) -> None:
        """Skip to the end of the current line (including its line break)."""
        units, length, pos = self._units, self._length, self._pos
        while pos < length and units[pos] != _CR and units[pos] != _LF:
            pos += 1
        if pos < length and units[pos] == _CR:
            pos += 1
        if pos < length and units[pos] == _LF:
            pos += 1
        self._pos = pos
        self.line += 1
        self.column = 1

    def _read(self, count: int) -> memoryview:
        units, length = self._units, self._length
        start = self._pos
        line, column = self.line, self.column
        for index in range(start, start + count):
            unit = units[index]
            if unit == _CR:
                if index + 1 < length and units[index + 1] != _LF:
                    line += 1
                    column = 0
            elif unit == _LF:
                line += 1
                column = 0
            column += 1
        self._pos = start + count
        self.line, self.column = line, column
        return self._text.slice(start, count)
