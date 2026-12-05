// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import GoldEngine

/// Hand-built tables of the sample "Sum" grammar (see docs/DESIGN.md section 8).
func createSumGrammar() -> Grammar {
    let symbols = [
        Symbol(.eof, "EOF"),
        Symbol(.error, "Error"),
        Symbol(.whiteSpace, "Whitespace"),
        Symbol(.commentLine, "//"),
        Symbol(.commentStart, "/*"),
        Symbol(.commentEnd, "*/"),
        Symbol(.terminal, "Number"),
        Symbol(.terminal, "+"),
        Symbol(.nonTerminal, "Expr"),
        Symbol(.nonTerminal, "Program"),
    ]

    let digits = CharSet("0123456789")
    let plus = CharSet("+")
    let slash = CharSet("/")
    let star = CharSet("*")
    let whitespace = CharSet("\t\n\u{0B}\u{0C}\r \u{00A0}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}")

    let dfa = [
        DfaState(-1, [DfaEdge(1, digits), DfaEdge(2, plus), DfaEdge(3, whitespace), DfaEdge(4, slash), DfaEdge(7, star)]),
        DfaState(6, [DfaEdge(1, digits)]),
        DfaState(7, []),
        DfaState(2, [DfaEdge(3, whitespace)]),
        DfaState(-1, [DfaEdge(5, slash), DfaEdge(6, star)]),
        DfaState(3, []),
        DfaState(4, []),
        DfaState(-1, [DfaEdge(8, slash)]),
        DfaState(5, []),
    ]

    let rules = [
        Rule(9, [8], "<Program> ::= <Expr>"),
        Rule(8, [8, 7, 6], "<Expr> ::= <Expr> + Number"),
        Rule(8, [6], "<Expr> ::= Number"),
    ]

    let lalr = [
        LalrState([LalrAction(6, .shift, 1), LalrAction(8, .goto, 2), LalrAction(9, .goto, 3)]),
        LalrState([LalrAction(0, .reduce, 2), LalrAction(7, .reduce, 2)]),
        LalrState([LalrAction(0, .reduce, 0), LalrAction(7, .shift, 4)]),
        LalrState([LalrAction(0, .accept, 0)]),
        LalrState([LalrAction(6, .shift, 5)]),
        LalrState([LalrAction(0, .reduce, 1), LalrAction(7, .reduce, 1)]),
    ]

    return Grammar(true, 9, 0, 0, symbols, rules, dfa, lalr)
}
