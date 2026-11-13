"""Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).

Added on top of the Kessels engine port; the layout is identical in every language port.
"""

from __future__ import annotations

import struct
from dataclasses import dataclass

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


@dataclass(frozen=True)
class Position:
    """A place in the input: UTF-16 code-unit ``offset`` from the start, 1-based ``line`` and ``column``."""
    offset: int
    line: int
    column: int


@dataclass(frozen=True)
class Range:
    """``start`` is the first unit of the offending token, ``end`` the position just after it (equal for the end of
    input)."""
    start: Position
    end: Position


@dataclass(frozen=True)
class Found:
    """The token the parser stopped at: the grammar's name for its symbol (``EOF`` at the end of the input) and its
    text (``None`` at the end of the input; lone surrogates are replaced by U+FFFD)."""
    symbol: str
    text: str | None


@dataclass(frozen=True)
class Hint:
    """A suggestion attached to a diagnostic. ``kind`` is ``did-you-mean``; ``message`` is the sentence shown to a
    person (``did you mean `then`?``); ``replacement`` is the text that would replace the diagnostic's ``range``."""
    kind: str
    message: str
    replacement: str


@dataclass(frozen=True)
class Diagnostic:
    """A failed parse as data (see docs/DIAGNOSTICS.md); the renderers turn it into text, JSON or LSP.

    ``code`` is one of ``syntax-error``, ``lexical-error``, ``tokenizer-error``, ``comment-error``, ``memory-error``.
    ``message`` is the first line of the text form without ``error: ``, ``label`` the text under the underline.
    ``expected`` are the grammar's names of the terminals that could follow, in index order with ``EOF`` last
    (empty unless this is a syntax error). ``hints`` are suggestions such as "did you mean" (see :func:`did_you_mean`).
    ``range``, ``found`` and ``label`` are ``None`` for a memory error."""
    severity: str
    code: str
    message: str
    label: str | None
    source: str
    range: Range | None
    found: Found | None
    expected: tuple[str, ...]
    hints: tuple[Hint, ...] = ()


MAX_SUGGEST_UNITS = 64  # longer found tokens are not matched


def _fold(unit: int) -> int:
    """ASCII lower case, so that every language port compares the same way."""
    return unit + 32 if 65 <= unit <= 90 else unit


def _word_like(units: "list[int] | tuple[int, ...]") -> bool:
    """ASCII letters, digits and ``_``, not starting with a digit."""
    return bool(units) and not 48 <= units[0] <= 57 and all(
        65 <= u <= 90 or 97 <= u <= 122 or 48 <= u <= 57 or u == 95 for u in units)


def edit_distance(a: "list[int] | tuple[int, ...]", b: "list[int] | tuple[int, ...]") -> int:
    """Optimal-string-alignment (Damerau-Levenshtein) distance between two unit sequences, ASCII case-insensitive:
    insertions, deletions, substitutions and swaps of two neighbouring units each cost 1."""
    a = [_fold(u) for u in a]
    b = [_fold(u) for u in b]
    previous2: list[int] = []
    previous = list(range(len(b) + 1))
    for i in range(1, len(a) + 1):
        row = [i] + [0] * len(b)
        for j in range(1, len(b) + 1):
            cost = 0 if a[i - 1] == b[j - 1] else 1
            row[j] = min(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + cost)
            if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
                row[j] = min(row[j], previous2[j - 2] + 1)
        previous2, previous = previous, row
    return previous[len(b)]


def lexes_as(grammar: Grammar, symbol: int, units: "list[int] | tuple[int, ...]") -> bool:
    """Does the grammar's DFA read exactly ``units`` as one token of ``symbol``? True for a keyword spelled as its
    terminal's name, false for a class such as ``Number`` whose name is not text it matches."""
    state = grammar.initial_dfa_state
    for unit in units:
        for edge in grammar.dfa_states[state].edges:
            if edge.character_set.contains(unit):
                state = edge.target_state
                break
        else:
            return False
    return grammar.dfa_states[state].accept_symbol == symbol


