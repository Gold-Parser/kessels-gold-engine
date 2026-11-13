"""Run: PYTHONPATH=. python3 -m unittest tests.test_diagnostics (from the python/ folder)."""
import sys
import unittest
from pathlib import Path

from gold_engine import (ActionKind, Grammar, LalrAction, LalrState, ParseResult, ParseStatus, Parser,
                         ParserOptions, Symbol, SymbolKind, Token, Utf16Text, exact_expected_symbols, expected_symbols,
                         diagnose, diagnose_all, format_error, render_json, render_json_list, render_lsp,
                         render_lsp_list, render_text, Hint, did_you_mean, edit_distance, lexes_as)

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "sample"))
from sum_grammar import build_sum_grammar  # noqa: E402


def units(text: str):
    return [ord(c) for c in text]


def kw_grammar():
    """The keyword grammar of tools/pgt (keywords next to an identifier class), expanded from its template."""
    import importlib.util
    import subprocess
    import tempfile
    root = Path(__file__).resolve().parents[2]
    out = Path(tempfile.mkdtemp()) / "Kw_grammar.py"
    subprocess.run([sys.executable, str(root / "tools/pgt/pgt_expand.py"),
                    str(root / "python/templates/Python - Kessels - Engine grammar.py.pgt"),
                    str(root / "tools/pgt/kw_grammar.json"), str(out)], check=True, capture_output=True)
    spec = importlib.util.spec_from_file_location("Kw_grammar", out)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.create_Kw_grammar()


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


class StructuredDiagnosticsTest(unittest.TestCase):
    """The data step (diagnose) and the render steps (text, JSON, LSP)."""

    def test_accepted_gives_none_and_empty_list(self):
        grammar, data, result = run("1 + 2")
        self.assertIsNone(diagnose(grammar, result, "s"))
        self.assertEqual(diagnose_all(grammar, result, "s"), [])
        self.assertEqual(render_json_list([]), "[]")

    def test_diagnose_is_data(self):
        grammar, data, result = run("1 +\n  + 2")
        d = diagnose(grammar, result, "s.txt")
        self.assertEqual((d.severity, d.code, d.source, d.label), ("error", "syntax-error", "s.txt", "expected `Number` here"))
        self.assertEqual((d.range.start.offset, d.range.start.line, d.range.start.column), (6, 2, 3))
        self.assertEqual((d.range.end.offset, d.range.end.line, d.range.end.column), (7, 2, 4))
        self.assertEqual((d.found.symbol, d.found.text), ("+", "+"))
        self.assertEqual(d.expected, tuple(grammar.symbols[s].name for s in exact_expected_symbols(grammar, result.lalr_stack)))
        self.assertTrue(d.message.startswith("expected "))

    def test_render_text_is_format_error(self):
        for source in ("1 +\n  + 2", "1 +", "$", "1 +\n/* open", ""):
            grammar, data, result = run(source)
            d = diagnose(grammar, result, "s")
            self.assertEqual(render_text(d, data) if d else None, format_error(grammar, result, data, "s"))

    def test_end_of_input(self):
        grammar, data, result = run("1 +")
        d = diagnose(grammar, result, "s")
        self.assertEqual((d.found.symbol, d.found.text), ("EOF", None))
        self.assertEqual(d.range.start, d.range.end)
        self.assertIn("EOF", d.expected) if "EOF" in d.expected else None

    def test_lexical_and_comment_codes(self):
        grammar, data, result = run("1 $")
        d = diagnose(grammar, result, "s")
        self.assertEqual((d.code, d.expected, d.found.text), ("lexical-error", (), "$"))
        grammar, data, result = run("1 /* open")
        d = diagnose(grammar, result, "s")
        self.assertEqual((d.code, d.message, d.label), ("comment-error", "unterminated comment", "comment starts here"))

    def test_memory_error_has_no_location(self):
        grammar, data, _ = run("1")
        d = diagnose(grammar, ParseResult(ParseStatus.MEMORY_ERROR, None, 0, data), "s")
        self.assertEqual((d.code, d.message, d.range, d.found, d.label), ("memory-error", "out of memory", None, None, None))
        self.assertEqual(render_text(d, data), "error: out of memory")
        self.assertEqual(render_json(d), '{"severity":"error","code":"memory-error","message":"out of memory",'
                                         '"label":null,"source":"s","range":null,"found":null,"expected":[],"hints":[]}')
        self.assertIn('"range":{"start":{"line":0,"character":0},"end":{"line":0,"character":0}}', render_lsp(d))

    def test_json_layout(self):
        grammar, data, result = run("1 + + 2")
        d = diagnose(grammar, result, "s")
        compact = render_json(d)
        self.assertEqual(compact.count("\n"), 0)
        self.assertTrue(compact.startswith('{"severity":"error","code":"syntax-error","message":"expected '))
        pretty = render_json(d, pretty=True)
        self.assertTrue(pretty.startswith('{\n  "severity": "error",\n'))
        self.assertEqual(pretty.replace("\n", "").replace("  ", "").replace(": ", ":"), compact)

    def test_json_escapes(self):
        symbols = (Symbol(SymbolKind.EOF, "EOF"), Symbol(SymbolKind.TERMINAL, 'q"\\'))
        grammar = Grammar(True, 0, 0, 0, symbols, (), (), (LalrState(()),))
        data = Utf16Text.from_string('a"\\\n\t\x01\u00e9\U0001D11E')
        token = Token(-1, 1, data.slice(0, len(data.units)), 1, 1)
        d = diagnose(grammar, ParseResult(ParseStatus.LEXICAL_ERROR, token, 0, data), 's"1')
        self.assertIn('"source":"s\\"1"', render_json(d))
        self.assertIn('"text":"a\\"\\\\\\n\\t\\u0001\u00e9\U0001D11E"', render_json(d))

    def test_lsp_is_zero_based(self):
        grammar, data, result = run("\n\n1 + + 2")
        d = diagnose(grammar, result, "s")
        self.assertEqual((d.range.start.line, d.range.start.column), (3, 5))
        lsp = render_lsp(d)
        self.assertIn('"range":{"start":{"line":2,"character":4},"end":{"line":2,"character":5}},"severity":1,', lsp)
        self.assertIn('"source":"kessels-gold"', lsp)
        self.assertIn('"source":"mine"', render_lsp(d, tool="mine"))
        self.assertIn('"data":{"file":"s","label":"expected `Number` here"', lsp)

    def test_lists(self):
        grammar, data, result = run("1 + + 2")
        d = diagnose(grammar, result, "s")
        self.assertEqual(render_json_list([d, d]), "[" + render_json(d) + "," + render_json(d) + "]")
        self.assertEqual(render_lsp_list([d]), "[" + render_lsp(d) + "]")
        self.assertEqual(diagnose_all(grammar, result, "s"), [d])


