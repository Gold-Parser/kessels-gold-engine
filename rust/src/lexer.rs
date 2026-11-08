//! Lexer-only and chunked access to the tokenizer (comments and white space handled).
//! Added on top of the Kessels engine port; the layout is identical in every language port.
//! The parser itself reads its tokens through [`Lexer`], so both always agree.

use crate::enums::SymbolKind;
use crate::flat_tables::FlatTables;
use crate::grammar::Grammar;
use crate::text::Utf16Text;
use crate::token::Token;
use crate::tokenizer::DfaTokenizer;
use crate::trace::Tracer;

/// Outcome of the last `next_token` call.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum LexStatus {
    /// A terminal, or the EOF token once the input is complete.
    Ok,
    /// Chunked input: call `feed` or `finish`, then `next_token` again.
    NeedMore,
    /// The token is the unrecognised character.
    LexicalError,
    /// The tables produced a non-terminal (corrupt grammar).
    TokenError,
    /// End of input inside a block comment; the token is the innermost comment start.
    CommentError,
}

impl LexStatus {
    /// CamelCase name, e.g. `LexicalError`.
    pub fn display_name(self) -> &'static str {
        match self {
            LexStatus::Ok => "Ok",
            LexStatus::NeedMore => "NeedMore",
            LexStatus::LexicalError => "LexicalError",
            LexStatus::TokenError => "TokenError",
            LexStatus::CommentError => "CommentError",
        }
    }
}

/// An open block comment: its start token with an owned copy of the text (a chunk buffer may move on).
struct CommentStart {
    symbol: usize,
    begin: (usize, usize, usize),
    end: (usize, usize, usize),
    data: Vec<u16>,
}

enum Step<'b> {
    Token(Token<'b>),
    NeedMore,
    Fail(LexStatus, Token<'b>),
    CommentError(CommentStart),
}

/// The comment/white-space state machine shared by the whole-text and the chunked lexer.
#[derive(Default)]
struct Core {
    comments: Vec<CommentStart>,
    skipping_line: bool,
}

impl Core {
    fn step<'b>(
        &mut self,
        grammar: &Grammar,
        tokenizer: &mut DfaTokenizer<'_, 'b>,
        tracer: &mut Tracer<'_>,
    ) -> Step<'b> {
        loop {
            if self.skipping_line {
                if !tokenizer.skip_line_comment() {
                    return Step::NeedMore;
                }
                self.skipping_line = false;
            }
            let Some(token) = tokenizer.next_token() else {
                return Step::NeedMore;
            };
            let kind = grammar.symbols[token.symbol].kind;

            if !self.comments.is_empty() {
                match kind {
                    SymbolKind::CommentStart => self.comments.push(open_comment(&token)),
                    SymbolKind::CommentEnd => {
                        self.comments.pop();
                    }
                    SymbolKind::Eof => {
                        let start = self.comments.pop().expect("comment stack is not empty");
                        self.comments.clear();
                        return Step::CommentError(start);
                    }
                    _ => {}
                }
                continue;
            }

            match kind {
                SymbolKind::CommentStart => {
                    tracer.emit(|| "Parse: skipping comment.".to_string());
                    self.comments.push(open_comment(&token));
                }
                SymbolKind::CommentLine => self.skipping_line = true,
                SymbolKind::Error => return Step::Fail(LexStatus::LexicalError, token),
                SymbolKind::WhiteSpace => {}
                SymbolKind::NonTerminal => {
                    tracer.emit(|| {
                        format!(
                            "Error: tokenizer returned SYMBOLNONTERMINAL '{}'.",
                            token.data_text().unwrap_or_default()
                        )
                    });
                    return Step::Fail(LexStatus::TokenError, token);
                }
                _ => return Step::Token(token),
            }
        }
    }
}

fn open_comment(token: &Token<'_>) -> CommentStart {
    CommentStart {
        symbol: token.symbol,
        begin: (token.line, token.column, token.offset),
        end: (token.end_line, token.end_column, token.end_offset),
        data: token.data.map(<[u16]>::to_vec).unwrap_or_default(),
    }
}

/// Yields the significant terminals of a text: no tree, no LALR machine.
///
/// White space and comments (nested block comments and line comments) are skipped exactly like the parser
/// does. Tokens are zero-copy views of the text. After EOF the EOF token is returned again on every call. A
/// lexical error does not stop the lexer; it continues behind the character.
///
/// As an [`Iterator`] it yields the terminals up to (not including) EOF or the first error; afterwards
/// [`status`](Self::status) tells which of those happened, and iterating again continues.
pub struct Lexer<'g, 'a, 't> {
    grammar: &'g Grammar,
    input: &'a [u16],
    tokenizer: DfaTokenizer<'g, 'a>,
    core: Core,
    tracer: Tracer<'t>,
    status: LexStatus,
}

impl<'g, 'a> Lexer<'g, 'a, 'static> {
    pub fn new(tables: &'g FlatTables<'g>, text: &'a Utf16Text) -> Self {
        Lexer::with_tracer(tables, text, Tracer::disabled())
    }
}

impl<'g, 'a, 't> Lexer<'g, 'a, 't> {
    pub fn with_tracer(tables: &'g FlatTables<'g>, text: &'a Utf16Text, tracer: Tracer<'t>) -> Self {
        Self {
            grammar: tables.grammar(),
            input: text.units(),
            tokenizer: DfaTokenizer::new(tables, text),
            core: Core::default(),
            tracer,
            status: LexStatus::Ok,
        }
    }

