"""Sample: parse strings and a file with the "Sum" grammar.

Run from the python/ folder:  python3 -B sample/run_sample.py

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
"""

from __future__ import annotations

import os
import sys
import tempfile

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(_HERE), _HERE]  # works with `python3 -I` too

from gold_engine import (ConsoleTrace, Grammar, Lexer, LexStatus, ParseResult, Parser, ParserOptions,  # noqa: E402
                         ParseStatus, SymbolKind, Token, Utf16Text)
from gold_engine import tree  # noqa: E402
from sum_grammar import build_sum_grammar  # noqa: E402


def dump(grammar: Grammar, token: Token, depth: int = 0) -> list[str]:
    """Render the parse tree, two spaces per level."""
    name = grammar.symbols[token.symbol].name
    pad = "  " * depth
    place = f"@{token.line}:{token.column}"
    if token.is_reduction:
        rule = grammar.rules[token.reduction_rule]
        lines = [f"{pad}{name} [rule {token.reduction_rule}: {rule.description}] {place}"]
        for child in token.children:
            lines += dump(grammar, child, depth + 1)
        return lines
    return [f"{pad}{name} '{token.data_text}' {place}"]


def report(grammar: Grammar, result: ParseResult) -> None:
    print(f"status: {result.status.display_name}")
    if result.status is ParseStatus.SYNTAX_ERROR:
        print(f"lalr state: {result.lalr_state}")
    if result.is_accepted:
        if result.token is None:
            print("(no tokens)")
        else:
            print("\n".join(dump(grammar, result.token)))
    elif result.token is not None:
        print(f"token: '{result.token.data_text}' @{result.token.line}:{result.token.column}")
    print()


def span(token: Token) -> str:
    return f"{token.line}:{token.column}-{token.end_line}:{token.end_column} @{token.offset}..{token.end_offset}"


def lex_line(grammar: Grammar, status: LexStatus, token: Token) -> str:
    text = "" if token.data is None else f" '{token.data_text}'"
    return f"{status.name.title().replace('_', '')} {grammar.symbols[token.symbol].name}{text} {span(token)}"


def lex_whole(grammar: Grammar, source: str) -> list[str]:
    lexer = Lexer(grammar, Utf16Text.from_string(source))
    lines: list[str] = []
    while True:
        token = lexer.next()
        lines.append(lex_line(grammar, lexer.status, token))
        if lexer.status is LexStatus.OK and grammar.symbols[token.symbol].kind is SymbolKind.EOF:
            return lines


def lex_chunked(grammar: Grammar, source: str, size: int) -> list[str]:
    lexer = Lexer.streaming(grammar)
    lines: list[str] = []

    def drain() -> None:
        while True:
            token = lexer.next()
            if lexer.status is LexStatus.NEED_MORE:
                return
            lines.append(lex_line(grammar, lexer.status, token))
            if lexer.status is LexStatus.OK and grammar.symbols[token.symbol].kind is SymbolKind.EOF:
                return

    for start in range(0, len(source), size):
        lexer.feed(source[start:start + size])
        drain()
    lexer.finish()
    drain()
    return lines


def dump_spans(grammar: Grammar, token: Token, depth: int = 0) -> list[str]:
    text = "" if token.is_reduction else f" '{token.data_text}'"
    lines = [f"{'  ' * depth}{grammar.symbols[token.symbol].name}{text} {span(token)}"]
    for child in token.children:
        lines += dump_spans(grammar, child, depth + 1)
    return lines


