//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

use crate::enums::{ActionKind, SymbolKind};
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
    trim_reductions: bool,
    state: usize,
    /// `(token, state before the token was shifted)`.
    stack: Vec<(Token<'a>, usize)>,
}

impl<'g, 'a> LalrMachine<'g, 'a> {
    pub fn new(grammar: &'g Grammar, trim_reductions: bool) -> Self {
        Self {
            grammar,
            trim_reductions,
            state: grammar.initial_lalr_state,
            stack: Vec::new(),
        }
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
        self.grammar.lalr_states[self.state]
            .actions
            .iter()
            .find(|a| a.entry == symbol)
            .copied()
    }

    /// Feeds one terminal; performs any number of reductions first.
    pub fn feed(&mut self, input: Token<'a>, tracer: &mut Tracer<'_>) -> Fed<'a> {
        let grammar = self.grammar;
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
                let Some((mut top, top_state)) = self.stack.pop() else {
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
            let (mut line, mut column) = (input.line, input.column);
            for index in (0..count).rev() {
                let Some((child, child_state)) = self.stack.pop() else {
                    return Fed::SyntaxError(input);
                };
                tracer.emit(|| trace_pop(grammar, &child, rule.symbols[index], child_state));
                self.state = child_state;
                line = child.line;
                column = child.column;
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
