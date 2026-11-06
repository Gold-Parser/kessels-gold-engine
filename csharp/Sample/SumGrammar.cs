// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
using Kessels.Gold.Engine;

namespace Sample;

/// <summary>Hand-built tables of the sample "Sum" grammar (see docs/DESIGN.md section 8).</summary>
internal static class SumGrammar
{
    public static Grammar Create()
    {
        Symbol[] symbols =
        [
            new(SymbolKind.Eof, "EOF"),
            new(SymbolKind.Error, "Error"),
            new(SymbolKind.WhiteSpace, "Whitespace"),
            new(SymbolKind.CommentLine, "//"),
            new(SymbolKind.CommentStart, "/*"),
            new(SymbolKind.CommentEnd, "*/"),
            new(SymbolKind.Terminal, "Number"),
            new(SymbolKind.Terminal, "+"),
            new(SymbolKind.NonTerminal, "Expr"),
            new(SymbolKind.NonTerminal, "Program"),
        ];

        var digits = new CharSet("0123456789");
        var plus = new CharSet("+");
        var slash = new CharSet("/");
        var star = new CharSet("*");
        var whitespace = new CharSet("\t\n\v\f\r \u00A0\u2028\u2029\u202F\u205F\u3000");

        DfaState[] dfa =
        [
            new(-1, [new(1, digits), new(2, plus), new(3, whitespace), new(4, slash), new(7, star)]),
            new(6, [new(1, digits)]),
            new(7, []),
            new(2, [new(3, whitespace)]),
            new(-1, [new(5, slash), new(6, star)]),
            new(3, []),
            new(4, []),
            new(-1, [new(8, slash)]),
            new(5, []),
        ];

        Rule[] rules =
        [
            new(9, [8], "<Program> ::= <Expr>"),
            new(8, [8, 7, 6], "<Expr> ::= <Expr> + Number"),
            new(8, [6], "<Expr> ::= Number"),
        ];

        LalrState[] lalr =
        [
            new([new(6, ActionKind.Shift, 1), new(8, ActionKind.Goto, 2), new(9, ActionKind.Goto, 3)]),
            new([new(0, ActionKind.Reduce, 2), new(7, ActionKind.Reduce, 2)]),
            new([new(0, ActionKind.Reduce, 0), new(7, ActionKind.Shift, 4)]),
            new([new(0, ActionKind.Accept, 0)]),
            new([new(6, ActionKind.Shift, 5)]),
            new([new(0, ActionKind.Reduce, 1), new(7, ActionKind.Reduce, 1)]),
        ];

        return new Grammar(true, 9, 0, 0, symbols, rules, dfa, lalr);
    }
}
