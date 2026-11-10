//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

use crate::enums::{ActionKind, SymbolKind};
use crate::flat_tables::FlatTables;
use crate::grammar::{Grammar, LalrAction};
use crate::token::Token;
use crate::trace::Tracer;

/// Outcome of feeding one token to the machine.
#[derive(Debug)]
pub enum Fed<'a> {
    /// The token was shifted (or goto-ed) onto the stack.
    Consumed,
    /// The input is complete.
    Accepted,
    /// The token is not allowed here; it is handed back to the caller.
    SyntaxError(Token<'a>),
}

/// LALR action table walker plus parse stack (C: `ParseToken()`, iterative).
pub struct LalrMachine<'g, 'a> {
    grammar: &'g Grammar,
    tables: &'g FlatTables<'g>,
    trim_reductions: bool,
    state: usize,
    /// `(token, state before the token was shifted)`.
    stack: Vec<(Token<'a>, usize)>,
    /// Journal for exact error reporting: while one token is fed, every pop below the stack height that
    /// existed when `feed()` started is remembered (`low` = lowest height reached).
    start_state: usize,
    low: usize,
    journal: Vec<usize>,
}

impl<'g, 'a> LalrMachine<'g, 'a> {
    pub fn new(tables: &'g FlatTables<'g>, trim_reductions: bool) -> Self {
        let grammar = tables.grammar();
        Self {
            grammar,
            tables,
            trim_reductions,
            state: grammar.initial_lalr_state,
            stack: Vec::new(),
            start_state: grammar.initial_lalr_state,
            low: 0,
            journal: Vec::new(),
        }
    }

    /// LALR state stack (bottom to top, ending with the current state) as it was when the last `feed()`
    /// started, i.e. before that token triggered any reductions.
    pub fn error_stack(&self) -> Vec<usize> {
        let mut states: Vec<usize> = self.stack[..self.low].iter().map(|(_, state)| *state).collect();
        states.extend(self.journal.iter().rev());
        states.push(self.start_state);
        states
    }

    /// Dry run: would terminal `symbol` be accepted from this state stack? Works on a copy of `states`
    /// (bottom to top); only states are needed, no tokens.
    pub fn accepts(grammar: &Grammar, states: &[usize], symbol: usize) -> bool {
        let find = |state: usize, symbol: usize| {
            grammar.lalr_states[state].actions.iter().find(|a| a.entry == symbol).copied()
        };
        let mut stack = states.to_vec();
        for _ in 0..10_000 {
            // guards against cyclic (malformed) tables
            let Some(top) = stack.last().copied() else {
                return false;
            };
            let Some(action) = find(top, symbol) else {
                return false;
            };
            if action.kind != ActionKind::Reduce {
                return true; // shift or accept
            }
            let rule = &grammar.rules[action.target];
            let count = rule.symbols.len();
            if stack.len() <= count {
                return false;
            }
            stack.truncate(stack.len() - count);
            match find(stack[stack.len() - 1], rule.head) {
                Some(go) if matches!(go.kind, ActionKind::Shift | ActionKind::Goto) => stack.push(go.target),
                _ => return false,
            }
        }
        false
    }

    /// Number of entries on the parse stack.
    pub fn height(&self) -> usize {
        self.stack.len()
    }

    /// Dry run: would the terminal `symbol` be accepted if the stack were cut to `height` entries?
    /// Reductions are followed on a virtual stack; nothing is changed.
    pub fn accepts_at(&self, height: usize, symbol: usize) -> bool {
        let now = self.stack.len();
        let state_at = |i: usize| if i < now { self.stack[i].1 } else { self.state };
        let mut base = height;
        let mut extra: Vec<usize> = Vec::new();
        for _ in 0..10_000 {
            // guards against cyclic (malformed) tables
            let top = extra.last().copied().unwrap_or_else(|| state_at(base));
            let Some(action) = self.tables.lalr_action(top, symbol) else {
                return false;
            };
            if action.kind != ActionKind::Reduce {
                return true; // shift or accept
            }
            let rule = &self.grammar.rules[action.target];
            let mut pops = rule.symbols.len();
            while pops > 0 && !extra.is_empty() {
                extra.pop();
                pops -= 1;
            }
            if pops > base {
                return false;
            }
            base -= pops;
            let below = extra.last().copied().unwrap_or_else(|| state_at(base));
            match self.tables.lalr_action(below, rule.head) {
                Some(go) if matches!(go.kind, ActionKind::Shift | ActionKind::Goto) => extra.push(go.target),
                _ => return false,
            }
        }
        false
    }

    /// Pops the parse stack down to `height` entries (the discarded tokens are dropped).
    pub fn truncate(&mut self, height: usize) {
        if height < self.stack.len() {
            self.state = self.stack[height].1;
            self.stack.truncate(height);
        }
    }

    /// Pops the top entry, remembering its state when it lies below the lowest height reached so far.
    fn pop_journaled(&mut self) -> Option<(Token<'a>, usize)> {
        let height = self.stack.len();
        if height != 0 && height <= self.low {
            self.low = height - 1;
            self.journal.push(self.stack[height - 1].1);
        }
        self.stack.pop()
    }

