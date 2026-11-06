// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
// Hand-built tables of the "Sum" sample grammar (see docs/DESIGN.md section 8).
#pragma once

#include "kessels/gold/grammar.hpp"

namespace sample {

inline kessels::gold::Grammar make_sum_grammar() {
    using namespace kessels::gold;
    Grammar g;
    g.case_sensitive = true;
    g.initial_symbol = 9;
    g.initial_dfa_state = 0;
    g.initial_lalr_state = 0;

    g.symbols = {
        {SymbolKind::Eof, u"EOF"},           {SymbolKind::Error, u"Error"},
        {SymbolKind::WhiteSpace, u"Whitespace"}, {SymbolKind::CommentLine, u"//"},
        {SymbolKind::CommentStart, u"/*"},   {SymbolKind::CommentEnd, u"*/"},
        {SymbolKind::Terminal, u"Number"},   {SymbolKind::Terminal, u"+"},
        {SymbolKind::NonTerminal, u"Expr"},  {SymbolKind::NonTerminal, u"Program"},
    };

    const CharSet digits{u"0123456789"};
    const CharSet plus{u"+"};
    const CharSet slash{u"/"};
    const CharSet star{u"*"};
    const CharSet white_space{u"\t\n\v\f\r      　"};

    g.dfa_states = {
        {-1, {{1, digits}, {2, plus}, {3, white_space}, {4, slash}, {7, star}}},
        {6, {{1, digits}}},
        {7, {}},
        {2, {{3, white_space}}},
        {-1, {{5, slash}, {6, star}}},
        {3, {}},
        {4, {}},
        {-1, {{8, slash}}},
        {5, {}},
    };

    g.rules = {
        {9, {8}, u"<Program> ::= <Expr>"},
        {8, {8, 7, 6}, u"<Expr> ::= <Expr> + Number"},
        {8, {6}, u"<Expr> ::= Number"},
    };

    using A = ActionKind;
    g.lalr_states = {
        {{{6, A::Shift, 1}, {8, A::Goto, 2}, {9, A::Goto, 3}}},
        {{{0, A::Reduce, 2}, {7, A::Reduce, 2}}},
        {{{0, A::Reduce, 0}, {7, A::Shift, 4}}},
        {{{0, A::Accept, 0}}},
        {{{6, A::Shift, 5}}},
        {{{0, A::Reduce, 1}, {7, A::Reduce, 1}}},
    };
    return g;
}

}  // namespace sample
