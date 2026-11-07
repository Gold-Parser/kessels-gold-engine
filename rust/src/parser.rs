//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

use std::io;
use std::path::Path;

use crate::flat_tables::FlatTables;
use crate::enums::{ParseStatus, SymbolKind};
use crate::grammar::Grammar;
use crate::lalr::{Fed, LalrMachine};
use crate::text::Utf16Text;
use crate::token::Token;
use crate::tokenizer::DfaTokenizer;
use crate::trace::{ParseTrace, Tracer};

/// Per-call parser options.
#[derive(Default)]
pub struct ParseOptions<'t> {
    /// Eliminate reductions of a rule with a single non-terminal.
    pub trim_reductions: bool,
    /// Optional sink for the debug messages.
    pub trace: Option<&'t mut dyn ParseTrace>,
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
}

impl ParseResult<'_> {
    pub fn is_accepted(&self) -> bool {
        self.status == ParseStatus::Accept
    }

    fn new<'a>(status: ParseStatus, token: Option<Token<'a>>) -> ParseResult<'a> {
        ParseResult {
            status,
            token,
            lalr_state: None,
            lalr_stack: Vec::new(),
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

    /// Parses `text`; the result's tokens borrow from `text`.
    pub fn parse<'a>(&self, text: &'a Utf16Text, options: ParseOptions<'_>) -> ParseResult<'a> {
        if text.is_empty() {
            return ParseResult::new(ParseStatus::Accept, None);
        }
        let grammar = self.grammar;
        let mut tracer = Tracer::new(options.trace);
        let mut tokenizer = DfaTokenizer::new(&self.tables, text);
        let mut machine = LalrMachine::new(&self.tables, options.trim_reductions);
        let mut comment_starts: Vec<Token<'a>> = Vec::new();

        loop {
            let (line, column) = (tokenizer.line(), tokenizer.column());
            let (symbol, data) = tokenizer.next_token();
            let token = Token::terminal(symbol, data, line, column);
            let kind = grammar.symbols[symbol].kind;

            if !comment_starts.is_empty() {
                match kind {
                    SymbolKind::CommentStart => comment_starts.push(token),
                    SymbolKind::CommentEnd => {
                        comment_starts.pop();
                    }
                    SymbolKind::Eof => {
                        return ParseResult::new(ParseStatus::CommentError, comment_starts.pop());
                    }
                    _ => {}
                }
                continue;
            }

            match kind {
                SymbolKind::CommentStart => {
                    tracer.emit(|| "Parse: skipping comment.".to_string());
                    comment_starts.push(token);
                    continue;
                }
                SymbolKind::CommentLine => {
                    tokenizer.skip_line_comment();
                    continue;
                }
                SymbolKind::Error => {
                    return ParseResult::new(ParseStatus::LexicalError, Some(token));
                }
                SymbolKind::WhiteSpace => continue,
                SymbolKind::NonTerminal => {
                    tracer.emit(|| {
                        format!(
                            "Error: tokenizer returned SYMBOLNONTERMINAL '{}'.",
                            token.data_text().unwrap_or_default()
                        )
                    });
                    return ParseResult::new(ParseStatus::TokenError, Some(token));
                }
                _ => {}
            }

            tracer.emit(|| {
                format!(
                    "Token Read: Lalr={} Symbol={}[{}] Value='{}'",
                    machine.state(),
                    grammar.symbol_name(symbol),
                    symbol,
                    token.data_text().unwrap_or_else(|| "(null)".to_string())
                )
            });
            match machine.feed(token, &mut tracer) {
                Fed::Consumed => {}
                Fed::Accepted => {
                    return ParseResult::new(ParseStatus::Accept, machine.into_top());
                }
                Fed::SyntaxError(offending) => {
                    let mut result = ParseResult::new(ParseStatus::SyntaxError, Some(offending));
                    result.lalr_state = Some(machine.state());
                    result.lalr_stack = machine.error_stack();
                    return result;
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