    /// Current LALR state.
    pub fn state(&self) -> usize {
        self.state
    }

    /// Consumes the machine and returns the top of the parse stack.
    pub fn into_top(mut self) -> Option<Token<'a>> {
        self.stack.pop().map(|(token, _)| token)
    }

    fn find_action(&self, symbol: usize) -> Option<LalrAction> {
        self.tables.lalr_action(self.state, symbol)
    }

    /// Feeds one terminal; performs any number of reductions first.
    pub fn feed(&mut self, input: Token<'a>, tracer: &mut Tracer<'_>) -> Fed<'a> {
        let grammar = self.grammar;
        self.start_state = self.state;
        self.low = self.stack.len();
        self.journal.clear();
        loop {
            let Some(action) = self.find_action(input.symbol) else {
                tracer.emit(|| {
                    format!(
                        "LALR Syntax error: symbol {} not found in LALR table {}.",
                        input.symbol, self.state
                    )
                });
                return Fed::SyntaxError(input);
            };
            match action.kind {
                ActionKind::Accept => {
                    tracer.emit(|| format!("LALR Accept: Target={}", action.target));
                    return Fed::Accepted;
                }
                ActionKind::Shift | ActionKind::Goto => {
                    self.step(input, action, tracer);
                    return Fed::Consumed;
                }
                ActionKind::Reduce => {}
            }

            let rule = &grammar.rules[action.target];
            tracer.emit(|| {
                format!(
                    "LALR Reduce: Lalr={} TargetRule={}[{}] ==> {}",
                    self.state,
                    grammar.symbol_name(rule.head),
                    rule.head,
                    rule.description
                )
            });

            let trimmable = self.trim_reductions
                && rule.symbols.len() == 1
                && grammar.symbols[rule.symbols[0]].kind == SymbolKind::NonTerminal;
            if trimmable {
                tracer.emit(|| "LALR TrimReduction.".to_string());
                let Some((mut top, top_state)) = self.pop_journaled() else {
                    return Fed::SyntaxError(input);
                };
                self.state = top_state;
                top.symbol = rule.head;
                if !self.step_non_terminal(top, tracer) {
                    return Fed::SyntaxError(input);
                }
                continue;
            }

            let count = rule.symbols.len();
            let mut children = Vec::with_capacity(count);
            let (mut line, mut column, mut offset) = (input.line, input.column, input.offset);
            let (mut end_line, mut end_column, mut end_offset) = (input.line, input.column, input.offset);
            for index in (0..count).rev() {
                let Some((child, child_state)) = self.pop_journaled() else {
                    return Fed::SyntaxError(input);
                };
                tracer.emit(|| trace_pop(grammar, &child, rule.symbols[index], child_state));
                self.state = child_state;
                if index + 1 == count {
                    (end_line, end_column, end_offset) = (child.end_line, child.end_column, child.end_offset);
                }
                (line, column, offset) = (child.line, child.column, child.offset);
                children.push(child);
            }
            children.reverse();
            let reduction = Token {
                reduction_rule: Some(action.target),
                children,
                symbol: rule.head,
                data: None,
                line,
                column,
                offset,
                end_line,
                end_column,
                end_offset,
            };
            tracer.emit(|| {
                format!(
                    "Calling Lalr 1: Lalr={} Symbol={}[{}]",
                    self.state,
                    grammar.symbol_name(rule.head),
                    rule.head
                )
            });
            if !self.step_non_terminal(reduction, tracer) {
                return Fed::SyntaxError(input);
            }
            tracer.emit(|| {
                format!(
                    "Calling Lalr 2: Lalr={} Symbol={}[{}]",
                    self.state,
                    grammar.symbol_name(input.symbol),
                    input.symbol
                )
            });
        }
    }

    /// Executes a shift/goto and pushes the token with the previous state.
    fn step(&mut self, token: Token<'a>, action: LalrAction, tracer: &mut Tracer<'_>) {
        let previous = self.state;
        self.state = action.target;
        let label = if action.kind == ActionKind::Shift {
            "Shift"
        } else {
            "Goto"
        };
        tracer.emit(|| format!("LALR {label}: Lalr={}", self.state));
        self.stack.push((token, previous));
    }

    /// Looks up the goto of a reduced (non-terminal) token; `false` on corrupt tables.
    fn step_non_terminal(&mut self, token: Token<'a>, tracer: &mut Tracer<'_>) -> bool {
        match self.find_action(token.symbol) {
            Some(action) if matches!(action.kind, ActionKind::Shift | ActionKind::Goto) => {
                self.step(token, action, tracer);
                true
            }
            _ => false,
        }
    }
}

fn trace_pop(grammar: &Grammar, token: &Token<'_>, rule_symbol: usize, state: usize) -> String {
    let head = format!(
        "  + Symbol={}[{}] RuleSymbol={}[{}]",
        grammar.symbol_name(token.symbol),
        token.symbol,
        grammar.symbol_name(rule_symbol),
        rule_symbol
    );
    match token.data_text() {
        Some(value) => format!("{head} Value='{value}' Lalr={state}"),
        None => format!("{head} Lalr={state}"),
    }
}
