//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

use std::io;
use std::path::Path;

use crate::flat_tables::FlatTables;
use crate::enums::{ParseStatus, SymbolKind};
use crate::grammar::Grammar;
use crate::lalr::{Fed, LalrMachine};
use crate::lexer::{LexStatus, Lexer};
use crate::text::Utf16Text;
use crate::token::Token;
use crate::trace::{ParseTrace, Tracer};

/// Per-call parser options.
pub struct ParseOptions<'t> {
    /// Eliminate reductions of a rule with a single non-terminal.
    pub trim_reductions: bool,
    /// Optional sink for the debug messages.
    pub trace: Option<&'t mut dyn ParseTrace>,
    /// Names of terminals to resynchronize on after a syntax error (error recovery, e.g. `[";", "}"]`); empty = stop
    /// at the first error. An unknown name (or a non-terminal) makes `parse` panic; check names first with
    /// [`Parser::check_sync_tokens`].
    pub sync_tokens: &'t [&'t str],
    /// With recovery: stop after this many errors (default 100).
    pub max_errors: usize,
}

impl Default for ParseOptions<'_> {
    fn default() -> Self {
        Self { trim_reductions: false, trace: None, sync_tokens: &[], max_errors: 100 }
    }
}

impl<'t> ParseOptions<'t> {
    pub fn with_trim_reductions(mut self, trim: bool) -> Self {
        self.trim_reductions = trim;
        self
    }

    pub fn with_trace(mut self, trace: &'t mut dyn ParseTrace) -> Self {
        self.trace = Some(trace);
        self
    }

    pub fn with_sync_tokens(mut self, names: &'t [&'t str]) -> Self {
        self.sync_tokens = names;
        self
    }

    pub fn with_max_errors(mut self, max_errors: usize) -> Self {
        self.max_errors = max_errors;
        self
    }
}

/// Result of a parse. `token` is the root on success, the offending token
/// (or innermost unclosed comment start) on error.
#[derive(Debug)]
pub struct ParseResult<'a> {
    pub status: ParseStatus,
    pub token: Option<Token<'a>>,
    /// LALR state at the time of a `SyntaxError`, otherwise `None` (C: -1).
    pub lalr_state: Option<usize>,
    /// For a `SyntaxError`: the LALR state stack, bottom to top, before the failing token caused any
    /// reduction (see `expected_symbols_exact`); empty otherwise.
    pub lalr_stack: Vec<usize>,
    /// Error recovery (`ParseOptions::sync_tokens`): every error found, in input order, each a `ParseResult` of its
    /// own (so `format_error` works on it); `status`/`token`/`lalr_state`/`lalr_stack` then describe the first one.
    /// Empty without recovery.
    pub errors: Vec<ParseResult<'a>>,
    /// The parse tree when the input was parsed to the end (also after recovered errors; it lacks the skipped
    /// input), otherwise `None`; `None` without recovery.
    pub tree: Option<Token<'a>>,
    /// Parsing stopped because `max_errors` was reached.
    pub truncated: bool,
}

impl<'a> ParseResult<'a> {
    pub fn is_accepted(&self) -> bool {
        self.status == ParseStatus::Accept
    }

    fn new(status: ParseStatus, token: Option<Token<'a>>) -> ParseResult<'a> {
        ParseResult {
            status,
            token,
            lalr_state: None,
            lalr_stack: Vec::new(),
            errors: Vec::new(),
            tree: None,
            truncated: false,
        }
    }

    /// The result of a recovering parse that found errors; the first error gives the status fields.
    fn recovered(errors: Vec<ParseResult<'a>>, tree: Option<Token<'a>>, truncated: bool) -> ParseResult<'a> {
        let first = &errors[0];
        ParseResult {
            status: first.status,
            token: first.token.clone(),
            lalr_state: first.lalr_state,
            lalr_stack: first.lalr_stack.clone(),
            errors,
            tree,
            truncated,
        }
    }
}

/// The driver loop (C: `Parse()`); stateless between calls.
pub struct Parser<'g> {
    grammar: &'g Grammar,
    tables: FlatTables<'g>,
}

impl<'g> Parser<'g> {
    pub fn new(grammar: &'g Grammar) -> Self {
        Self { grammar, tables: FlatTables::new(grammar) }
    }

