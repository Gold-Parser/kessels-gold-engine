"""Parser driver (``Parse`` of the C engine).

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
"""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

from .enums import ParseStatus, SymbolKind
from .flat_tables import FlatTables
from .grammar import Grammar
from .lexer import LexStatus, Lexer
from .lalr import LalrMachine, LalrResult
from .text import Utf16Text
from .token import Token
from .tokenizer import DfaTokenizer
from .trace import ParseTrace


@dataclass(frozen=True, slots=True)
class ParseResult:
    """``token`` is the root on accept, otherwise the offending token (may be None).

    ``lalr_state`` is only meaningful for ``SYNTAX_ERROR`` (else -1).
    ``lalr_stack`` (SYNTAX_ERROR only) is the LALR state stack, bottom to top, before the failing
    token caused any reduction; see :func:`gold_engine.diagnostics.exact_expected_symbols`.
    ``text`` keeps the input alive so zero-copy token views stay valid.

    Error recovery (``ParserOptions.sync_tokens``): ``errors`` lists every error found, in input order, each as a
    ``ParseResult`` of its own (status, token, lalr_stack, so :func:`gold_engine.diagnostics.format_error` works on it);
    ``status``/``token`` describe the first error.  ``tree`` is the parse tree when the input was parsed to the end
    (also after recovered errors; the tree lacks the skipped input), otherwise ``None``.  ``truncated`` is true when
    parsing stopped because ``max_errors`` was reached.  Without recovery ``errors`` is empty and ``tree`` is ``None``.
    """

    status: ParseStatus
    token: Token | None = None
    lalr_state: int = -1
    text: Utf16Text | None = None
    lalr_stack: tuple[int, ...] = ()
    errors: "tuple[ParseResult, ...]" = ()
    tree: Token | None = None
    truncated: bool = False

    @property
    def is_accepted(self) -> bool:
        return self.status is ParseStatus.ACCEPT


@dataclass(frozen=True, slots=True)
class ParserOptions:
    trim_reductions: bool = False
    trace: ParseTrace | None = None
    sync_tokens: tuple[str, ...] = ()
    """Names of terminals to resynchronize on after a syntax error (e.g. ``(";", "}")``); empty = stop at the first error."""
    max_errors: int = 100
    """With recovery: stop after this many errors."""


class Parser:
    """Reusable, stateless-between-calls parser for one grammar."""

    def __init__(self, grammar: Grammar, options: ParserOptions | None = None) -> None:
        self._grammar = grammar
        self._tables = FlatTables(grammar)
        self._options = options or ParserOptions()
        by_name = {s.name: i for i, s in enumerate(grammar.symbols) if s.kind is SymbolKind.TERMINAL}
        self._sync: frozenset[int] = frozenset()
        unknown = [name for name in self._options.sync_tokens if name not in by_name]
        if unknown:
            raise ValueError(f"unknown synchronizing token(s): {', '.join(unknown)}")
        self._sync = frozenset(by_name[name] for name in self._options.sync_tokens)

    def parse_string(self, source: str) -> ParseResult:
        return self.parse(Utf16Text.from_string(source))

    def parse_file(self, path: "str | Path") -> ParseResult:
        return self.parse(Utf16Text.from_file(path))

    def parse(self, text: Utf16Text) -> ParseResult:
        if len(text) == 0:
            return ParseResult(ParseStatus.ACCEPT, text=text)

        grammar, trace = self._grammar, self._options.trace
        symbols, sync = grammar.symbols, self._sync
        recover, max_errors = bool(sync), self._options.max_errors
        lexer = Lexer(self._tables, text, trace)
        machine = LalrMachine(self._tables, self._options.trim_reductions, trace)
        statuses = {LexStatus.LEXICAL_ERROR: ParseStatus.LEXICAL_ERROR, LexStatus.TOKEN_ERROR: ParseStatus.TOKEN_ERROR,
                    LexStatus.COMMENT_ERROR: ParseStatus.COMMENT_ERROR}
        errors: list[ParseResult] = []

        def finish(tree: Token | None, truncated: bool = False) -> ParseResult:
            first = errors[0]
            return ParseResult(first.status, first.token, first.lalr_state, text, first.lalr_stack,
                               tuple(errors), tree, truncated)

        def resync(symbol: int) -> bool:
            """Cut the stack at the deepest entry that accepts ``symbol``; false if no entry does."""
            height = machine.height
            while height >= 0 and not machine.accepts_at(height, symbol):
                height -= 1
            if height < 0:
                return False
            machine.truncate(height)
            return True

        skipping = False  # after a syntax error: dropping tokens until a synchronizing token
        token = None
        while True:
            if token is None:
                token = lexer.next()
                if lexer.status is not LexStatus.OK:
                    failure = ParseResult(statuses[lexer.status], token, text=text)
                    token = None
                    if not recover or lexer.status is LexStatus.TOKEN_ERROR:
                        if errors:
                            errors.append(failure)
                            return finish(None)
                        return failure
                    errors.append(failure)  # lexical and comment errors: report, drop the token, go on
                    if len(errors) >= max_errors:
                        return finish(None, True)
                    continue
            symbol, data = token.symbol, token.data
            at_end = symbols[symbol].kind is SymbolKind.EOF

            if skipping:
                # Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts.
                if (symbol not in sync and not at_end) or not resync(symbol):
                    if at_end:
                        return finish(None)
                    token = None
                    continue
                skipping = False

            if trace:
                value = token.data_text if data is not None else "(null)"
                trace.write(f"Token Read: Lalr={machine.state} "
                            f"Symbol={symbols[symbol].name}[{symbol}] Value='{value}'")

            outcome = machine.feed(token)
            if outcome is LalrResult.SYNTAX_ERROR:
                failure = ParseResult(ParseStatus.SYNTAX_ERROR, token, machine.state, text, machine.error_stack())
                if not recover:
                    return failure
                errors.append(failure)
                if len(errors) >= max_errors:
                    return finish(None, True)
                skipping = True  # the offending token is looked at again: it may be the synchronizing token
                continue
            token = None
            if outcome is LalrResult.ACCEPT:
                root = machine.top_token()
                if errors:
                    return finish(root)
                return ParseResult(ParseStatus.ACCEPT, root, text=text, tree=root if recover else None)