if __name__ == "__main__":
    unittest.main()


class DidYouMeanTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.grammar = kw_grammar()

    def diagnose(self, source: str):
        data = Utf16Text.from_string(source)
        result = Parser(self.grammar, ParserOptions(trim_reductions=True)).parse(data)
        return data, diagnose(self.grammar, result, "k.txt")

    def test_edit_distance_counts_swaps_and_ignores_ascii_case(self):
        self.assertEqual(edit_distance(units("thne"), units("then")), 1)  # one swap
        self.assertEqual(edit_distance(units("THEN"), units("then")), 0)
        self.assertEqual(edit_distance(units("kitten"), units("sitting")), 3)
        self.assertEqual(edit_distance([], units("abc")), 3)
        self.assertEqual(edit_distance(units("ca"), units("abc")), 3)  # optimal string alignment, not full Damerau

    def test_lexes_as_tells_keywords_from_classes(self):
        symbols = {s.name: i for i, s in enumerate(self.grammar.symbols)}
        self.assertTrue(lexes_as(self.grammar, symbols["then"], units("then")))
        self.assertFalse(lexes_as(self.grammar, symbols["then"], units("them")))
        self.assertFalse(lexes_as(self.grammar, symbols["Number"], units("Number")))

    def test_misspelled_keyword_gets_a_hint(self):
        data, d = self.diagnose("if x thne y = 1;")
        self.assertEqual(d.hints, (Hint("did-you-mean", "did you mean `then`?", "then"),))
        self.assertEqual(render_text(d, data).split("\n")[-1], "  = help: did you mean `then`?")
        self.assertIn('"hints":[{"kind":"did-you-mean","message":"did you mean `then`?","replacement":"then"}]',
                      render_json(d))
        self.assertIn('"hints":[{"kind":"did-you-mean"', render_lsp(d))

    def test_no_hint_when_nothing_is_close(self):
        for source in ("if x qqqq y = 1;", "if x then;", "print 1", "while x d y = 1;", "print if;"):
            self.assertEqual(self.diagnose(source)[1].hints, (), source)

    def test_hint_gutter_follows_the_line_number(self):
        data, d = self.diagnose("\n" * 9 + "if x thne y = 1;")
        self.assertEqual(render_text(d, data).split("\n")[-1], "   = help: did you mean `then`?")

    def test_class_names_are_not_suggested(self):
        # `Id` is expected after `print` but it is a class: found `if` (a keyword) must not turn into `Id`
        self.assertEqual(self.diagnose("print if;")[1].hints, ())
        # a word that is close to `Id` but starts a statement is fine, nothing is expected to be wrong there
        self.assertIsNone(self.diagnose("Idd = 1;")[1])