    /// The grammar this parser was built with.
    pub fn grammar(&self) -> &'g Grammar {
        self.grammar
    }

    /// Checks that every name is a terminal of the grammar (usable in `ParseOptions::sync_tokens`).
    pub fn check_sync_tokens(&self, names: &[&str]) -> Result<(), String> {
        self.sync_flags(names).map(|_| ())
    }

    /// One flag per symbol: true for the synchronizing terminals. Err holds the first unknown name.
    fn sync_flags(&self, names: &[&str]) -> Result<Vec<bool>, String> {
        let mut flags = vec![false; self.grammar.symbols.len()];
        for name in names {
            match self.grammar.symbols.iter().position(|s| s.kind == SymbolKind::Terminal && s.name == *name) {
                Some(index) => flags[index] = true,
                None => return Err(format!("unknown synchronizing token: {name}")),
            }
        }
        Ok(flags)
    }

    /// Cuts the stack at the deepest entry that accepts `symbol`; false if no entry does.
    fn resync(machine: &mut LalrMachine<'_, '_>, symbol: usize) -> bool {
        let mut height = machine.height();
        loop {
            if machine.accepts_at(height, symbol) {
                machine.truncate(height);
                return true;
            }
            if height == 0 {
                return false;
            }
            height -= 1;
        }
    }

    /// Parses `text`; the result's tokens borrow from `text`.
    ///
    /// # Panics
    /// When `options.sync_tokens` names something that is not a terminal (see [`Parser::check_sync_tokens`]).
    pub fn parse<'a>(&self, text: &'a Utf16Text, options: ParseOptions<'_>) -> ParseResult<'a> {
        if text.is_empty() {
            return ParseResult::new(ParseStatus::Accept, None);
        }
        let grammar = self.grammar;
        let recover = !options.sync_tokens.is_empty();
        let sync = match self.sync_flags(options.sync_tokens) {
            Ok(flags) => flags,
            Err(message) => panic!("{message}"),
        };
        let max_errors = options.max_errors;
        let mut lexer = Lexer::with_tracer(&self.tables, text, Tracer::new(options.trace));
        let mut machine = LalrMachine::new(&self.tables, options.trim_reductions);
        let mut errors: Vec<ParseResult<'a>> = Vec::new();
        let mut pending: Option<Token<'a>> = None; // the offending token, looked at again after a syntax error
        let mut skipping = false; // after a syntax error: dropping tokens until a synchronizing token

        loop {
            let token = match pending.take() {
                Some(token) => token,
                None => {
                    let token = lexer.next_token();
                    let status = match lexer.status() {
                        LexStatus::LexicalError => ParseStatus::LexicalError,
                        LexStatus::TokenError => ParseStatus::TokenError,
                        LexStatus::CommentError => ParseStatus::CommentError,
                        _ => ParseStatus::Accept,
                    };
                    if status != ParseStatus::Accept {
                        let failure = ParseResult::new(status, Some(token));
                        if !recover || status == ParseStatus::TokenError {
                            if errors.is_empty() {
                                return failure;
                            }
                            errors.push(failure);
                            return ParseResult::recovered(errors, None, false);
                        }
                        errors.push(failure); // lexical and comment errors: report, drop the token, go on
                        if errors.len() >= max_errors {
                            return ParseResult::recovered(errors, None, true);
                        }
                        continue;
                    }
                    token
                }
            };
            let symbol = token.symbol;

            if skipping {
                // Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts.
                let at_end = grammar.symbols[symbol].kind == SymbolKind::Eof;
                if (!sync[symbol] && !at_end) || !Self::resync(&mut machine, symbol) {
                    if at_end {
                        return ParseResult::recovered(errors, None, false);
                    }
                    continue;
                }
                skipping = false;
            }
            let tracer = lexer.tracer();

            tracer.emit(|| {
                format!(
                    "Token Read: Lalr={} Symbol={}[{}] Value='{}'",
                    machine.state(),
                    grammar.symbol_name(symbol),
                    symbol,
                    token.data_text().unwrap_or_else(|| "(null)".to_string())
                )
            });
            match machine.feed(token, tracer) {
                Fed::Consumed => {}
                Fed::Accepted => {
                    let root = machine.into_top();
                    if !errors.is_empty() {
                        return ParseResult::recovered(errors, root, false);
                    }
                    let mut result = ParseResult::new(ParseStatus::Accept, root);
                    if recover {
                        result.tree = result.token.clone();
                    }
                    return result;
                }
                Fed::SyntaxError(offending) => {
                    let mut result = ParseResult::new(ParseStatus::SyntaxError, Some(offending.clone()));
                    result.lalr_state = Some(machine.state());
                    result.lalr_stack = machine.error_stack();
                    if !recover {
                        return result;
                    }
                    errors.push(result);
                    if errors.len() >= max_errors {
                        return ParseResult::recovered(errors, None, true);
                    }
                    skipping = true;
                    pending = Some(offending); // it may be the synchronizing token
                }
            }
        }
    }

    /// Encodes `text` and parses it; the borrowed result is handed to `consume`.
    pub fn parse_string_with<R>(
        &self,
        text: &str,
        options: ParseOptions<'_>,
        consume: impl for<'a> FnOnce(ParseResult<'a>) -> R,
    ) -> R {
        let text = Utf16Text::from_str(text);
        consume(self.parse(&text, options))
    }

    /// Reads and parses a file; the borrowed result is handed to `consume`.
    pub fn parse_file_with<R>(
        &self,
        path: impl AsRef<Path>,
        options: ParseOptions<'_>,
        consume: impl for<'a> FnOnce(ParseResult<'a>) -> R,
    ) -> io::Result<R> {
        let text = Utf16Text::from_file(path)?;
        Ok(consume(self.parse(&text, options)))
    }
}
