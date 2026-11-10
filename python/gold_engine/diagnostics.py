"""Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).

Added on top of the Kessels engine port; the layout is identical in every language port.
"""

from __future__ import annotations

import struct

from .enums import ActionKind, ParseStatus, SymbolKind
from .grammar import Grammar
from .lalr import LalrMachine
from .parser import ParseResult
from .text import Utf16Text

_CR, _LF, _TAB = 0x0D, 0x0A, 0x09
_MAX_FOUND_UNITS = 40
_MAX_LISTED = 6


def expected_symbols(grammar: Grammar, lalr_state: int) -> list[int]:
    """Terminals the LALR state accepts, ascending by index with EOF last."""
    if not 0 <= lalr_state < len(grammar.lalr_states):
        return []
    found: set[int] = set()
    for action in grammar.lalr_states[lalr_state].actions:
        if action.kind is ActionKind.GOTO:
            continue
        if grammar.symbols[action.entry].kind in (SymbolKind.TERMINAL, SymbolKind.EOF):
            found.add(action.entry)
    ordered = sorted(s for s in found if grammar.symbols[s].kind is SymbolKind.TERMINAL)
    ordered += sorted(s for s in found if grammar.symbols[s].kind is SymbolKind.EOF)
    return ordered


def exact_expected_symbols(grammar: Grammar, lalr_stack: "tuple[int, ...] | list[int]") -> list[int]:
    """Terminals that really are acceptable next, ascending by index with EOF last.

    Each terminal is dry-run on a copy of the state stack as it was before the failing token
    triggered its reductions, so LALR lookahead merging cannot add or hide entries."""
    if not lalr_stack or not all(0 <= s < len(grammar.lalr_states) for s in lalr_stack):
        return []
    terminals = [i for i, sym in enumerate(grammar.symbols) if sym.kind is SymbolKind.TERMINAL]
    terminals += [i for i, sym in enumerate(grammar.symbols) if sym.kind is SymbolKind.EOF]
    return [s for s in terminals if LalrMachine.accepts(grammar, lalr_stack, s)]


def format_error(grammar: Grammar, result: ParseResult, text: Utf16Text, source_name: str = "<input>") -> str | None:
    """Multi-line message for a failed parse, ``None`` when the parse was accepted."""
    status, token = result.status, result.token
    if status is ParseStatus.ACCEPT:
        return None
    if status is ParseStatus.MEMORY_ERROR:
        return "error: out of memory"
    data = token.data if token is not None else None
    shown = _quote(data) if data is not None else None
    if status is ParseStatus.SYNTAX_ERROR:
        found = shown if shown is not None else "end of input"
        expected = (exact_expected_symbols(grammar, result.lalr_stack) if result.lalr_stack
                    else expected_symbols(grammar, result.lalr_state))
        names = [_name(grammar, s) for s in expected]
        if names:
            message = f"expected {_list(names)}, found {found}"
        else:
            message = f"unexpected {found}"
        if len(names) == 1:
            label = f"expected {names[0]} here"
        else:
            label = "unexpected token" if shown is not None else "unexpected end of input"
    elif status is ParseStatus.LEXICAL_ERROR:
        message, label = f"unexpected character {shown or 'end of input'}", "not recognised"
    elif status is ParseStatus.TOKEN_ERROR:
        message, label = f"invalid token {shown or 'end of input'}", "invalid token"
    else:  # COMMENT_ERROR
        message, label = "unterminated comment", "comment starts here"
    if token is None:
        return f"error: {message}"
    length = len(data) if data is not None else 0
    return "\n".join([f"error: {message}"] + _snippet(text, token.line, token.column, length, label, source_name))


def format_errors(grammar: Grammar, result: ParseResult, text: Utf16Text, source_name: str = "<input>") -> str | None:
    """All errors of a parse with error recovery (``ParserOptions.sync_tokens``): one :func:`format_error` block per
    error, separated by blank lines, then ``N error(s) found`` (plus a note when ``max_errors`` stopped the parse).
    Without recovered errors this is :func:`format_error` of the result, so it is safe to call on any result."""
    if not result.errors:
        return format_error(grammar, result, text, source_name)
    blocks = [format_error(grammar, error, text, source_name) for error in result.errors]
    count = len(blocks)
    summary = f"{count} error{'s' if count != 1 else ''} found"
    if result.truncated:
        summary += f" (stopped after {count}: too many errors)"
    return "\n\n".join(blocks) + "\n\n" + summary


def _name(grammar: Grammar, symbol: int) -> str:
    entry = grammar.symbols[symbol]
    return "end of input" if entry.kind is SymbolKind.EOF else f"`{entry.name}`"


def _list(names: list[str]) -> str:
    if len(names) == 1:
        return names[0]
    if len(names) <= _MAX_LISTED:
        return ", ".join(names[:-1]) + " or " + names[-1]
    return "one of " + ", ".join(names[:_MAX_LISTED]) + f" or {len(names) - _MAX_LISTED} more"


def _quote(data: memoryview) -> str:
    out = []
    for unit in list(data)[:_MAX_FOUND_UNITS]:
        out.append(chr(unit) if 32 <= unit <= 126 else f"[{unit:04X}]")
    return "`" + "".join(out) + ("..." if len(data) > _MAX_FOUND_UNITS else "") + "`"


def _line_bounds(units: memoryview, line: int) -> tuple[int, int]:
    """[start, end) of 1-based ``line``; the end excludes the line break."""
    length, start, current = len(units), 0, 1
    index = 0
    while current < line and index < length:
        unit = units[index]
        if unit == _LF or (unit == _CR and index + 1 < length and units[index + 1] != _LF):
            current += 1
            start = index + 1
        index += 1
    end = start
    while end < length and units[end] != _LF and units[end] != _CR:
        end += 1
    return start, end


def _width(units: memoryview, index: int, start: int) -> int:
    unit = units[index]
    if unit == _TAB:
        return 4
    if 0xDC00 <= unit <= 0xDFFF and index > start and 0xD800 <= units[index - 1] <= 0xDBFF:
        return 0
    return 1


def _display(units: memoryview, start: int, end: int) -> str:
    shown: list[int] = []
    for unit in units[start:end]:
        if unit == _TAB:
            shown.extend([0x20] * 4)
        else:
            shown.append(0x3F if unit < 32 or unit == 127 else unit)
    return struct.pack(f"<{len(shown)}H", *shown).decode("utf-16-le", "replace")


def _snippet(text: Utf16Text, line: int, column: int, length: int, label: str, source_name: str) -> list[str]:
    units = text.units
    start, end = _line_bounds(units, line)
    first = start + column - 1
    first = max(start, min(first, end))
    last = max(first, min(first + length, end))
    offset = sum(_width(units, i, start) for i in range(start, first))
    span = max(1, sum(_width(units, i, start) for i in range(first, last)))
    gutter = len(str(line))
    pad = " " * gutter

    def numbered(number: int, row: str) -> str:
        return f"{str(number).rjust(gutter)} |" + (f" {row}" if row else "")

    lines = [f"{pad}--> {source_name}:{line}:{column}", f"{pad} |"]
    if line > 1:
        previous = _line_bounds(units, line - 1)
        lines.append(numbered(line - 1, _display(units, *previous)))
    lines.append(numbered(line, _display(units, start, end)))
    lines.append(f"{pad} | {' ' * offset}{'^' * span} {label}")
    return lines