def did_you_mean(grammar: Grammar, found_symbol: int, found: "list[int] | tuple[int, ...]",
                 expected: "list[int]") -> "Hint | None":
    """The expected keyword closest to a misspelled word, or ``None``. Candidates are the expected terminals whose
    name is a word that the grammar's own DFA reads back as that terminal (so ``then``, not ``Number``); the found
    text must be a word of 2 to 64 units that is not itself a keyword spelled correctly. Distance is :func:`edit_distance`; it must not exceed
    ``max(1, max(len(found), len(candidate)) // 3)``; the nearest wins, the first in index order on a tie."""
    if not 2 <= len(found) <= MAX_SUGGEST_UNITS or not _word_like(found):
        return None
    if [ord(c) for c in grammar.symbols[found_symbol].name] == list(found):
        return None  # a keyword spelled correctly, just in the wrong place
    best: tuple[int, str] | None = None
    for symbol in expected:
        entry = grammar.symbols[symbol]
        if entry.kind is not SymbolKind.TERMINAL or symbol == found_symbol:
            continue
        units = [ord(c) for c in entry.name] if entry.name.isascii() else []
        if len(units) < 2 or not _word_like(units) or not lexes_as(grammar, symbol, units):
            continue
        distance = edit_distance(found, units)
        if (distance == 0 and units == list(found)) or distance > max(1, max(len(found), len(units)) // 3):
            continue
        if best is None or distance < best[0]:
            best = (distance, entry.name)
    if best is None:
        return None
    return Hint("did-you-mean", f"did you mean `{best[1]}`?", best[1])


def diagnose(grammar: Grammar, result: ParseResult, source_name: str = "<input>") -> Diagnostic | None:
    """The data step of :func:`format_error`: a :class:`Diagnostic` for a failed parse, ``None`` when it was accepted.
    It needs no source text; :func:`render_text` does."""
    status, token = result.status, result.token
    if status is ParseStatus.ACCEPT:
        return None
    if status is ParseStatus.MEMORY_ERROR:
        return Diagnostic("error", "memory-error", "out of memory", None, source_name, None, None, ())
    data = token.data if token is not None else None
    shown = _quote(data) if data is not None else None
    expected_names: list[str] = []
    hints: tuple[Hint, ...] = ()
    if status is ParseStatus.SYNTAX_ERROR:
        found_text = shown if shown is not None else "end of input"
        expected = (exact_expected_symbols(grammar, result.lalr_stack) if result.lalr_stack
                    else expected_symbols(grammar, result.lalr_state))
        names = [_name(grammar, s) for s in expected]
        expected_names = [grammar.symbols[s].name for s in expected]
        if token is not None and data is not None:
            hint = did_you_mean(grammar, token.symbol, list(data), expected)
            hints = (hint,) if hint is not None else ()
        if names:
            message = f"expected {_list(names)}, found {found_text}"
        else:
            message = f"unexpected {found_text}"
        if len(names) == 1:
            label = f"expected {names[0]} here"
        else:
            label = "unexpected token" if shown is not None else "unexpected end of input"
        code = "syntax-error"
    elif status is ParseStatus.LEXICAL_ERROR:
        message, label, code = f"unexpected character {shown or 'end of input'}", "not recognised", "lexical-error"
    elif status is ParseStatus.TOKEN_ERROR:
        message, label, code = f"invalid token {shown or 'end of input'}", "invalid token", "tokenizer-error"
    else:  # COMMENT_ERROR
        message, label, code = "unterminated comment", "comment starts here", "comment-error"
    if token is None:
        return Diagnostic("error", code, message, None, source_name, None, None, tuple(expected_names))
    where = Range(Position(token.offset, token.line, token.column),
                  Position(token.end_offset, token.end_line, token.end_column))
    text = None if data is None else data.tobytes().decode("utf-16-le", "replace")
    return Diagnostic("error", code, message, label, source_name, where,
                      Found(grammar.symbols[token.symbol].name, text), tuple(expected_names), hints)


def diagnose_all(grammar: Grammar, result: ParseResult, source_name: str = "<input>") -> list[Diagnostic]:
    """Every error of a parse: the recovered errors (``ParserOptions.sync_tokens``) in input order, or the single
    error, or ``[]`` for an accepted parse."""
    results = result.errors or [result]
    return [d for d in (diagnose(grammar, r, source_name) for r in results) if d is not None]


def render_text(diagnostic: Diagnostic, text: Utf16Text) -> str:
    """The compiler-style message (see docs/DIAGNOSTICS.md) of a diagnostic; ``text`` is the parsed input."""
    head = f"{diagnostic.severity}: {diagnostic.message}"
    where = diagnostic.range
    if where is None:
        return head
    length = where.end.offset - where.start.offset
    lines = [head] + _snippet(text, where.start.line, where.start.column, length, diagnostic.label or "",
                              diagnostic.source)
    pad = " " * len(str(where.start.line))
    lines += [f"{pad} = help: {hint.message}" for hint in diagnostic.hints]
    return "\n".join(lines)


def format_error(grammar: Grammar, result: ParseResult, text: Utf16Text, source_name: str = "<input>") -> str | None:
    """Multi-line message for a failed parse, ``None`` when the parse was accepted.
    ``render_text(diagnose(...), text)``: the data step and the render step in one call."""
    diagnostic = diagnose(grammar, result, source_name)
    return None if diagnostic is None else render_text(diagnostic, text)


# ---- JSON and LSP -------------------------------------------------------------------------------------------------
# One writer, so the output is byte-identical in every language: keys in a fixed order, no spaces when compact,
# JSON.stringify(value, null, 2) layout when pretty; only ", \, and control characters are escaped.


def _escape(text: str) -> str:
    out = ['"']
    for ch in text:
        code = ord(ch)
        if ch == '"':
            out.append('\\"')
        elif ch == "\\":
            out.append("\\\\")
        elif code < 0x20:
            out.append({8: "\\b", 9: "\\t", 10: "\\n", 12: "\\f", 13: "\\r"}.get(code, f"\\u{code:04x}"))
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def _dump(value: object, pretty: bool, level: int = 0) -> str:
    if value is None:
        return "null"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, str):
        return _escape(value)
    if isinstance(value, dict):
        if not value:
            return "{}"
        items = [f"{_escape(k)}:{' ' if pretty else ''}{_dump(v, pretty, level + 1)}" for k, v in value.items()]
    else:
        if not value:
            return "[]"
        items = [_dump(v, pretty, level + 1) for v in value]
    opening, closing = ("{", "}") if isinstance(value, dict) else ("[", "]")
    if not pretty:
        return opening + ",".join(items) + closing
    inner, outer = "  " * (level + 1), "  " * level
    return opening + "\n" + ",\n".join(inner + i for i in items) + "\n" + outer + closing