    /// Outcome of the last [`next_token`](Self::next_token).
    pub fn status(&self) -> LexStatus {
        self.status
    }

    /// The trace sink, so a parser can share it with its machine.
    pub fn tracer(&mut self) -> &mut Tracer<'t> {
        &mut self.tracer
    }

    pub fn line(&self) -> usize {
        self.tokenizer.line()
    }

    pub fn column(&self) -> usize {
        self.tokenizer.column()
    }

    pub fn offset(&self) -> usize {
        self.tokenizer.offset()
    }

    /// The next significant token; on an error status it is the offending token.
    pub fn next_token(&mut self) -> Token<'a> {
        match self.core.step(self.grammar, &mut self.tokenizer, &mut self.tracer) {
            Step::Token(token) => {
                self.status = LexStatus::Ok;
                token
            }
            Step::Fail(status, token) => {
                self.status = status;
                token
            }
            Step::CommentError(start) => {
                self.status = LexStatus::CommentError;
                Token::terminal_span(
                    start.symbol,
                    Some(&self.input[start.begin.2..start.end.2]),
                    start.begin,
                    start.end,
                )
            }
            Step::NeedMore => unreachable!("a whole text is always complete"),
        }
    }
}

impl<'a> Iterator for Lexer<'_, 'a, '_> {
    type Item = Token<'a>;

    fn next(&mut self) -> Option<Token<'a>> {
        let token = self.next_token();
        let eof = self.grammar.symbols[token.symbol].kind == SymbolKind::Eof;
        (self.status == LexStatus::Ok && !eof).then_some(token)
    }
}

/// A lexer that receives its input in pieces: [`feed`](Self::feed) chunks, then [`finish`](Self::finish).
///
/// A token is only returned when it is certain that more input cannot change it, so the token stream
/// (symbols, text, line, column, offsets) is identical for every way of cutting the input. Tokens borrow the
/// lexer's buffer, so the borrow checker enforces that they stay valid only until the next `feed`.
pub struct StreamLexer<'g, 't> {
    tables: &'g FlatTables<'g>,
    buffer: Vec<u16>,
    pos: usize,
    /// Absolute offset of `buffer[0]`.
    base: usize,
    line: usize,
    column: usize,
    complete: bool,
    core: Core,
    tracer: Tracer<'t>,
    status: LexStatus,
    comment_data: Vec<u16>,
}

impl<'g> StreamLexer<'g, 'static> {
    pub fn new(tables: &'g FlatTables<'g>) -> Self {
        StreamLexer::with_tracer(tables, Tracer::disabled())
    }
}

impl<'g, 't> StreamLexer<'g, 't> {
    pub fn with_tracer(tables: &'g FlatTables<'g>, tracer: Tracer<'t>) -> Self {
        Self {
            tables,
            buffer: Vec::new(),
            pos: 0,
            base: 0,
            line: 1,
            column: 1,
            complete: false,
            core: Core::default(),
            tracer,
            status: LexStatus::NeedMore,
            comment_data: Vec::new(),
        }
    }

    /// Appends input. Chunks may split tokens and CR LF.
    pub fn feed(&mut self, chunk: &str) {
        let units: Vec<u16> = chunk.encode_utf16().collect();
        self.feed_units(&units);
    }

    /// Appends UTF-16 code units; a chunk may also split a surrogate pair.
    ///
    /// # Panics
    /// After [`finish`](Self::finish).
    pub fn feed_units(&mut self, chunk: &[u16]) {
        assert!(!self.complete, "feed() after finish()");
        self.buffer.drain(..self.pos);
        self.base += self.pos;
        self.pos = 0;
        self.buffer.extend_from_slice(chunk);
    }

    /// Declares the input complete.
    pub fn finish(&mut self) {
        self.complete = true;
    }

    /// Outcome of the last [`next_token`](Self::next_token).
    pub fn status(&self) -> LexStatus {
        self.status
    }

    pub fn tracer(&mut self) -> &mut Tracer<'t> {
        &mut self.tracer
    }

    pub fn line(&self) -> usize {
        self.line
    }

    pub fn column(&self) -> usize {
        self.column
    }

    /// Absolute index (UTF-16 units) of the next unit to read.
    pub fn offset(&self) -> usize {
        self.base + self.pos
    }

    /// The next significant token with its status, or `None` when more input is needed
    /// ([`status`](Self::status) is then [`LexStatus::NeedMore`]). The status is returned alongside the token
    /// because the token borrows the lexer until it is dropped.
    pub fn next_token(&mut self) -> Option<(LexStatus, Token<'_>)> {
        let grammar = self.tables.grammar();
        let mut tokenizer = DfaTokenizer::resume(
            self.tables,
            &self.buffer[self.pos..],
            self.line,
            self.column,
            self.base + self.pos,
            self.complete,
        );
        let step = self.core.step(grammar, &mut tokenizer, &mut self.tracer);
        self.pos += tokenizer.consumed();
        self.line = tokenizer.line();
        self.column = tokenizer.column();
        match step {
            Step::Token(token) => {
                self.status = LexStatus::Ok;
                Some((LexStatus::Ok, token))
            }
            Step::Fail(status, token) => {
                self.status = status;
                Some((status, token))
            }
            Step::CommentError(start) => {
                self.status = LexStatus::CommentError;
                self.comment_data = start.data;
                let token = Token::terminal_span(start.symbol, Some(&self.comment_data), start.begin, start.end);
                Some((LexStatus::CommentError, token))
            }
            Step::NeedMore => {
                self.status = LexStatus::NeedMore;
                None
            }
        }
    }
}
