"""Error recovery (ParserOptions.sync_tokens): behaviour that the shared oracle only shows indirectly."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "sample"))

from gold_engine import ParseStatus, Parser, ParserOptions, Utf16Text, format_errors  # noqa: E402
from sum_grammar import build_sum_grammar  # noqa: E402


class SumRecovery(unittest.TestCase):
    """The Sum grammar has no separator, so `+` is used as the synchronizing token (the test is about mechanics)."""

    def parser(self, **kw):
        return Parser(build_sum_grammar(), ParserOptions(**kw))

    def test_recovery_off_is_unchanged(self):
        result = self.parser().parse_string("1 + + 2")
        self.assertIs(result.status, ParseStatus.SYNTAX_ERROR)
        self.assertEqual(result.errors, ())
        self.assertIsNone(result.tree)

    def test_unknown_sync_token_is_rejected(self):
        with self.assertRaises(ValueError):
            self.parser(sync_tokens=("nope",))
        with self.assertRaises(ValueError):  # a nonterminal is not a synchronizing token
            self.parser(sync_tokens=("Expr",))

    def test_clean_input_has_no_errors_and_a_tree(self):
        result = self.parser(sync_tokens=("+",)).parse_string("1 + 2")
        self.assertTrue(result.is_accepted)
        self.assertEqual(result.errors, ())
        self.assertIs(result.tree, result.token)

    def test_lexical_errors_are_collected(self):
        text = Utf16Text.from_string("1 $ + 2 $ + 3")
        result = self.parser(sync_tokens=("+",)).parse(text)
        self.assertEqual([e.status for e in result.errors], [ParseStatus.LEXICAL_ERROR] * 2)
        self.assertIsNotNone(result.tree)  # the bad characters were dropped and the rest parsed
        self.assertEqual(result.status, ParseStatus.LEXICAL_ERROR)

    def test_every_error_formats_on_its_own(self):
        grammar = build_sum_grammar()
        text = Utf16Text.from_string("1 $ + 2 $")
        result = Parser(grammar, ParserOptions(sync_tokens=("+",))).parse(text)
        self.assertEqual(len(result.errors), 2)
        message = format_errors(grammar, result, text, "x")
        self.assertTrue(message.endswith("2 errors found"))

    def test_progress_is_guaranteed_on_garbage(self):
        # every token is wrong; the parse must still end, with a bounded number of errors
        result = self.parser(sync_tokens=("+",), max_errors=5).parse_string("+ + + + + + + + + +")
        self.assertLessEqual(len(result.errors), 5)

    def test_max_errors_truncates(self):
        result = self.parser(sync_tokens=("+",), max_errors=2).parse_string("$ $ $ $")
        self.assertEqual(len(result.errors), 2)
        self.assertTrue(result.truncated)
        self.assertIsNone(result.tree)

    def test_deep_input_does_not_recurse(self):
        source = "1" + " + 1" * 50_000 + " $"
        result = self.parser(sync_tokens=("+",)).parse_string(source)
        self.assertEqual(len(result.errors), 1)
        self.assertIsNotNone(result.tree)


if __name__ == "__main__":
    unittest.main()
