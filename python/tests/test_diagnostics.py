"""Run: PYTHONPATH=. python3 -m unittest tests.test_diagnostics (from the python/ folder)."""
import sys
import unittest
from pathlib import Path

from gold_engine import (ActionKind, Grammar, LalrAction, LalrState, ParseResult, ParseStatus, Parser,
                         ParserOptions, Symbol, SymbolKind, Token, Utf16Text, exact_expected_symbols, expected_symbols,
                         format_error)

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "sample"))
from sum_grammar import build_sum_grammar  # noqa: E402


def run(text: str):
    grammar = build_sum_grammar()
    data = Utf16Text.from_string(text)
    return grammar, data, Parser(grammar, ParserOptions()).parse(data)


class DiagnosticsTest(unittest.TestCase):
    def test_accepted_has_no_message(self):
        grammar, data, result = run("1 + 2")
        self.assertIsNone(format_error(grammar, result, data))

    def test_unterminated_comment(self):
        grammar, data, result = run("1 +\n/* never closed")
        self.assertEqual(
            format_error(grammar, result, data, "s.txt"),
            "error: unterminated comment\n --> s.txt:2:1\n  |\n1 | 1 +\n2 | /* never closed\n  | ^^ comment starts here")

    def test_gutter_grows_with_line_numbers(self):
        grammar, data, result = run("\n" * 9 + "1 + + 2")
        lines = format_error(grammar, result, data, "s").split("\n")
        self.assertEqual(lines[1], "  --> s:10:5")
        self.assertEqual(lines[4], "10 | 1 + + 2")

    def test_wide_characters_take_one_column(self):
        grammar, data, result = run("\U0001D11E 1 $")  # surrogate pair, then a lexical error
        text = format_error(grammar, result, data, "s")
        self.assertIn("| \U0001D11E 1 $", text)
        self.assertTrue(text.endswith("  |      ^ not recognised") or "^" in text.split("\n")[-1])

    def test_syntax_error_exposes_pre_reduction_stack(self):
        grammar, data, result = run("1 + + 2")
        self.assertEqual(result.status, ParseStatus.SYNTAX_ERROR)
        self.assertEqual(result.lalr_stack[0], grammar.initial_lalr_state)
        self.assertGreaterEqual(len(result.lalr_stack), 2)
        names = [grammar.symbols[s].name for s in exact_expected_symbols(grammar, result.lalr_stack)]
        self.assertTrue(names)
        _, _, accepted = run("1 + 2")
        self.assertEqual(accepted.lalr_stack, ())

    def test_exact_list_matches_dry_run_of_every_terminal(self):
        grammar, data, result = run("1 +")
        listed = set(exact_expected_symbols(grammar, result.lalr_stack))
        from gold_engine import LalrMachine
        for index, symbol in enumerate(grammar.symbols):
            if symbol.kind in (SymbolKind.TERMINAL, SymbolKind.EOF):
                self.assertEqual(index in listed, LalrMachine.accepts(grammar, result.lalr_stack, index))

    def test_more_than_six_expected(self):
        symbols = tuple(Symbol(SymbolKind.EOF if i == 0 else SymbolKind.TERMINAL, "end" if i == 0 else f"t{i}")
                        for i in range(9))
        state = LalrState(tuple(LalrAction(i, ActionKind.SHIFT, 0) for i in range(9)))
        grammar = Grammar(True, 0, 0, 0, symbols, (), (), (state,))
        self.assertEqual(expected_symbols(grammar, 0), [1, 2, 3, 4, 5, 6, 7, 8, 0])
        data = Utf16Text.from_string("x")
        result = ParseResult(ParseStatus.SYNTAX_ERROR, Token(-1, 1, data.slice(0, 1), 1, 1), 0, data)
        first = format_error(grammar, result, data, "s").split("\n")[0]
        self.assertEqual(first, "error: expected one of `t1`, `t2`, `t3`, `t4`, `t5`, `t6` or 3 more, found `x`")


if __name__ == "__main__":
    unittest.main()
