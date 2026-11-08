//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

/// Output of the parser: a terminal (with data) or a reduction (with children).
///
/// `line`/`column` are 1-based and mark the first unit. `offset`/`end_offset` are UTF-16 code-unit indexes from
/// the start of the input (end exclusive); `end_line`/`end_column` is the position just after the last unit.
/// A reduction spans its first to its last child (an empty reduction sits at the lookahead).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Token<'a> {
    /// Index into `Grammar::rules`; `None` for terminals (C: -1).
    pub reduction_rule: Option<usize>,
    /// Reduced child tokens; empty for terminals.
    pub children: Vec<Token<'a>>,
    /// Index into `Grammar::symbols`.
    pub symbol: usize,
    /// Zero-copy view into the input text; `None` for reductions and EOF.
    pub data: Option<&'a [u16]>,
    /// 1-based line number.
    pub line: usize,
    /// 1-based column.
    pub column: usize,
    /// UTF-16 code-unit index of the first unit.
    pub offset: usize,
    /// Line of the position just after the last unit.
    pub end_line: usize,
    /// Column of the position just after the last unit.
    pub end_column: usize,
    /// UTF-16 code-unit index just after the last unit.
    pub end_offset: usize,
}

impl<'a> Token<'a> {
    /// A terminal without span information (the end position equals the start).
    pub fn terminal(symbol: usize, data: Option<&'a [u16]>, line: usize, column: usize) -> Self {
        Self::terminal_span(symbol, data, (line, column, 0), (line, column, 0))
    }

    /// A terminal with its span; both positions are `(line, column, offset)`.
    pub fn terminal_span(
        symbol: usize,
        data: Option<&'a [u16]>,
        start: (usize, usize, usize),
        end: (usize, usize, usize),
    ) -> Self {
        Self {
            reduction_rule: None,
            children: Vec::new(),
            symbol,
            data,
            line: start.0,
            column: start.1,
            offset: start.2,
            end_line: end.0,
            end_column: end.1,
            end_offset: end.2,
        }
    }

    pub fn is_reduction(&self) -> bool {
        self.reduction_rule.is_some()
    }

    /// Materialises the data view as a `String` (lossy for unpaired surrogates).
    pub fn data_text(&self) -> Option<String> {
        self.data.map(String::from_utf16_lossy)
    }
}

/// Frees the tree iteratively: the derived recursive drop would overflow the stack on very deep trees
/// (for example a left-recursive chain of hundreds of thousands of terms).
impl Drop for Token<'_> {
    fn drop(&mut self) {
        let mut pending = std::mem::take(&mut self.children);
        while let Some(mut child) = pending.pop() {
            pending.append(&mut child.children);
        }
    }
}
