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

from gold_engine import (ConsoleTrace, Grammar, ParseResult, Parser, ParserOptions,  # noqa: E402
                         ParseStatus, Token)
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


if __name__ == "__main__":
    main()
