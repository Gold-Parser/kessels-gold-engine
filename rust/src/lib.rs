//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
//!
//! A table driven GOLD parser engine: a DFA tokenizer plus an LALR(1) state
//! machine. All text is handled as UTF-16 code units. Tokens borrow their data
//! from the [`Utf16Text`] they were parsed from (zero-copy).
//!
//! ```
//! # use gold_engine::*;
//! # fn demo(grammar: &Grammar) {
//! let text = Utf16Text::from_str("1 + 2");
//! let result = Parser::new(grammar).parse(&text, ParseOptions::default());
//! assert!(result.is_accepted());
//! # }
//! ```

mod charset;
mod diagnostics;
mod enums;
mod flat_tables;
mod grammar;
mod lalr;
mod lexer;
mod parser;
mod text;
mod token;
mod tokenizer;
mod trace;
pub mod tree;

pub use charset::CharSet;
pub use diagnostics::{
    diagnose, diagnose_all, did_you_mean, edit_distance, exact_expected_symbols, expected_symbols, format_error, format_errors, lexes_as, render_json,
    render_json_list, render_lsp, render_lsp_list, render_text, Diagnostic, Found, Hint, Position, Range,
};
pub use enums::{ActionKind, ParseStatus, SymbolKind};
pub use flat_tables::FlatTables;
pub use grammar::{
    DfaEdge, DfaState, Grammar, LalrAction, LalrState, Rule, Symbol, EOF_SYMBOL, ERROR_SYMBOL,
};
pub use lalr::{Fed, LalrMachine};
pub use lexer::{LexStatus, Lexer, StreamLexer};
pub use parser::{ParseOptions, ParseResult, Parser};
pub use text::Utf16Text;
pub use token::Token;
pub use tokenizer::DfaTokenizer;
pub use trace::{ConsoleTrace, ParseTrace, Tracer};
