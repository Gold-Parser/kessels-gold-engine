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
    """

    status: ParseStatus
    token: Token | None = None
    lalr_state: int = -1
    text: Utf16Text | None = None
    lalr_stack: tuple[int, ...] = ()

    @property
    def is_accepted(self) -> bool:
        return self.status is ParseStatus.ACCEPT


@dataclass(frozen=True, slots=True)
class ParserOptions:
    trim_reductions: bool = False
    trace: ParseTrace | None = None


class Parser:
    """Reusable, stateless-between-calls parser for one grammar."""

    def __init__(self, grammar: Grammar, options: ParserOptions | None = None) -> None:
        self._grammar = grammar
        self._tables = FlatTables(grammar)
        self._options = options or ParserOptions()

    def parse_string(self, source: str) -> ParseResult:
        return self.parse(Utf16Text.from_string(source))

    def parse_file(self, path: "str | Path") -> ParseResult:
        return self.parse(Utf16Text.from_file(path))

    def parse(self, text: Utf16Text) -> ParseResult:
        if len(text) == 0:
            return ParseResult(ParseStatus.ACCEPT, text=text)

        grammar, trace = self._grammar, self._options.trace
        symbols = grammar.symbols
        lexer = Lexer(self._tables, text, trace)
        machine = LalrMachine(self._tables, self._options.trim_reductions, trace)
        statuses = {LexStatus.LEXICAL_ERROR: ParseStatus.LEXICAL_ERROR, LexStatus.TOKEN_ERROR: ParseStatus.TOKEN_ERROR,
                    LexStatus.COMMENT_ERROR: ParseStatus.COMMENT_ERROR}

        while True:
            token = lexer.next()
            if lexer.status is not LexStatus.OK:
                return ParseResult(statuses[lexer.status], token, text=text)
            symbol, data = token.symbol, token.data

            if trace:
                value = token.data_text if data is not None else "(null)"
                trace.write(f"Token Read: Lalr={machine.state} "
                            f"Symbol={symbols[symbol].name}[{symbol}] Value='{value}'")

            outcome = machine.feed(token)
            if outcome is LalrResult.SYNTAX_ERROR:
                return ParseResult(ParseStatus.SYNTAX_ERROR, token, machine.state, text, machine.error_stack())
            if outcome is LalrResult.ACCEPT:
                return ParseResult(ParseStatus.ACCEPT, machine.top_token(), text=text)
