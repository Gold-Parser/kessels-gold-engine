"""Run: PYTHONPATH=. python3 -m unittest tests.test_tree (from the python/ folder)."""
import sys
import unittest
from pathlib import Path

from gold_engine import Parser, ParserOptions, tree

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "sample"))
from sum_grammar import build_sum_grammar  # noqa: E402

G = build_sum_grammar()
P = Parser(G, ParserOptions(trim_reductions=True))


class TreeTest(unittest.TestCase):
    def test_walk_is_preorder(self):
        root = P.parse_string("1 + 2").token
        self.assertEqual([tree.symbol_name(G, t) for t in tree.walk(root)], ["Program", "Expr", "Number", "+", "Number"])

    def test_visit_skip_and_leave(self):
        root = P.parse_string("1 + 2").token
        events = []
        tree.visit(root, lambda t: events.append(">" + tree.symbol_name(G, t)) or tree.symbol_name(G, t) != "Expr",
                   lambda t: events.append("<" + tree.symbol_name(G, t)))
        self.assertEqual(events, [">Program", ">Expr", "<Expr", ">+", "<+", ">Number", "<Number", "<Program"])

    def test_text_and_search(self):
        root = P.parse_string("12 + 3").token
        self.assertEqual(tree.text(root), "12+3")
        self.assertEqual([t.data_text for t in tree.find_all(root, lambda t: tree.symbol_name(G, t) == "Number")], ["12", "3"])
        self.assertIsNone(tree.child_named(G, root, "Nope"))

    def test_sexp_quoting(self):
        self.assertEqual([tree.atom(v) for v in ["a", "", "(", "a b", 'q"', "é"]], ["a", '""', '"("', '"a b"', '"q\\""', '"é"'])

    def test_deep_tree_is_safe(self):
        root = P.parse_string("1" + " + 1" * 5000).token
        self.assertEqual(sum(1 for _ in tree.walk(root)), 15002)
        self.assertTrue(tree.to_sexp(G, root).startswith("(Program"))


if __name__ == "__main__":
    unittest.main()
