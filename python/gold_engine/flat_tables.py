"""Flat lookup tables compiled once from a :class:`Grammar`.

DFA: one row of 256 targets per state for code units below 256 (first matching edge
wins, ``-1`` = no edge); other units fall back to the edge scan.  LALR: a dense
``state x symbol`` grid of ``(target << 3) | kind`` cells (``0`` = no action) when it
stays below ``DENSE_LIMIT`` cells, otherwise the linear action scan.

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
"""

from __future__ import annotations

from array import array

from .grammar import Grammar

DENSE_LIMIT = 4_000_000


class FlatTables:
    """Immutable flat form of the DFA and LALR tables of one grammar."""

    __slots__ = ("grammar", "dfa_ascii", "dfa_accept", "lalr_dense", "symbol_count")

    def __init__(self, grammar: Grammar) -> None:
        self.grammar = grammar
        states = grammar.dfa_states
        ascii_rows = array("i", [-1]) * (len(states) * 256)
        for index, state in enumerate(states):
            base = index * 256
            for unit in range(256):
                for edge in state.edges:
                    if edge.character_set.contains(unit):
                        ascii_rows[base + unit] = edge.target_state
                        break
        self.dfa_ascii = ascii_rows
        self.dfa_accept = [state.accept_symbol for state in states]

        self.symbol_count = len(grammar.symbols)
        cells = len(grammar.lalr_states) * self.symbol_count
        dense = None
        if cells <= DENSE_LIMIT:
            dense = array("i", [0]) * cells
            for index, state in enumerate(grammar.lalr_states):
                base = index * self.symbol_count
                seen = set()
                for action in state.actions:
                    if action.entry in seen:
                        continue  # first action wins
                    seen.add(action.entry)
                    dense[base + action.entry] = (action.target << 3) | int(action.kind)
        self.lalr_dense = dense

    def dfa_next(self, state: int, unit: int) -> int:
        """Target DFA state for ``unit`` or ``-1``."""
        if unit < 256:
            return self.dfa_ascii[state * 256 + unit]
        for edge in self.grammar.dfa_states[state].edges:
            if edge.character_set.contains(unit):
                return edge.target_state
        return -1

    def lalr_cell(self, state: int, symbol: int) -> int:
        """Encoded action ``(target << 3) | ActionKind`` or ``0``."""
        if self.lalr_dense is not None:
            return self.lalr_dense[state * self.symbol_count + symbol]
        for action in self.grammar.lalr_states[state].actions:
            if action.entry == symbol:
                return (action.target << 3) | int(action.kind)
        return 0