def main() -> None:
    sys.stdout.reconfigure(newline="\n")  # type: ignore[attr-defined]
    grammar = build_sum_grammar()
    plain = Parser(grammar)
    trimmed = Parser(grammar, ParserOptions(trim_reductions=True))
    traced = Parser(grammar, ParserOptions(trim_reductions=True, trace=ConsoleTrace()))

    def case(title: str, parser: Parser, source: str) -> None:
        print(f"== {title} ==")
        report(grammar, parser.parse_string(source))

    block = "1 + 2 /* block */ + 3 // trailing\n"
    case("A: string, trim=off", plain, block)
    case("B: string, trim=on", trimmed, block)

    print("== C: file with CRLF, trim=on ==")
    handle, path = tempfile.mkstemp(suffix=".txt")
    try:
        with os.fdopen(handle, "wb") as out:
            out.write("40 +\r\n  2\r\n".encode("utf-8"))
        report(grammar, trimmed.parse_file(path))
    finally:
        os.remove(path)

    case("D: syntax error", plain, "1 + + 2")
    case("E: lexical error", plain, "1 $ 2")
    case("F: unterminated comment", plain, "1 + /* never closed")
    case("G: empty input", plain, "")
    case("H: unicode whitespace", plain, "1 +　2")
    case("I: trace, trim=on", traced, "1 + 2")
    case("J: syntax error at first token", plain, "+ 1")
    case("K: nested comments", trimmed, "1 /* a /* b */ c */ + 2")
    case("L: line comment at EOF", trimmed, "1 + 2 // no newline")
    case("M: lone CR and CRLF line breaks", trimmed, "1\r+\r\n2")

    mixed = "40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4"
    print("== N: lexer-only token list with positions ==")
    print("\n".join(lex_whole(grammar, mixed)))
    print()

    print("== O: chunked lexing equals whole-text lexing ==")
    for number, source in enumerate([mixed, "1 $ 2", "1 + /* never closed", "7 // tail\r\n+ 8"], 1):
        whole = lex_whole(grammar, source)
        same = all(lex_chunked(grammar, source, size) == whole for size in range(1, len(source) + 1))
        print(f"input {number}: {len(whole)} tokens, chunk sizes 1..{len(source)} {'identical' if same else 'DIFFER'}")
        for line in whole:
            if not line.startswith("Ok "):
                print(f"  problem: {line}")
    print()

    print("== P: parse tree spans ==")
    result = trimmed.parse_string("1 +\n 22 + 3")
    print("\n".join(dump_spans(grammar, result.token)))
    print()

    tree_cases(grammar, trimmed)


def tree_cases(grammar: Grammar, parser: Parser) -> None:
    root = parser.parse_string("1 +\n 22 + 3").token
    name = lambda t: tree.symbol_name(grammar, t)  # noqa: E731
    print("== Q: tree utilities ==")
    print("sexp:", tree.to_sexp(grammar, root))
    print("pretty:")
    print(tree.to_sexp(grammar, root, pretty=True))
    print("text:", tree.text(root))
    print("terminals:", " | ".join(t.data_text for t in tree.terminals(root)))
    print("walk:", " ".join(name(t) for t in tree.walk(root)))
    print("find_all Number:", " ".join(t.data_text for t in tree.find_all(root, lambda t: name(t) == "Number")))
    plus = tree.find_first(root, lambda t: name(t) == "+")
    print("find_first +:", span(plus))
    print("find_first Nope:", "(none)" if tree.find_first(root, lambda t: name(t) == "Nope") is None else "found")
    first = tree.child_named(grammar, root, "Expr")
    print("child_named Expr:", tree.to_sexp(grammar, first))
    print("children_named +:", len(tree.children_named(grammar, root, "+")))
    print("child_named Nope:", "(none)" if tree.child_named(grammar, root, "Nope") is None else "found")
    events: list[str] = []
    tree.visit(root, lambda t: events.append(">" + name(t)) or name(t) != "Expr", lambda t: events.append("<" + name(t)))
    print("visit (skip Expr children):", " ".join(events))
    print("quoting:", tree.atom('a "b"\\'), tree.atom(""), tree.atom("x;y"), tree.atom("tab\there"))
    deep = parser.parse_string("1" + " + 1" * 20000).token
    print(f"deep: {sum(1 for _ in tree.walk(deep))} tokens, {sum(1 for _ in tree.terminals(deep))} terminals, "
          f"sexp {len(tree.to_sexp(grammar, deep))} chars, text {len(tree.text(deep))} chars")
    print()


if __name__ == "__main__":
    main()
