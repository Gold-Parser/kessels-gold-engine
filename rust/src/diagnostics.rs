//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
//! Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).
//! Added on top of the engine port; the layout is identical in every language port.

use std::collections::BTreeSet;

use crate::enums::{ActionKind, ParseStatus, SymbolKind};
use crate::grammar::Grammar;
use crate::lalr::LalrMachine;
use crate::parser::ParseResult;
use crate::text::Utf16Text;

const CR: u16 = 0x0D;
const LF: u16 = 0x0A;
const TAB: u16 = 0x09;
const MAX_FOUND_UNITS: usize = 40;
const MAX_LISTED: usize = 6;

/// Terminals the LALR state accepts, ascending by index with EOF last.
pub fn expected_symbols(grammar: &Grammar, lalr_state: usize) -> Vec<usize> {
    let Some(state) = grammar.lalr_states.get(lalr_state) else {
        return Vec::new();
    };
    let mut terminals = BTreeSet::new();
    let mut eof = BTreeSet::new();
    for action in state.actions.iter().filter(|a| a.kind != ActionKind::Goto) {
        match grammar.symbols[action.entry].kind {
            SymbolKind::Terminal => {
                terminals.insert(action.entry);
            }
            SymbolKind::Eof => {
                eof.insert(action.entry);
            }
            _ => {}
        }
    }
    terminals.into_iter().chain(eof).collect()
}

/// Terminals that really are acceptable next, ascending by index with EOF last. Each terminal is dry-run on
/// a copy of the state stack as it was before the failing token triggered its reductions, so LALR lookahead
/// merging cannot add or hide entries.
pub fn exact_expected_symbols(grammar: &Grammar, lalr_stack: &[usize]) -> Vec<usize> {
    if lalr_stack.is_empty() || lalr_stack.iter().any(|&s| s >= grammar.lalr_states.len()) {
        return Vec::new();
    }
    let of_kind = |kind: SymbolKind| (0..grammar.symbols.len()).filter(move |&i| grammar.symbols[i].kind == kind);
    of_kind(SymbolKind::Terminal)
        .chain(of_kind(SymbolKind::Eof))
        .filter(|&s| LalrMachine::accepts(grammar, lalr_stack, s))
        .collect()
}

/// All errors of a parse with error recovery (`ParseOptions::sync_tokens`): one `format_error` block per error,
/// separated by blank lines, then `N error(s) found` (plus a note when `max_errors` stopped the parse). Without
/// recovered errors this is `format_error` of the result, so it is safe to call on any result.
pub fn format_errors(grammar: &Grammar, result: &ParseResult<'_>, text: &Utf16Text, source_name: &str) -> Option<String> {
    if result.errors.is_empty() {
        return format_error(grammar, result, text, source_name);
    }
    let blocks: Vec<String> = result
        .errors
        .iter()
        .filter_map(|error| format_error(grammar, error, text, source_name))
        .collect();
    let count = blocks.len();
    let mut summary = format!("{count} {} found", if count == 1 { "error" } else { "errors" });
    if result.truncated {
        summary.push_str(&format!(" (stopped after {count}: too many errors)"));
    }
    Some(format!("{}\n\n{summary}", blocks.join("\n\n")))
}

/// Multi-line message for a failed parse, `None` when the parse was accepted.
pub fn format_error(grammar: &Grammar, result: &ParseResult<'_>, text: &Utf16Text, source_name: &str) -> Option<String> {
    let status = result.status;
    if status == ParseStatus::Accept {
        return None;
    }
    if status == ParseStatus::MemoryError {
        return Some("error: out of memory".to_string());
    }
    let token = result.token.as_ref();
    let data = token.and_then(|t| t.data);
    let shown = data.map(quote);
    let (message, label) = match status {
        ParseStatus::SyntaxError => {
            let found = shown.clone().unwrap_or_else(|| "end of input".to_string());
            let expected = if result.lalr_stack.is_empty() {
                result.lalr_state.map(|state| expected_symbols(grammar, state)).unwrap_or_default()
            } else {
                exact_expected_symbols(grammar, &result.lalr_stack)
            };
            let names: Vec<String> = expected
                .into_iter()
                .map(|s| symbol_name(grammar, s))
                .collect();
            let message = if names.is_empty() {
                format!("unexpected {found}")
            } else {
                format!("expected {}, found {found}", list(&names))
            };
            let label = if names.len() == 1 {
                format!("expected {} here", names[0])
            } else if shown.is_some() {
                "unexpected token".to_string()
            } else {
                "unexpected end of input".to_string()
            };
            (message, label)
        }
        ParseStatus::LexicalError => (
            format!("unexpected character {}", shown.unwrap_or_else(|| "end of input".to_string())),
            "not recognised".to_string(),
        ),
        ParseStatus::TokenError => (
            format!("invalid token {}", shown.unwrap_or_else(|| "end of input".to_string())),
            "invalid token".to_string(),
        ),
        _ => ("unterminated comment".to_string(), "comment starts here".to_string()),
    };
    let Some(token) = token else {
        return Some(format!("error: {message}"));
    };
    let mut lines = vec![format!("error: {message}")];
    lines.extend(snippet(text, token.line, token.column, data.map_or(0, <[u16]>::len), &label, source_name));
    Some(lines.join("\n"))
}

