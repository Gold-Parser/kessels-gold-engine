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
NEED_MORE_SYMBOL = -2  # returned instead of a token when a chunked input must be extended first


class DfaTokenizer:
    """Longest-match scanner that also tracks line and column."""

    __slots__ = ("_tables", "_initial", "_text", "_units", "_length", "_pos", "_base", "final", "line", "column")

    def __init__(self, tables: "FlatTables | Grammar", text: Utf16Text, *, line: int = 1, column: int = 1,
                 offset: int = 0, final: bool = True) -> None:
        """``line``/``column``/``offset`` give the position of the first unit of ``text`` (used when a
        chunked input continues); ``final=False`` means more input may follow, so a token that touches
        the end of ``text`` is not decided yet and :meth:`next_token` returns ``NEED_MORE_SYMBOL``."""
        if not isinstance(tables, FlatTables):
            tables = FlatTables(tables)
        self._tables = tables
        self._initial = tables.grammar.initial_dfa_state
        self._text = text
        self._units = text.units
        self._length = len(text)
        self._pos = 0
        self._base = offset
        self.final = final
        self.line = line
        self.column = column

    @property
    def offset(self) -> int:
        """Absolute index (UTF-16 units) of the next unit to read."""
        return self._base + self._pos

    @property
    def remaining(self) -> memoryview:
        """The units that have not been consumed yet."""
        return self._units[self._pos:]

    def next_token(self) -> tuple[int, memoryview | None]:
        """Return ``(symbol, data)``; EOF is ``(0, None)``."""
        pos, length, units = self._pos, self._length, self._units
        tables = self._tables
        accept, ascii_rows = tables.dfa_accept, tables.dfa_ascii
        if pos >= length:
            return (EOF_SYMBOL, None) if self.final else (NEED_MORE_SYMBOL, None)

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

        if pos + run >= length and not self.final:
            return NEED_MORE_SYMBOL, None  # the match might still grow
        accept_symbol = accept[dfa]
        if accept_symbol >= 0:
            return accept_symbol, self._read(run)
        if accept_dfa >= 0:
            return accept[accept_dfa], self._read(accept_len)
        return ERROR_SYMBOL, self._read(1)

    def skip_line_comment(self) -> bool:
        """Skip to the end of the current line (including its line break).

        Returns ``False`` when a chunked input ended before the line break (or right after a CR that
        might be followed by an LF); the units seen so far are consumed and the call is repeated
        after more input arrived."""
        units, length, pos = self._units, self._length, self._pos
        while pos < length and units[pos] != _CR and units[pos] != _LF:
            pos += 1
        if not self.final and (pos >= length or (units[pos] == _CR and pos + 1 >= length)):
            self._pos = pos
            return False
        if pos < length and units[pos] == _CR:
            pos += 1
        if pos < length and units[pos] == _LF:
            pos += 1
        self._pos = pos
        self.line += 1
        self.column = 1
        return True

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
