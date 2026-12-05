// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
module sum_grammar;

import gold.engine;

/// Hand-built tables of the sample "Sum" grammar (see docs/DESIGN.md section 8).
Grammar createSumGrammar()
{
    auto symbols = [
        Symbol(SymbolKind.eof, "EOF"),
        Symbol(SymbolKind.error, "Error"),
        Symbol(SymbolKind.whiteSpace, "Whitespace"),
        Symbol(SymbolKind.commentLine, "//"),
        Symbol(SymbolKind.commentStart, "/*"),
        Symbol(SymbolKind.commentEnd, "*/"),
        Symbol(SymbolKind.terminal, "Number"),
        Symbol(SymbolKind.terminal, "+"),
        Symbol(SymbolKind.nonTerminal, "Expr"),
        Symbol(SymbolKind.nonTerminal, "Program"),
    ];

    auto digits = CharSet("0123456789"w);
    auto plus = CharSet("+"w);
    auto slash = CharSet("/"w);
    auto star = CharSet("*"w);
    auto whitespace = CharSet("\t\n\v\f\r      　"w);

    auto dfa = [
        DfaState(-1, [DfaEdge(1, digits), DfaEdge(2, plus), DfaEdge(3, whitespace), DfaEdge(4, slash), DfaEdge(7, star)]),
        DfaState(6, [DfaEdge(1, digits)]),
        DfaState(7, []),
        DfaState(2, [DfaEdge(3, whitespace)]),
        DfaState(-1, [DfaEdge(5, slash), DfaEdge(6, star)]),
        DfaState(3, []),
        DfaState(4, []),
        DfaState(-1, [DfaEdge(8, slash)]),
        DfaState(5, []),
    ];

    auto rules = [
        Rule(9, [8], "<Program> ::= <Expr>"),
        Rule(8, [8, 7, 6], "<Expr> ::= <Expr> + Number"),
        Rule(8, [6], "<Expr> ::= Number"),
    ];

    auto lalr = [
        LalrState([LalrAction(6, ActionKind.shift, 1), LalrAction(8, ActionKind.goto_, 2), LalrAction(9, ActionKind.goto_, 3)]),
        LalrState([LalrAction(0, ActionKind.reduce, 2), LalrAction(7, ActionKind.reduce, 2)]),
        LalrState([LalrAction(0, ActionKind.reduce, 0), LalrAction(7, ActionKind.shift, 4)]),
        LalrState([LalrAction(0, ActionKind.accept, 0)]),
        LalrState([LalrAction(6, ActionKind.shift, 5)]),
        LalrState([LalrAction(0, ActionKind.reduce, 1), LalrAction(7, ActionKind.reduce, 1)]),
    ];

    return new Grammar(true, 9, 0, 0, symbols, rules, dfa, lalr);
}
