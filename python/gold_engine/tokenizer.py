"""DFA tokenizer (``RetrieveToken`` / ``ReadString`` of the C engine).

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
"""

from __future__ import annotations

from .enums import EOF_SYMBOL, ERROR_SYMBOL
from .grammar import Grammar
from .text import Utf16Text

_CR = 13
_LF = 10


class DfaTokenizer:
    """Longest-match scanner that also tracks line and column."""

    __slots__ = ("_states", "_initial", "_text", "_units", "_length", "_pos", "line", "column")

    def __init__(self, grammar: Grammar, text: Utf16Text) -> None:
        self._states = grammar.dfa_states
        self._initial = grammar.initial_dfa_state
        self._text = text
        self._units = text.units
        self._length = len(text)
        self._pos = 0
        self.line = 1
        self.column = 1

    def next_token(self) -> tuple[int, memoryview | None]:
        """Return ``(symbol, data)``; EOF is ``(0, None)``."""
        pos, length, units, states = self._pos, self._length, self._units, self._states
        if pos >= length:
            return EOF_SYMBOL, None

        dfa = self._initial
        run = 0
        accept_dfa = -1
        accept_len = 0
        while pos + run < length:
            state = states[dfa]
            if state.accept_symbol >= 0:
                accept_dfa = dfa
                accept_len = run
            unit = units[pos + run]
            for edge in state.edges:
                if edge.character_set.contains(unit):
                    dfa = edge.target_state
                    break
            else:
                break
            run += 1

        accept_symbol = states[dfa].accept_symbol
        if accept_symbol >= 0:
            return accept_symbol, self._read(run)
        if accept_dfa >= 0:
            return states[accept_dfa].accept_symbol, self._read(accept_len)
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
