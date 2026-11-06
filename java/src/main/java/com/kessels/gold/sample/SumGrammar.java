// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.sample;

import com.kessels.gold.engine.ActionKind;
import com.kessels.gold.engine.CharSet;
import com.kessels.gold.engine.DfaEdge;
import com.kessels.gold.engine.DfaState;
import com.kessels.gold.engine.Grammar;
import com.kessels.gold.engine.LalrAction;
import com.kessels.gold.engine.LalrState;
import com.kessels.gold.engine.Rule;
import com.kessels.gold.engine.Symbol;
import com.kessels.gold.engine.SymbolKind;

/** Hand-built tables of the sample "Sum" grammar (see docs/DESIGN.md section 8). */
final class SumGrammar {
    private SumGrammar() { }

    static Grammar create() {
        Symbol[] symbols = {
            new Symbol(SymbolKind.EOF, "EOF"),
            new Symbol(SymbolKind.ERROR, "Error"),
            new Symbol(SymbolKind.WHITE_SPACE, "Whitespace"),
            new Symbol(SymbolKind.COMMENT_LINE, "//"),
            new Symbol(SymbolKind.COMMENT_START, "/*"),
            new Symbol(SymbolKind.COMMENT_END, "*/"),
            new Symbol(SymbolKind.TERMINAL, "Number"),
            new Symbol(SymbolKind.TERMINAL, "+"),
            new Symbol(SymbolKind.NON_TERMINAL, "Expr"),
            new Symbol(SymbolKind.NON_TERMINAL, "Program"),
        };

        CharSet digits = new CharSet("0123456789");
        CharSet plus = new CharSet("+");
        CharSet slash = new CharSet("/");
        CharSet star = new CharSet("*");
        CharSet whitespace = new CharSet("\t\n\u000B\f\r \u00A0\u2028\u2029\u202F\u205F\u3000");

        DfaState[] dfa = {
            new DfaState(-1, new DfaEdge[] {
                new DfaEdge(1, digits), new DfaEdge(2, plus), new DfaEdge(3, whitespace),
                new DfaEdge(4, slash), new DfaEdge(7, star)}),
            new DfaState(6, new DfaEdge[] {new DfaEdge(1, digits)}),
            new DfaState(7, new DfaEdge[0]),
            new DfaState(2, new DfaEdge[] {new DfaEdge(3, whitespace)}),
            new DfaState(-1, new DfaEdge[] {new DfaEdge(5, slash), new DfaEdge(6, star)}),
            new DfaState(3, new DfaEdge[0]),
            new DfaState(4, new DfaEdge[0]),
            new DfaState(-1, new DfaEdge[] {new DfaEdge(8, slash)}),
            new DfaState(5, new DfaEdge[0]),
        };

        Rule[] rules = {
            new Rule(9, new int[] {8}, "<Program> ::= <Expr>"),
            new Rule(8, new int[] {8, 7, 6}, "<Expr> ::= <Expr> + Number"),
            new Rule(8, new int[] {6}, "<Expr> ::= Number"),
        };

        LalrState[] lalr = {
            new LalrState(new LalrAction[] {
                new LalrAction(6, ActionKind.SHIFT, 1), new LalrAction(8, ActionKind.GOTO, 2),
                new LalrAction(9, ActionKind.GOTO, 3)}),
            new LalrState(new LalrAction[] {
                new LalrAction(0, ActionKind.REDUCE, 2), new LalrAction(7, ActionKind.REDUCE, 2)}),
            new LalrState(new LalrAction[] {
                new LalrAction(0, ActionKind.REDUCE, 0), new LalrAction(7, ActionKind.SHIFT, 4)}),
            new LalrState(new LalrAction[] {new LalrAction(0, ActionKind.ACCEPT, 0)}),
            new LalrState(new LalrAction[] {new LalrAction(6, ActionKind.SHIFT, 5)}),
            new LalrState(new LalrAction[] {
                new LalrAction(0, ActionKind.REDUCE, 1), new LalrAction(7, ActionKind.REDUCE, 1)}),
        };

        return new Grammar(true, 9, 0, 0, symbols, rules, dfa, lalr);
    }
}
