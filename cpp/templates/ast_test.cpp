// Evaluates a Calc expression through the generated typed AST (run by run_test.sh).
#include <iostream>
#include <string>

#include "Calc_ast.hpp"
#include "Calc_grammar.hpp"
#include "kessels/gold/parser.hpp"
#include "kessels/gold/tree.hpp"
#include "kessels/gold/utf16_text.hpp"

using namespace CalcAst;
namespace tree = kessels::gold::tree;
using kessels::gold::Grammar;
using kessels::gold::Parser;
using kessels::gold::ParserOptions;
using kessels::gold::Token;
using kessels::gold::utf16_to_utf8;

namespace {

class Evaluator : public AstVisitor {
public:
    long value{0};

    long eval(const AstNode& n) {
        n.accept(*this);
        return value;
    }
    void visit_Ast_AddExp_AddExp_Plus_MultExp(const Ast_AddExp_AddExp_Plus_MultExp& n) override { long a = eval(*n.children[0]); value = a + eval(*n.children[2]); }
    void visit_Ast_AddExp_AddExp_Minus_MultExp(const Ast_AddExp_AddExp_Minus_MultExp& n) override { long a = eval(*n.children[0]); value = a - eval(*n.children[2]); }
    void visit_Ast_AddExp_MultExp(const Ast_AddExp_MultExp& n) override { eval(*n.children[0]); }
    void visit_Ast_MultExp_MultExp_Times_NegateExp(const Ast_MultExp_MultExp_Times_NegateExp& n) override { long a = eval(*n.children[0]); value = a * eval(*n.children[2]); }
    void visit_Ast_MultExp_MultExp_Div_NegateExp(const Ast_MultExp_MultExp_Div_NegateExp& n) override { long a = eval(*n.children[0]); value = a / eval(*n.children[2]); }
    void visit_Ast_MultExp_NegateExp(const Ast_MultExp_NegateExp& n) override { eval(*n.children[0]); }
    void visit_Ast_NegateExp_Minus_Value(const Ast_NegateExp_Minus_Value& n) override { value = -eval(*n.children[1]); }
    void visit_Ast_NegateExp_Value(const Ast_NegateExp_Value& n) override { eval(*n.children[0]); }
    void visit_Ast_Value_Number(const Ast_Value_Number& n) override { value = std::stol(utf16_to_utf8(n.children[0]->text())); }
    void visit_Ast_Value_Lparen_AddExp_Rparen(const Ast_Value_Lparen_AddExp_Rparen& n) override { eval(*n.children[1]); }
};

class Counter : public AstVisitor {
public:
    int nodes{0};
    void visit_default(const AstNode& node) override {
        ++nodes;
        AstVisitor::visit_default(node);
    }
};

std::string join(const std::vector<const Token*>& tokens, const char* separator) {
    std::string out;
    for (const Token* token : tokens) out += (out.empty() ? "" : separator) + utf16_to_utf8(token->data_text());
    return out;
}

}  // namespace

int main() {
    const Grammar grammar = CalcGrammar::create();
    const Parser parser(grammar);
    const auto parsed = parser.parse_string(u"10 / 2 + 1 * (3 - 4) - -5", ParserOptions{.trim_reductions = false});
    const auto root = build_ast(*parsed.token);
    Counter counter;
    root->accept(counter);
    Evaluator evaluator;
    std::cout << "value: " << evaluator.eval(*root) << "\n";
    std::cout << "root: " << root->name() << " rule " << root->rule() << " head " << root->head() << "\n";
    std::cout << "nodes: " << counter.nodes << " text: " << utf16_to_utf8(root->text()) << "\n";

    // tree utilities on the generic parse tree
    const Token& top = *parsed.token;
    std::cout << "terminals: " << join(tree::terminals(top), " ") << "\n";
    std::cout << "numbers: "
              << join(tree::find_all(top, [&](const Token& t) { return tree::symbol_name(grammar, t) == u"Number"; }), ",")
              << "\n";
    std::cout << "named: " << tree::children_named(grammar, top, u"Add Exp").size() << " "
              << utf16_to_utf8(tree::text(*tree::child_named(grammar, top, u"Mult Exp"))) << "\n";
    int depth = 0;
    int max_depth = 0;
    tree::visit(top, [&](const Token&) { max_depth = std::max(max_depth, ++depth); return true; }, [&](const Token&) { --depth; });
    std::cout << "depth: " << max_depth << "\n";
    int entered = 0;
    tree::visit(top, [&](const Token& t) { ++entered; return tree::symbol_name(grammar, t) != u"Value"; });
    std::cout << "skip-value: " << entered << "\n";
    std::cout << "sexp: " << utf16_to_utf8(tree::to_sexp(grammar, top)) << "\n";
    const auto small = parser.parse_string(u"(1 + 2) * 3", ParserOptions{.trim_reductions = true});
    std::cout << "pretty:\n" << utf16_to_utf8(tree::to_sexp(grammar, *small.token, true)) << "\n";
}
