//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
//! Hand-built tables of the sample "Sum" grammar (see docs/DESIGN.md, section 8).

use gold_engine::{
    ActionKind, CharSet, DfaEdge, DfaState, Grammar, LalrAction, LalrState, Rule, Symbol,
    SymbolKind,
};

fn symbol(kind: SymbolKind, name: &str) -> Symbol {
    Symbol {
        kind,
        name: name.to_string(),
    }
}

fn edge(target_state: usize, character_set: &CharSet) -> DfaEdge {
    DfaEdge {
        target_state,
        character_set: character_set.clone(),
    }
}

fn state(accept_symbol: Option<usize>, edges: Vec<DfaEdge>) -> DfaState {
    DfaState {
        accept_symbol,
        edges,
    }
}

fn rule(head: usize, symbols: &[usize], description: &str) -> Rule {
    Rule {
        head,
        symbols: symbols.to_vec(),
        description: description.to_string(),
    }
}

fn action(entry: usize, kind: ActionKind, target: usize) -> LalrAction {
    LalrAction {
        entry,
        kind,
        target,
    }
}

/// Builds `Expr ::= Expr '+' Number | Number`, `Program ::= Expr`.
pub fn sum_grammar() -> Grammar {
    use ActionKind::{Accept, Goto, Reduce, Shift};

    let digits = CharSet::of("0123456789");
    let plus = CharSet::of("+");
    let slash = CharSet::of("/");
    let star = CharSet::of("*");
    let white_space = CharSet::from_units(vec![
        0x0009, 0x000A, 0x000B, 0x000C, 0x000D, 0x0020, 0x00A0, 0x2028, 0x2029, 0x202F, 0x205F,
        0x3000,
    ]);

    Grammar {
        case_sensitive: true,
        initial_symbol: 9,
        initial_dfa_state: 0,
        initial_lalr_state: 0,
        symbols: vec![
            symbol(SymbolKind::Eof, "EOF"),
            symbol(SymbolKind::Error, "Error"),
            symbol(SymbolKind::WhiteSpace, "Whitespace"),
            symbol(SymbolKind::CommentLine, "//"),
            symbol(SymbolKind::CommentStart, "/*"),
            symbol(SymbolKind::CommentEnd, "*/"),
            symbol(SymbolKind::Terminal, "Number"),
            symbol(SymbolKind::Terminal, "+"),
            symbol(SymbolKind::NonTerminal, "Expr"),
            symbol(SymbolKind::NonTerminal, "Program"),
        ],
        rules: vec![
            rule(9, &[8], "<Program> ::= <Expr>"),
            rule(8, &[8, 7, 6], "<Expr> ::= <Expr> + Number"),
            rule(8, &[6], "<Expr> ::= Number"),
        ],
        dfa_states: vec![
            state(
                None,
                vec![
                    edge(1, &digits),
                    edge(2, &plus),
                    edge(3, &white_space),
                    edge(4, &slash),
                    edge(7, &star),
                ],
            ),
            state(Some(6), vec![edge(1, &digits)]),
            state(Some(7), vec![]),
            state(Some(2), vec![edge(3, &white_space)]),
            state(None, vec![edge(5, &slash), edge(6, &star)]),
            state(Some(3), vec![]),
            state(Some(4), vec![]),
            state(None, vec![edge(8, &slash)]),
            state(Some(5), vec![]),
        ],
        lalr_states: vec![
            LalrState {
                actions: vec![action(6, Shift, 1), action(8, Goto, 2), action(9, Goto, 3)],
            },
            LalrState {
                actions: vec![action(0, Reduce, 2), action(7, Reduce, 2)],
            },
            LalrState {
                actions: vec![action(0, Reduce, 0), action(7, Shift, 4)],
            },
            LalrState {
                actions: vec![action(0, Accept, 0)],
            },
            LalrState {
                actions: vec![action(6, Shift, 5)],
            },
            LalrState {
                actions: vec![action(0, Reduce, 1), action(7, Reduce, 1)],
            },
        ],
    }
}
