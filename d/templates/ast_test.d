// Evaluates a Calc expression through the generated typed AST (run by run_test.sh).
module ast_test;

import std.algorithm.comparison : max;
import std.array : join;
import std.conv : to;
import std.stdio : writeln;

import gold.engine;
import Calc_ast;
import Calc_grammar;

final class Evaluator : AstVisitor!int
{
    override int visit_Ast_AddExp_AddExp_Plus_MultExp(Ast_AddExp_AddExp_Plus_MultExp n) { return n.children[0].accept!int(this) + n.children[2].accept!int(this); }
    override int visit_Ast_AddExp_AddExp_Minus_MultExp(Ast_AddExp_AddExp_Minus_MultExp n) { return n.children[0].accept!int(this) - n.children[2].accept!int(this); }
    override int visit_Ast_AddExp_MultExp(Ast_AddExp_MultExp n) { return n.children[0].accept!int(this); }
    override int visit_Ast_MultExp_MultExp_Times_NegateExp(Ast_MultExp_MultExp_Times_NegateExp n) { return n.children[0].accept!int(this) * n.children[2].accept!int(this); }
    override int visit_Ast_MultExp_MultExp_Div_NegateExp(Ast_MultExp_MultExp_Div_NegateExp n) { return n.children[0].accept!int(this) / n.children[2].accept!int(this); }
    override int visit_Ast_MultExp_NegateExp(Ast_MultExp_NegateExp n) { return n.children[0].accept!int(this); }
    override int visit_Ast_NegateExp_Minus_Value(Ast_NegateExp_Minus_Value n) { return -n.children[1].accept!int(this); }
    override int visit_Ast_NegateExp_Value(Ast_NegateExp_Value n) { return n.children[0].accept!int(this); }
    override int visit_Ast_Value_Number(Ast_Value_Number n) { return n.children[0].text.to!int; }
    override int visit_Ast_Value_Lparen_AddExp_Rparen(Ast_Value_Lparen_AddExp_Rparen n) { return n.children[1].accept!int(this); }
}

final class Counter : AstVisitor!int
{
    int nodes;

    override int visitDefault(AstNode node)
    {
        nodes++;
        return super.visitDefault(node);
    }
}

int main()
{
    Grammar grammar = CalcGrammar.create();
    auto result = new Parser(grammar).parseString("10 / 2 + 1 * (3 - 4) - -5", ParserOptions(false));
    AstNode root = AstBuilder.build(result.token);
    auto counter = new Counter;
    root.accept!int(counter);
    writeln("value: ", root.accept!int(new Evaluator));
    writeln("root: ", root.name, " rule ", root.rule, " head ", root.head);
    writeln("nodes: ", counter.nodes, " text: ", root.text);

    // tree utilities on the generic parse tree
    Token top = result.token;
    string[] terminalTexts;
    foreach (t; terminals(top))
    {
        terminalTexts ~= t.dataText;
    }
    writeln("terminals: ", terminalTexts.join(" "));
    string[] numbers;
    foreach (t; findAll(top, (Token t) => symbolName(grammar, t) == "Number"))
    {
        numbers ~= t.dataText;
    }
    writeln("numbers: ", numbers.join(","));
    writeln("named: ", childrenNamed(grammar, top, "Add Exp").length, " ", textOf(childNamed(grammar, top, "Mult Exp")));
    int depth = 0, maxDepth = 0;
    visit(top, (Token _) { depth++; maxDepth = max(maxDepth, depth); return true; }, (Token _) { depth--; });
    writeln("depth: ", maxDepth);
    int entered = 0;
    visit(top, (Token t) { entered++; return symbolName(grammar, t) != "Value"; });
    writeln("skip-value: ", entered);
    writeln("sexp: ", toSexp(grammar, top));
    Token small = new Parser(grammar).parseString("(1 + 2) * 3", ParserOptions(true)).token;
    writeln("pretty:");
    writeln(toSexp(grammar, small, true));
    return 0;
}
