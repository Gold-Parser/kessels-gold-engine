"""Lexer-only and chunked access to the tokenizer (comments and white space handled).

Added on top of the Kessels engine port; the layout is identical in every language port.
The parser itself reads its tokens through this class, so both always agree.
"""

from __future__ import annotations

from enum import Enum
from typing import Iterator

from .enums import SymbolKind
from .flat_tables import FlatTables
from .grammar import Grammar
from .text import Utf16Text
from .token import Token
from .tokenizer import NEED_MORE_SYMBOL, DfaTokenizer
from .trace import ParseTrace

_EMPTY = Utf16Text.from_string("")


class LexStatus(Enum):
    """Outcome of the last :meth:`Lexer.next` call."""

    OK = "ok"  # a terminal, or the EOF token once the input is complete
    NEED_MORE = "need more"  # chunked input: call feed() or finish(), then next() again
    LEXICAL_ERROR = "lexical error"  # the token is the unrecognised character
    TOKEN_ERROR = "token error"  # the tables produced a non-terminal (corrupt grammar)
    COMMENT_ERROR = "comment error"  # end of input inside /* ... */; the token is the innermost "/*"


class Lexer:
    """Yields the significant terminals of an input: no tree, no LALR machine.

    White space and comments (nested block comments and line comments) are skipped exactly like
    the parser does.  Tokens are zero-copy views of the text.  After EOF the EOF token is returned
    again on every call.  A lexical error does not stop the lexer; it continues behind the character.
    """

    __slots__ = ("_tables", "_symbols", "_trace", "_tokenizer", "_streaming", "_comments", "_skipping_line",
                 "status", "error_token")

    def __init__(self, tables: "FlatTables | Grammar", text: Utf16Text, trace: ParseTrace | None = None) -> None:
        if not isinstance(tables, FlatTables):
            tables = FlatTables(tables)
        self._tables = tables
        self._symbols = tables.grammar.symbols
        self._trace = trace
        self._tokenizer = DfaTokenizer(tables, text)
        self._streaming = False
        self._comments: list[Token] = []
        self._skipping_line = False
        self.status = LexStatus.OK
        self.error_token: Token | None = None

    @classmethod
    def streaming(cls, tables: "FlatTables | Grammar", trace: ParseTrace | None = None) -> "Lexer":
        """A lexer that receives its input in pieces: :meth:`feed` chunks, then :meth:`finish`.

        A token is only returned when it is certain that more input cannot change it, so the token
        stream (symbols, text, line, column, offsets) is identical for every way of cutting the input.
        Tokens are views into the current buffer and stay valid until the next :meth:`feed`."""
        lexer = cls(tables, _EMPTY, trace)
        lexer._streaming = True
        lexer._tokenizer = DfaTokenizer(lexer._tables, _EMPTY, final=False)
        return lexer

    def feed(self, chunk: "str | Utf16Text") -> None:
        """Append input (streaming lexers only). Chunks may split tokens, surrogate pairs and CR LF."""
        if not self._streaming:
            raise ValueError("feed() needs a lexer created with Lexer.streaming()")
        old = self._tokenizer
        if old.final:
            raise ValueError("feed() after finish()")
        if isinstance(chunk, str):
            chunk = Utf16Text.from_string(chunk)
        raw = old.remaining.tobytes() + chunk.units.tobytes()
        self._tokenizer = DfaTokenizer(self._tables, Utf16Text(memoryview(raw).cast("H")), line=old.line,
                                       column=old.column, offset=old.offset, final=False)

    def finish(self) -> None:
        """Declare the input complete (streaming lexers only)."""
        if self._streaming:
            self._tokenizer.final = True

    @property
    def line(self) -> int:
        return self._tokenizer.line

    @property
    def column(self) -> int:
        return self._tokenizer.column

    @property
    def offset(self) -> int:
        return self._tokenizer.offset

    def next(self) -> Token | None:
        """The next significant token, or ``None`` when the status is ``NEED_MORE``.

        Check :attr:`status`: ``OK`` for a terminal or EOF, otherwise the token (kept in
        :attr:`error_token` as well) describes the error."""
        tokenizer, symbols, trace = self._tokenizer, self._symbols, self._trace
        while True:
            if self._skipping_line:
                if not tokenizer.skip_line_comment():
                    self.status = LexStatus.NEED_MORE
                    return None
                self._skipping_line = False
            line, column, offset = tokenizer.line, tokenizer.column, tokenizer.offset
            symbol, data = tokenizer.next_token()
            if symbol == NEED_MORE_SYMBOL:
                self.status = LexStatus.NEED_MORE
                return None
            token = Token(-1, symbol, data, line, column, [], offset, tokenizer.line, tokenizer.column,
                          tokenizer.offset)
            kind = symbols[symbol].kind

            if self._comments:
                if kind is SymbolKind.COMMENT_START:
                    self._comments.append(token)
                elif kind is SymbolKind.COMMENT_END:
                    self._comments.pop()
                elif kind is SymbolKind.EOF:
                    token = self._comments[-1]
                    self._comments.clear()
                    return self._fail(LexStatus.COMMENT_ERROR, token)
                continue
            if kind is SymbolKind.COMMENT_START:
                if trace:
                    trace.write("Parse: skipping comment.")
                self._comments.append(token)
                continue
            if kind is SymbolKind.COMMENT_LINE:
                self._skipping_line = True
                continue
            if kind is SymbolKind.ERROR:
                return self._fail(LexStatus.LEXICAL_ERROR, token)
            if kind is SymbolKind.WHITE_SPACE:
                continue
            if kind is SymbolKind.NON_TERMINAL:
                if trace:
                    trace.write(f"Error: tokenizer returned SYMBOLNONTERMINAL '{token.data_text}'.")
                return self._fail(LexStatus.TOKEN_ERROR, token)
            self.status = LexStatus.OK
            return token

    def _fail(self, status: LexStatus, token: Token) -> Token:
        self.status = status
        self.error_token = token
        return token

    def __iter__(self) -> Iterator[Token]:
        """Terminals until EOF (not yielded), an error or, when streaming, the end of the fed input.

        Afterwards ``status`` tells which of those happened; iterating again continues."""
        while True:
            token = self.next()
            if token is None or self.status is not LexStatus.OK:
                return
            if self._symbols[token.symbol].kind is SymbolKind.EOF:
                return
            yield token