fn symbol_name(grammar: &Grammar, symbol: usize) -> String {
    let entry = &grammar.symbols[symbol];
    if entry.kind == SymbolKind::Eof {
        "end of input".to_string()
    } else {
        format!("`{}`", entry.name)
    }
}

fn list(names: &[String]) -> String {
    match names.len() {
        1 => names[0].clone(),
        n if n <= MAX_LISTED => format!("{} or {}", names[..n - 1].join(", "), names[n - 1]),
        n => format!("one of {} or {} more", names[..MAX_LISTED].join(", "), n - MAX_LISTED),
    }
}

fn quote(data: &[u16]) -> String {
    let mut body = String::new();
    for &unit in data.iter().take(MAX_FOUND_UNITS) {
        if (32..=126).contains(&unit) {
            body.push(char::from(unit as u8));
        } else {
            body.push_str(&format!("[{unit:04X}]"));
        }
    }
    format!("`{body}{}`", if data.len() > MAX_FOUND_UNITS { "..." } else { "" })
}

/// `(start, end)` of the 1-based line; the end excludes the line break.
fn line_bounds(units: &[u16], line: usize) -> (usize, usize) {
    let (mut start, mut current) = (0, 1);
    let mut index = 0;
    while current < line && index < units.len() {
        let unit = units[index];
        if unit == LF || (unit == CR && index + 1 < units.len() && units[index + 1] != LF) {
            current += 1;
            start = index + 1;
        }
        index += 1;
    }
    let end = units[start..].iter().position(|&u| u == LF || u == CR).map_or(units.len(), |p| start + p);
    (start, end)
}

fn width(units: &[u16], index: usize, start: usize) -> usize {
    let unit = units[index];
    if unit == TAB {
        4
    } else if (0xDC00..=0xDFFF).contains(&unit) && index > start && (0xD800..=0xDBFF).contains(&units[index - 1]) {
        0
    } else {
        1
    }
}

fn display(units: &[u16], start: usize, end: usize) -> String {
    let mut shown: Vec<u16> = Vec::with_capacity(end - start);
    for &unit in &units[start..end] {
        if unit == TAB {
            shown.extend_from_slice(&[0x20; 4]);
        } else {
            shown.push(if unit < 32 || unit == 127 { 0x3F } else { unit });
        }
    }
    String::from_utf16_lossy(&shown)
}

fn numbered(number: usize, gutter: usize, row: &str) -> String {
    let suffix = if row.is_empty() { String::new() } else { format!(" {row}") };
    format!("{number:>gutter$} |{suffix}")
}

fn snippet(text: &Utf16Text, line: usize, column: usize, length: usize, label: &str, source_name: &str) -> Vec<String> {
    let units = text.units();
    let (start, end) = line_bounds(units, line);
    let first = (start + column.saturating_sub(1)).clamp(start, end);
    let last = (first + length).clamp(first, end);
    let offset: usize = (start..first).map(|i| width(units, i, start)).sum();
    let span = (first..last).map(|i| width(units, i, start)).sum::<usize>().max(1);
    let gutter = line.to_string().len();
    let pad = " ".repeat(gutter);

    let mut lines = vec![format!("{pad}--> {source_name}:{line}:{column}"), format!("{pad} |")];
    if line > 1 {
        let (previous_start, previous_end) = line_bounds(units, line - 1);
        lines.push(numbered(line - 1, gutter, &display(units, previous_start, previous_end)));
    }
    lines.push(numbered(line, gutter, &display(units, start, end)));
    lines.push(format!("{pad} | {}{} {label}", " ".repeat(offset), "^".repeat(span)));
    lines
}
