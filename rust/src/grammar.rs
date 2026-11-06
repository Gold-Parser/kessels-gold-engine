//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
//! Immutable grammar tables (the C `Grammar` global, passed in explicitly).

use crate::charset::CharSet;
use crate::enums::{ActionKind, SymbolKind};

/// Symbol index of the end-of-file symbol (GOLD convention).
pub const EOF_SYMBOL: usize = 0;
/// Symbol index of the error symbol (GOLD convention).
pub const ERROR_SYMBOL: usize = 1;

#[derive(Clone, Debug)]
pub struct Symbol {
    pub kind: SymbolKind,
    pub name: String,
}

#[derive(Clone, Debug)]
pub struct DfaEdge {
    /// Index into `Grammar::dfa_states`.
    pub target_state: usize,
    pub character_set: CharSet,
}

#[derive(Clone, Debug)]
pub struct DfaState {
    /// Index into `Grammar::symbols`, `None` when the state is not accepting.
    pub accept_symbol: Option<usize>,
    pub edges: Vec<DfaEdge>,
}

#[derive(Clone, Debug)]
pub struct Rule {
    /// Index into `Grammar::symbols`.
    pub head: usize,
    pub symbols: Vec<usize>,
    pub description: String,
}

#[derive(Clone, Copy, Debug)]
pub struct LalrAction {
    /// Index into `Grammar::symbols`.
    pub entry: usize,
    pub kind: ActionKind,
    /// LALR state (shift/goto) or rule index (reduce).
    pub target: usize,
}

#[derive(Clone, Debug)]
pub struct LalrState {
    pub actions: Vec<LalrAction>,
}

#[derive(Clone, Debug)]
pub struct Grammar {
    /// Kept for parity with GOLD; the engine itself does not use it.
    pub case_sensitive: bool,
    pub initial_symbol: usize,
    pub initial_dfa_state: usize,
    pub initial_lalr_state: usize,
    pub symbols: Vec<Symbol>,
    pub rules: Vec<Rule>,
    pub dfa_states: Vec<DfaState>,
    pub lalr_states: Vec<LalrState>,
}

impl Grammar {
    /// Name of the symbol with the given index.
    pub fn symbol_name(&self, symbol: usize) -> &str {
        &self.symbols[symbol].name
    }
}
