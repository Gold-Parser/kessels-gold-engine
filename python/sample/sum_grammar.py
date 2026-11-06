"""Hand-built tables of the sample "Sum" grammar (see docs/DESIGN.md section 8).

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
"""

from __future__ import annotations

from gold_engine import (ActionKind, CharSet, DfaEdge, DfaState, Grammar, LalrAction,
                         LalrState, Rule, Symbol, SymbolKind)


def build_sum_grammar() -> Grammar:
    digits = CharSet.from_string("0123456789")
    plus, slash, star = (CharSet.from_string(c) for c in "+/*")
    white = CharSet.from_string("\t\n\v\f\r      　")

    symbols = (
        Symbol(SymbolKind.EOF, "EOF"), Symbol(SymbolKind.ERROR, "Error"),
        Symbol(SymbolKind.WHITE_SPACE, "Whitespace"), Symbol(SymbolKind.COMMENT_LINE, "//"),
        Symbol(SymbolKind.COMMENT_START, "/*"), Symbol(SymbolKind.COMMENT_END, "*/"),
        Symbol(SymbolKind.TERMINAL, "Number"), Symbol(SymbolKind.TERMINAL, "+"),
        Symbol(SymbolKind.NON_TERMINAL, "Expr"), Symbol(SymbolKind.NON_TERMINAL, "Program"),
    )
    dfa_states = (
        DfaState(-1, (DfaEdge(1, digits), DfaEdge(2, plus), DfaEdge(3, white),
                      DfaEdge(4, slash), DfaEdge(7, star))),
        DfaState(6, (DfaEdge(1, digits),)),
        DfaState(7),
        DfaState(2, (DfaEdge(3, white),)),
        DfaState(-1, (DfaEdge(5, slash), DfaEdge(6, star))),
        DfaState(3),
        DfaState(4),
        DfaState(-1, (DfaEdge(8, slash),)),
        DfaState(5),
    )
    rules = (
        Rule(9, (8,), "<Program> ::= <Expr>"),
        Rule(8, (8, 7, 6), "<Expr> ::= <Expr> + Number"),
        Rule(8, (6,), "<Expr> ::= Number"),
    )
    shift, reduce, goto, accept = (ActionKind.SHIFT, ActionKind.REDUCE,
                                   ActionKind.GOTO, ActionKind.ACCEPT)
    lalr_states = (
        LalrState((LalrAction(6, shift, 1), LalrAction(8, goto, 2), LalrAction(9, goto, 3))),
        LalrState((LalrAction(0, reduce, 2), LalrAction(7, reduce, 2))),
        LalrState((LalrAction(0, reduce, 0), LalrAction(7, shift, 4))),
        LalrState((LalrAction(0, accept, 0),)),
        LalrState((LalrAction(6, shift, 5),)),
        LalrState((LalrAction(0, reduce, 1), LalrAction(7, reduce, 1))),
    )
    return Grammar(True, 9, 0, 0, symbols, rules, dfa_states, lalr_states)
