//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

use crate::flat_tables::FlatTables;
use crate::grammar::{EOF_SYMBOL, ERROR_SYMBOL};
use crate::text::Utf16Text;
use crate::token::Token;

const CR: u16 = b'\r' as u16;
const LF: u16 = b'\n' as u16;

/// Longest-match DFA scanner (C: `RetrieveToken()` / `ReadString()`).
pub struct DfaTokenizer<'g, 'a> {
    tables: &'g FlatTables<'g>,
    input: &'a [u16],
    pos: usize,
    line: usize,
    column: usize,
    /// Absolute offset of `input[0]`.
    base: usize,
    /// False while more input may follow (chunked input).
    complete: bool,
}

impl<'g, 'a> DfaTokenizer<'g, 'a> {
    pub fn new(tables: &'g FlatTables<'g>, text: &'a Utf16Text) -> Self {
        Self::resume(tables, text.units(), 1, 1, 0, true)
    }

    /// Continues a chunked input: `line`, `column` and `offset` give the position of `input[0]`. With
    /// `complete == false` more input may follow, so a token touching the end of `input` is not decided yet and
    /// [`next_token`](Self::next_token) returns `None`.
    pub fn resume(
        tables: &'g FlatTables<'g>,
        input: &'a [u16],
        line: usize,
        column: usize,
        offset: usize,
        complete: bool,
    ) -> Self {
        Self { tables, input, pos: 0, line, column, base: offset, complete }
    }

    /// Absolute index (UTF-16 units) of the next unit to read.
    pub fn offset(&self) -> usize {
        self.base + self.pos
    }

    /// Number of units of `input` consumed so far.
    pub fn consumed(&self) -> usize {
        self.pos
    }

    /// Declares that no more input follows.
    pub fn set_complete(&mut self) {
        self.complete = true;
    }

    /// The units that have not been consumed yet (a zero-copy view).
    pub fn remaining(&self) -> &'a [u16] {
        &self.input[self.pos..]
    }

    pub fn line(&self) -> usize {
        self.line
    }

    pub fn column(&self) -> usize {
        self.column
    }

    /// Scans the next token; EOF yields symbol 0 without data, unknown input
    /// yields the error symbol with one code unit. Returns `None` when a chunked input must grow before the
    /// token can be decided.
    pub fn next_token(&mut self) -> Option<Token<'a>> {
        let input = self.input;
        if self.pos >= input.len() {
            if !self.complete {
                return None;
            }
            let here = (self.line, self.column, self.offset());
            return Some(Token::terminal_span(EOF_SYMBOL, None, here, here));
        }
        let tables = self.tables;
        let mut dfa = tables.grammar().initial_dfa_state;
        let mut length = 0;
        let mut accepted: Option<(usize, usize)> = None;
        while self.pos + length < input.len() {
            if let Some(symbol) = tables.dfa_accept(dfa) {
                accepted = Some((symbol, length));
            }
            match tables.dfa_next(dfa, input[self.pos + length]) {
                Some(next) => {
                    dfa = next;
                    length += 1;
                }
                None => break,
            }
        }
        if !self.complete && self.pos + length >= input.len() {
            return None; // the match might still grow
        }
        if let Some(symbol) = tables.dfa_accept(dfa) {
            return Some(self.read(symbol, length));
        }
        if let Some((symbol, accepted_length)) = accepted {
            return Some(self.read(symbol, accepted_length));
        }
        Some(self.read(ERROR_SYMBOL, 1))
    }

    /// Skips the rest of the current line including its line break. Returns `false` when a chunked input ended
    /// before the line break (or right after a CR that might be followed by an LF); the units seen so far are
    /// consumed and the call is repeated after more input arrived.
    pub fn skip_line_comment(&mut self) -> bool {
        let input = self.input;
        while self.pos < input.len() && input[self.pos] != CR && input[self.pos] != LF {
            self.pos += 1;
        }
        if !self.complete
            && (self.pos >= input.len() || (input[self.pos] == CR && self.pos + 1 >= input.len()))
        {
            return false;
        }
        if self.pos < input.len() && input[self.pos] == CR {
            self.pos += 1;
        }
        if self.pos < input.len() && input[self.pos] == LF {
            self.pos += 1;
        }
        self.line += 1;
        self.column = 1;
        true
    }

    /// Consumes `count` code units, tracking line and column, and returns them as a terminal.
    fn read(&mut self, symbol: usize, count: usize) -> Token<'a> {
        let input = self.input;
        let start = self.pos;
        let begin = (self.line, self.column, self.base + start);
        for _ in 0..count {
            let unit = input[self.pos];
            if unit == CR && self.pos + 1 < input.len() && input[self.pos + 1] != LF {
                self.line += 1;
                self.column = 0;
            }
            if unit == LF {
                self.line += 1;
                self.column = 0;
            }
            self.pos += 1;
            self.column += 1;
        }
        Token::terminal_span(
            symbol,
            Some(&input[start..self.pos]),
            begin,
            (self.line, self.column, self.base + self.pos),
        )
    }
}
