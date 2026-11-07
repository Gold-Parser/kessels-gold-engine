//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

/// Output of the parser: a terminal (with data) or a reduction (with children).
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
}

impl<'a> Token<'a> {
    pub fn terminal(symbol: usize, data: Option<&'a [u16]>, line: usize, column: usize) -> Self {
        Self {
            reduction_rule: None,
            children: Vec::new(),
            symbol,
            data,
            line,
            column,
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
