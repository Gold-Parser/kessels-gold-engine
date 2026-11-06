"""Immutable grammar tables.

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
"""

from __future__ import annotations

from array import array
from bisect import bisect_left
from dataclasses import dataclass

from .enums import ActionKind, SymbolKind


class CharSet:
    """Sorted set of UTF-16 code units (replaces ``FindChar``)."""

    __slots__ = ("_units",)

    LINEAR_SEARCH_LIMIT = 11  # fewer entries than this: linear scan

    def __init__(self, units: array) -> None:
        self._units = units

    @classmethod
    def from_string(cls, characters: str) -> "CharSet":
        """Build a set from the UTF-16 code units of ``characters``."""
        raw = characters.encode("utf-16-le", "surrogatepass")
        units = array("H")
        units.frombytes(raw if _LITTLE else _swap(raw))
        return cls(array("H", sorted(set(units))))

    @classmethod
    def from_units(cls, units: "list[int] | tuple[int, ...]") -> "CharSet":
        return cls(array("H", sorted(set(units))))

    def __len__(self) -> int:
        return len(self._units)

    def contains(self, unit: int) -> bool:
        units = self._units
        if len(units) < self.LINEAR_SEARCH_LIMIT:
            return unit in units
        index = bisect_left(units, unit)
        return index < len(units) and units[index] == unit


def _swap(raw: bytes) -> bytes:
    swapped = bytearray(raw)
    swapped[0::2], swapped[1::2] = raw[1::2], raw[0::2]
    return bytes(swapped)


_LITTLE = array("H", [1]).tobytes() == b"\x01\x00"


@dataclass(frozen=True, slots=True)
class Symbol:
    kind: SymbolKind
    name: str


@dataclass(frozen=True, slots=True)
class DfaEdge:
    target_state: int
    character_set: CharSet


@dataclass(frozen=True, slots=True)
class DfaState:
    accept_symbol: int  # -1 when the state does not accept
    edges: tuple[DfaEdge, ...] = ()


@dataclass(frozen=True, slots=True)
class Rule:
    head: int
    symbols: tuple[int, ...]
    description: str


@dataclass(frozen=True, slots=True)
class LalrAction:
    entry: int
    kind: ActionKind
    target: int


@dataclass(frozen=True, slots=True)
class LalrState:
    actions: tuple[LalrAction, ...]


@dataclass(frozen=True, slots=True)
class Grammar:
    case_sensitive: bool
    initial_symbol: int
    initial_dfa_state: int
    initial_lalr_state: int
    symbols: tuple[Symbol, ...]
    rules: tuple[Rule, ...]
    dfa_states: tuple[DfaState, ...]
    lalr_states: tuple[LalrState, ...]
