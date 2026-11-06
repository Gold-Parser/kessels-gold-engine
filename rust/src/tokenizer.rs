//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

use crate::grammar::{Grammar, EOF_SYMBOL, ERROR_SYMBOL};
use crate::text::Utf16Text;

const CR: u16 = b'\r' as u16;
const LF: u16 = b'\n' as u16;

/// Longest-match DFA scanner (C: `RetrieveToken()` / `ReadString()`).
pub struct DfaTokenizer<'g, 'a> {
    grammar: &'g Grammar,
    input: &'a [u16],
    pos: usize,
    line: usize,
    column: usize,
}

impl<'g, 'a> DfaTokenizer<'g, 'a> {
    pub fn new(grammar: &'g Grammar, text: &'a Utf16Text) -> Self {
        Self {
            grammar,
            input: text.units(),
            pos: 0,
            line: 1,
            column: 1,
        }
    }

    pub fn line(&self) -> usize {
        self.line
    }

    pub fn column(&self) -> usize {
        self.column
    }

    /// Scans the next symbol; EOF yields symbol 0 without data, unknown input
    /// yields the error symbol with one code unit.
    pub fn next_token(&mut self) -> (usize, Option<&'a [u16]>) {
        let input = self.input;
        if self.pos >= input.len() {
            return (EOF_SYMBOL, None);
        }
        let states = &self.grammar.dfa_states;
        let mut dfa = self.grammar.initial_dfa_state;
        let mut length = 0;
        let mut accepted: Option<(usize, usize)> = None;
        while self.pos + length < input.len() {
            let state = &states[dfa];
            if let Some(symbol) = state.accept_symbol {
                accepted = Some((symbol, length));
            }
            let unit = input[self.pos + length];
            match state.edges.iter().find(|e| e.character_set.contains(unit)) {
                Some(edge) => {
                    dfa = edge.target_state;
                    length += 1;
                }
                None => break,
            }
        }
        if let Some(symbol) = states[dfa].accept_symbol {
            return (symbol, Some(self.read(length)));
        }
        if let Some((symbol, accepted_length)) = accepted {
            return (symbol, Some(self.read(accepted_length)));
        }
        (ERROR_SYMBOL, Some(self.read(1)))
    }

    /// Skips the rest of the current line including its line break.
    pub fn skip_line_comment(&mut self) {
        let input = self.input;
        while self.pos < input.len() && input[self.pos] != CR && input[self.pos] != LF {
            self.pos += 1;
        }
        if self.pos < input.len() && input[self.pos] == CR {
            self.pos += 1;
        }
        if self.pos < input.len() && input[self.pos] == LF {
            self.pos += 1;
        }
        self.line += 1;
        self.column = 1;
    }

    /// Consumes `count` code units, tracking line and column, and returns them.
    fn read(&mut self, count: usize) -> &'a [u16] {
        let input = self.input;
        let start = self.pos;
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
        &input[start..self.pos]
    }
}
