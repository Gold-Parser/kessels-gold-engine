//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
//!
//! Cache-friendly copy of the DFA and LALR tables, compiled once from a [`Grammar`] (see docs/PERFORMANCE.md).
//! The public `Grammar` types stay the source of truth; lookups give exactly the same answers as scanning them.

use crate::enums::ActionKind;
use crate::grammar::{Grammar, LalrAction};

/// Code units below this value use the per-state lookup row; others scan the edges.
const ASCII_LIMIT: usize = 256;
/// Dense LALR tables are used up to this many (state x symbol) cells; bigger grammars scan the action lists.
const MAX_DENSE_LALR_CELLS: usize = 4_000_000;
const NO_STATE: i32 = -1;

pub struct FlatTables<'g> {
    grammar: &'g Grammar,
    dfa_ascii: Vec<i32>,
    dfa_accept: Vec<i32>,
    symbol_count: usize,
    /// `(target << 3) | kind`, 0 = no action. Empty when the grammar is too large for a dense table.
    lalr_dense: Vec<i32>,
}

impl<'g> FlatTables<'g> {
    pub fn new(grammar: &'g Grammar) -> Self {
        let mut dfa_ascii = vec![NO_STATE; grammar.dfa_states.len() * ASCII_LIMIT];
        let mut dfa_accept = Vec::with_capacity(grammar.dfa_states.len());
        for (state, source) in grammar.dfa_states.iter().enumerate() {
            dfa_accept.push(source.accept_symbol.map_or(-1, |s| s as i32));
            for edge in &source.edges {
                // first matching edge wins, like the scan
                for unit in 0..ASCII_LIMIT {
                    let cell = &mut dfa_ascii[state * ASCII_LIMIT + unit];
                    if *cell == NO_STATE && edge.character_set.contains(unit as u16) {
                        *cell = edge.target_state as i32;
                    }
                }
            }
        }

        let symbol_count = grammar.symbols.len();
        let mut lalr_dense = Vec::new();
        if grammar.lalr_states.len() * symbol_count <= MAX_DENSE_LALR_CELLS {
            lalr_dense = vec![0; grammar.lalr_states.len() * symbol_count];
            for (state, source) in grammar.lalr_states.iter().enumerate() {
                for action in &source.actions {
                    let cell = &mut lalr_dense[state * symbol_count + action.entry];
                    if *cell == 0 {
                        *cell = ((action.target as i32) << 3) | action.kind as i32; // first action wins
                    }
                }
            }
        }
        Self { grammar, dfa_ascii, dfa_accept, symbol_count, lalr_dense }
    }

    pub fn grammar(&self) -> &'g Grammar {
        self.grammar
    }

    /// Next DFA state for a code unit, if any.
    #[inline]
    pub fn dfa_next(&self, state: usize, unit: u16) -> Option<usize> {
        if (unit as usize) < ASCII_LIMIT {
            let next = self.dfa_ascii[state * ASCII_LIMIT + unit as usize];
            return (next != NO_STATE).then_some(next as usize);
        }
        self.grammar.dfa_states[state]
            .edges
            .iter()
            .find(|e| e.character_set.contains(unit))
            .map(|e| e.target_state)
    }

    /// Accepting symbol of a DFA state.
    #[inline]
    pub fn dfa_accept(&self, state: usize) -> Option<usize> {
        let symbol = self.dfa_accept[state];
        (symbol >= 0).then_some(symbol as usize)
    }

    /// First action of `state` for `symbol` (same answer as scanning `LalrState::actions` in order).
    #[inline]
    pub fn lalr_action(&self, state: usize, symbol: usize) -> Option<LalrAction> {
        if !self.lalr_dense.is_empty() {
            let cell = self.lalr_dense[state * self.symbol_count + symbol];
            if cell == 0 {
                return None;
            }
            return Some(LalrAction { entry: symbol, kind: ActionKind::from_code((cell & 7) as u8), target: (cell >> 3) as usize });
        }
        self.grammar.lalr_states[state].actions.iter().find(|a| a.entry == symbol).copied()
    }
}
