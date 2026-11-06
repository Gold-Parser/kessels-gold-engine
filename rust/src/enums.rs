//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
//! Enumerations with the same numeric values as the C `#define`s.

/// `SYMBOL*` defines of the C engine.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum SymbolKind {
    NonTerminal = 0,
    Terminal = 1,
    WhiteSpace = 2,
    Eof = 3,
    CommentStart = 4,
    CommentEnd = 5,
    CommentLine = 6,
    Error = 7,
}

impl SymbolKind {
    /// Converts the numeric GOLD symbol kind (as written by the `.pgt` grammar template).
    ///
    /// # Panics
    /// Panics when `code` is not a GOLD symbol kind (0..=7); generated tables never do that.
    pub const fn from_code(code: u8) -> Self {
        match code {
            0 => Self::NonTerminal,
            1 => Self::Terminal,
            2 => Self::WhiteSpace,
            3 => Self::Eof,
            4 => Self::CommentStart,
            5 => Self::CommentEnd,
            6 => Self::CommentLine,
            7 => Self::Error,
            _ => panic!("invalid GOLD symbol kind"),
        }
    }
}

/// `ACTION*` defines of the C engine.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum ActionKind {
    Shift = 1,
    Reduce = 2,
    Goto = 3,
    Accept = 4,
}

impl ActionKind {
    /// Converts the numeric GOLD action (1 shift, 2 reduce, 3 goto, 4 accept).
    ///
    /// # Panics
    /// Panics when `code` is not a GOLD action; generated tables never do that.
    pub const fn from_code(code: u8) -> Self {
        match code {
            1 => Self::Shift,
            2 => Self::Reduce,
            3 => Self::Goto,
            4 => Self::Accept,
            _ => panic!("invalid GOLD action"),
        }
    }
}

/// `PARSE*` return values of the C `Parse()` function.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum ParseStatus {
    Accept = 0,
    LexicalError = 1,
    TokenError = 2,
    SyntaxError = 3,
    CommentError = 4,
    /// Kept for numeric parity; never produced by this port.
    MemoryError = 5,
}