def _position(position: Position) -> dict:
    return {"offset": position.offset, "line": position.line, "column": position.column}


def _found(found: Found | None) -> dict | None:
    return None if found is None else {"symbol": found.symbol, "text": found.text}


def _hints(d: Diagnostic) -> list:
    return [{"kind": h.kind, "message": h.message, "replacement": h.replacement} for h in d.hints]


def _json_object(d: Diagnostic) -> dict:
    where = None if d.range is None else {"start": _position(d.range.start), "end": _position(d.range.end)}
    return {"severity": d.severity, "code": d.code, "message": d.message, "label": d.label, "source": d.source,
            "range": where, "found": _found(d.found), "expected": list(d.expected), "hints": _hints(d)}


def _lsp_object(d: Diagnostic, tool: str) -> dict:
    # LSP positions are 0-based; "character" counts UTF-16 code units, which is what columns are here.
    if d.range is None:
        start = end = {"line": 0, "character": 0}
    else:
        start = {"line": d.range.start.line - 1, "character": d.range.start.column - 1}
        end = {"line": d.range.end.line - 1, "character": d.range.end.column - 1}
    return {"range": {"start": start, "end": end}, "severity": 1, "code": d.code, "source": tool, "message": d.message,
            "data": {"file": d.source, "label": d.label, "found": _found(d.found), "expected": list(d.expected),
                     "hints": _hints(d)}}


def render_json(diagnostic: Diagnostic, pretty: bool = False) -> str:
    """One diagnostic as a JSON object: ``severity code message label source range found expected``."""
    return _dump(_json_object(diagnostic), pretty)


def render_json_list(diagnostics: "list[Diagnostic]", pretty: bool = False) -> str:
    """A JSON array of :func:`render_json` objects (``[]`` for none)."""
    return _dump([_json_object(d) for d in diagnostics], pretty)


def render_lsp(diagnostic: Diagnostic, pretty: bool = False, tool: str = "kessels-gold") -> str:
    """One diagnostic as a Language Server Protocol ``Diagnostic`` object (0-based ``range``, ``severity`` 1 =
    Error, ``code``, ``source`` = ``tool``, ``message``); the rest (file, label, found, expected) is in ``data``."""
    return _dump(_lsp_object(diagnostic, tool), pretty)


def render_lsp_list(diagnostics: "list[Diagnostic]", pretty: bool = False, tool: str = "kessels-gold") -> str:
    """A JSON array of LSP diagnostics: the ``diagnostics`` member of ``textDocument/publishDiagnostics``."""
    return _dump([_lsp_object(d, tool) for d in diagnostics], pretty)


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
