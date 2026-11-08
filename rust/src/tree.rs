//! Tree utilities: walking, visiting, searching, text extraction and S-expressions.
//!
//! An add-on: nothing in the engine core uses it (`gold_engine::tree`). Every function is iterative, so very
//! deep trees (long left-recursive chains) are safe. Identical in design in every language port; see docs/TREE.md.

use crate::grammar::Grammar;
use crate::token::Token;

/// Iterator returned by [`walk`].
pub struct Walk<'t, 'a> {
    stack: Vec<&'t Token<'a>>,
}

impl<'t, 'a> Iterator for Walk<'t, 'a> {
    type Item = &'t Token<'a>;

    fn next(&mut self) -> Option<&'t Token<'a>> {
        let token = self.stack.pop()?;
        self.stack.extend(token.children.iter().rev());
        Some(token)
    }
}

/// Every token of the tree, parents before children, children in order (pre-order).
pub fn walk<'t, 'a>(root: &'t Token<'a>) -> Walk<'t, 'a> {
    Walk { stack: vec![root] }
}

/// Depth-first visit with callbacks. `enter` runs before the children; returning `false` skips them (`leave`
/// still runs). `leave` runs after the children. Pass `|_| true` / `|_| {}` for "nothing".
pub fn visit<'a>(root: &Token<'a>, mut enter: impl FnMut(&Token<'a>) -> bool, mut leave: impl FnMut(&Token<'a>)) {
    let mut stack: Vec<(&Token<'a>, bool)> = vec![(root, false)];
    while let Some((token, leaving)) = stack.pop() {
        if leaving {
            leave(token);
            continue;
        }
        let descend = enter(token);
        stack.push((token, true));
        if descend {
            stack.extend(token.children.iter().rev().map(|child| (child, false)));
        }
    }
}

/// The terminals of the tree in source order.
pub fn terminals<'t, 'a>(root: &'t Token<'a>) -> impl Iterator<Item = &'t Token<'a>> {
    walk(root).filter(|token| !token.is_reduction())
}

/// The texts of all terminals concatenated (no separators).
pub fn text(root: &Token<'_>) -> String {
    terminals(root).filter_map(Token::data_text).collect()
}

/// Name of the token's symbol (for a reduction: the rule's nonterminal).
pub fn symbol_name<'g>(grammar: &'g Grammar, token: &Token<'_>) -> &'g str {
    grammar.symbol_name(token.symbol)
}

/// All tokens (pre-order) for which the predicate is true.
pub fn find_all<'t, 'a>(root: &'t Token<'a>, mut predicate: impl FnMut(&Token<'a>) -> bool) -> Vec<&'t Token<'a>> {
    walk(root).filter(|token| predicate(token)).collect()
}

/// The first token (pre-order) for which the predicate is true.
pub fn find_first<'t, 'a>(root: &'t Token<'a>, mut predicate: impl FnMut(&Token<'a>) -> bool) -> Option<&'t Token<'a>> {
    walk(root).find(|token| predicate(token))
}

/// The direct children whose symbol is called `name`.
pub fn children_named<'t, 'a>(grammar: &Grammar, token: &'t Token<'a>, name: &str) -> Vec<&'t Token<'a>> {
    token.children.iter().filter(|child| symbol_name(grammar, child) == name).collect()
}

/// The first direct child whose symbol is called `name`.
pub fn child_named<'t, 'a>(grammar: &Grammar, token: &'t Token<'a>, name: &str) -> Option<&'t Token<'a>> {
    token.children.iter().find(|child| symbol_name(grammar, child) == name)
}

/// An open reduction while writing an S-expression.
struct Frame<'t, 'a> {
    token: &'t Token<'a>,
    next: usize,
    indent: usize,
    /// Children on their own lines.
    block: bool,
}

/// The tree as an S-expression. A reduction is `(Name child ...)` with spaces in the name written as `_`; a
/// terminal is its text. Text is written bare when it is non-empty and made of the characters `!`..`~` except
/// `( ) " ; \`; otherwise it is double-quoted with `\"`, `\\`, `\n`, `\r` and `\t` escapes.
///
/// `pretty` puts every child of a reduction that has a reduction child on its own line, indented two spaces per
/// level; a reduction whose children are all terminals stays on one line.
pub fn to_sexp(grammar: &Grammar, root: &Token<'_>, pretty: bool) -> String {
    fn open<'t, 'a>(
        grammar: &Grammar,
        out: &mut String,
        stack: &mut Vec<Frame<'t, 'a>>,
        token: &'t Token<'a>,
        indent: usize,
        newline: bool,
        pretty: bool,
    ) {
        let block = pretty && token.children.iter().any(Token::is_reduction);
        if newline {
            out.push('\n');
            out.push_str(&"  ".repeat(indent));
        }
        out.push('(');
        out.push_str(&atom(&symbol_name(grammar, token).replace(' ', "_")));
        stack.push(Frame { token, next: 0, indent, block });
    }

    let mut out = String::new();
    let mut stack: Vec<Frame<'_, '_>> = Vec::new();
    if root.is_reduction() {
        open(grammar, &mut out, &mut stack, root, 0, false, pretty);
    } else {
        out.push_str(&atom(&root.data_text().unwrap_or_default()));
    }
    while let Some(frame) = stack.last_mut() {
        if frame.next >= frame.token.children.len() {
            out.push(')');
            stack.pop();
            continue;
        }
        let child = &frame.token.children[frame.next];
        frame.next += 1;
        let (indent, block) = (frame.indent, frame.block);
        if child.is_reduction() {
            if !block {
                out.push(' ');
            }
            open(grammar, &mut out, &mut stack, child, indent + 1, block, pretty);
        } else if block {
            out.push('\n');
            out.push_str(&"  ".repeat(indent + 1));
            out.push_str(&atom(&child.data_text().unwrap_or_default()));
        } else {
            out.push(' ');
            out.push_str(&atom(&child.data_text().unwrap_or_default()));
        }
    }
    out
}

/// `value` as an S-expression atom: bare when safe, otherwise quoted and escaped (see [`to_sexp`]).
pub fn atom(value: &str) -> String {
    let bare = !value.is_empty() && value.chars().all(|c| ('!'..='~').contains(&c) && !"()\";\\".contains(c));
    if bare {
        return value.to_string();
    }
    let escaped = value.replace('\\', "\\\\").replace('"', "\\\"").replace('\n', "\\n").replace('\r', "\\r").replace('\t', "\\t");
    format!("\"{escaped}\"")
}
