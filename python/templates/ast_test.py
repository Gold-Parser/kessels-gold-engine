"""Evaluates a Calc expression through the generated typed AST (run by run_test.sh)."""
import sys

from gold_engine import Parser, ParserOptions, Utf16Text, tree

from Calc_ast import AstNode, AstVisitor, build_ast
from Calc_grammar import create_Calc_grammar


class Evaluator(AstVisitor):
    def visit_Ast_AddExp_AddExp_Plus_MultExp(self, n):
        return n.children[0].accept(self) + n.children[2].accept(self)

    def visit_Ast_AddExp_AddExp_Minus_MultExp(self, n):
        return n.children[0].accept(self) - n.children[2].accept(self)

    def visit_Ast_AddExp_MultExp(self, n):
        return n.children[0].accept(self)

    def visit_Ast_MultExp_MultExp_Times_NegateExp(self, n):
        return n.children[0].accept(self) * n.children[2].accept(self)

    def visit_Ast_MultExp_MultExp_Div_NegateExp(self, n):
        return n.children[0].accept(self) // n.children[2].accept(self)

    def visit_Ast_MultExp_NegateExp(self, n):
        return n.children[0].accept(self)

    def visit_Ast_NegateExp_Minus_Value(self, n):
        return -n.children[1].accept(self)

    def visit_Ast_NegateExp_Value(self, n):
        return n.children[0].accept(self)

    def visit_Ast_Value_Number(self, n):
        return int(n.children[0].text)

    def visit_Ast_Value_Lparen_AddExp_Rparen(self, n):
        return n.children[1].accept(self)


class Counter(AstVisitor):
    def __init__(self):
        self.nodes = 0

    def visit_default(self, node: AstNode):
        self.nodes += 1
        super().visit_default(node)


grammar = create_Calc_grammar()
parsed = Parser(grammar, ParserOptions(trim_reductions=False)).parse(Utf16Text.from_string("10 / 2 + 1 * (3 - 4) - -5"))
root = build_ast(parsed.token)
counter = Counter()
root.accept(counter)
print("value:", root.accept(Evaluator()))
print("root:", root.NAME, "rule", root.RULE, "head", root.HEAD)
print("nodes:", counter.nodes, "text:", root.text)

# tree utilities on the generic parse tree
top = parsed.token
print("terminals:", " ".join(t.data_text for t in tree.terminals(top)))
print("numbers:", ",".join(t.data_text for t in tree.find_all(top, lambda t: tree.symbol_name(grammar, t) == "Number")))
print("named:", len(tree.children_named(grammar, top, "Add Exp")), tree.text(tree.child_named(grammar, top, "Mult Exp")))
depth = [0, 0]


def enter(t):
    depth[0] += 1
    depth[1] = max(depth)
    return True


def leave(t):
    depth[0] -= 1


tree.visit(top, enter, leave)
print("depth:", depth[1])
entered = []
tree.visit(top, lambda t: entered.append(t) or tree.symbol_name(grammar, t) != "Value")
print("skip-value:", len(entered))
print("sexp:", tree.to_sexp(grammar, top))
small = Parser(grammar, ParserOptions(trim_reductions=True)).parse(Utf16Text.from_string("(1 + 2) * 3")).token
print("pretty:")
print(tree.to_sexp(grammar, small, pretty=True))
