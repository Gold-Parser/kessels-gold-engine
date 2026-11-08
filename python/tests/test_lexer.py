"""Run: PYTHONPATH=. python3 -m unittest tests.test_lexer (from the python/ folder)."""
import sys
import unittest
from pathlib import Path

from gold_engine import Lexer, LexStatus, Parser, ParserOptions, SymbolKind, Utf16Text

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "sample"))
from sum_grammar import build_sum_grammar  # noqa: E402

GRAMMAR = build_sum_grammar()


def collect(lexer: Lexer):
    out = []
    while True:
        token = lexer.next()
        if lexer.status is LexStatus.NEED_MORE:
            return out
        out.append((lexer.status, token.symbol, token.data_text, token.line, token.column,
                    token.end_line, token.end_column, token.offset, token.end_offset))
        if lexer.status is LexStatus.OK and GRAMMAR.symbols[token.symbol].kind is SymbolKind.EOF:
            return out


class LexerTest(unittest.TestCase):
    def test_iteration_skips_white_space_and_comments(self):
        lexer = Lexer(GRAMMAR, Utf16Text.from_string("1 /* c */ + 2 // x"))
        names = [GRAMMAR.symbols[t.symbol].name for t in lexer]
        self.assertEqual(names, ["Number", "+", "Number"])
        self.assertIs(lexer.status, LexStatus.OK)

    def test_offsets_slice_the_input(self):
        source = "10 +\r\n  2"
        for token in Lexer(GRAMMAR, Utf16Text.from_string(source)):
            self.assertEqual(source[token.offset:token.end_offset], token.data_text)

    def test_end_position_after_line_break_inside_token(self):
        # a token that ends right before a line break ends on the same line
        lexer = Lexer(GRAMMAR, Utf16Text.from_string("7\n8"))
        first, second = list(lexer)
        self.assertEqual((first.end_line, first.end_column), (1, 2))
        self.assertEqual((second.line, second.column, second.offset), (2, 1, 2))

    def test_lexical_error_does_not_stop_the_lexer(self):
        lexer = Lexer(GRAMMAR, Utf16Text.from_string("1 $ 2"))
        statuses = [s for s, *_ in collect(lexer)]
        self.assertEqual(statuses, [LexStatus.OK, LexStatus.LEXICAL_ERROR, LexStatus.OK, LexStatus.OK])

    def test_unterminated_comment_reports_innermost_start_then_eof(self):
        lexer = Lexer(GRAMMAR, Utf16Text.from_string("1 /* a /* b"))
        rows = collect(lexer)
        self.assertEqual(rows[1][0], LexStatus.COMMENT_ERROR)
        self.assertEqual(rows[1][7], 7)  # the inner "/*"
        self.assertEqual(rows[2][0], LexStatus.OK)

    def test_every_chunking_gives_the_same_tokens(self):
        sources = ["40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4", "1 $ 2", "1 + /* never closed", "7 // tail\r\n+ 8",
                   "12345 + 678\r", "1\U0001D11E 2", "", "// only a comment"]
        for source in sources:
            whole = collect(Lexer(GRAMMAR, Utf16Text.from_string(source)))
            units = len(source.encode("utf-16-le")) // 2
            for size in range(1, units + 2):
                text = source.encode("utf-16-le", "surrogatepass")
                lexer = Lexer.streaming(GRAMMAR)
                out = []
                for start in range(0, len(text), size * 2):
                    lexer.feed(Utf16Text.from_string(text[start:start + size * 2].decode("utf-16-le", "surrogatepass")))
                    out += collect(lexer)
                lexer.finish()
                out += collect(lexer)
                self.assertEqual(out, whole, f"{source!r} in chunks of {size}")

    def test_token_touching_chunk_end_waits(self):
        lexer = Lexer.streaming(GRAMMAR)
        lexer.feed("12")
        self.assertIsNone(lexer.next())
        self.assertIs(lexer.status, LexStatus.NEED_MORE)
        lexer.feed("3 ")
        token = lexer.next()
        self.assertEqual((token.data_text, token.offset), ("123", 0))
        self.assertIsNone(lexer.next())
        lexer.finish()
        self.assertIs(GRAMMAR.symbols[lexer.next().symbol].kind, SymbolKind.EOF)

    def test_feed_misuse(self):
        with self.assertRaises(ValueError):
            Lexer(GRAMMAR, Utf16Text.from_string("1")).feed("2")
        lexer = Lexer.streaming(GRAMMAR)
        lexer.finish()
        with self.assertRaises(ValueError):
            lexer.feed("1")

    def test_reduction_spans(self):
        result = Parser(GRAMMAR, ParserOptions(trim_reductions=True)).parse_string("1 +\n 22")
        root = result.token
        self.assertEqual((root.line, root.column, root.end_line, root.end_column, root.offset, root.end_offset),
                         (1, 1, 2, 4, 0, 7))
        self.assertEqual((root.children[0].end_offset, root.children[2].offset), (1, 5))


if __name__ == "__main__":
    unittest.main()
