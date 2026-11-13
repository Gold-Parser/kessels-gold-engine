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

/// A position: `offset` is a UTF-16 code-unit index; `line` and `column` are 1-based.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Position {
    pub offset: usize,
    pub line: usize,
    pub column: usize,
}

/// Half-open range of the offending token.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Range {
    pub start: Position,
    pub end: Position,
}

/// The token that was found; `text` is `None` at the end of input.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Found {
    pub symbol: String,
    pub text: Option<String>,
}

/// A suggestion: `kind` is `did-you-mean`; `replacement` would replace the diagnostic's range.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Hint {
    pub kind: &'static str,
    pub message: String,
    pub replacement: String,
}

/// Structured error (see docs/DIAGNOSTICS.md): the data step of [`format_error`]. `range`, `found` and `label` are
/// `None` without a token; `expected` holds terminal names (EOF is "EOF") and is empty unless the error is a syntax
/// error. `code` is `syntax-error`, `lexical-error`, `tokenizer-error`, `comment-error` or `memory-error`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Diagnostic {
    pub severity: &'static str,
    pub code: &'static str,
    pub message: String,
    pub label: Option<String>,
    pub source: String,
    pub range: Option<Range>,
    pub found: Option<Found>,
    pub expected: Vec<String>,
    /// Suggestions such as "did you mean".
    pub hints: Vec<Hint>,
}

const MAX_SUGGEST_UNITS: usize = 64;

/// ASCII lower case, so that every language port compares the same way.
fn fold(unit: u16) -> u16 {
    if (65..=90).contains(&unit) {
        unit + 32
    } else {
        unit
    }
}

/// ASCII letters, digits and `_`, not starting with a digit.
fn word_like(units: &[u16]) -> bool {
    !units.is_empty()
        && !(48..=57).contains(&units[0])
        && units.iter().all(|&u| (65..=90).contains(&u) || (97..=122).contains(&u) || (48..=57).contains(&u) || u == 95)
}

/// Optimal-string-alignment (Damerau-Levenshtein) distance of two unit slices, ASCII case-insensitive: insertions,
/// deletions, substitutions and swaps of two neighbouring units each cost 1.
pub fn edit_distance(left: &[u16], right: &[u16]) -> usize {
    let a: Vec<u16> = left.iter().map(|&u| fold(u)).collect();
    let b: Vec<u16> = right.iter().map(|&u| fold(u)).collect();
    let mut previous2: Vec<usize> = vec![0; b.len() + 1];
    let mut previous: Vec<usize> = (0..=b.len()).collect();
    for i in 1..=a.len() {
        let mut row = vec![0usize; b.len() + 1];
        row[0] = i;
        for j in 1..=b.len() {
            let cost = usize::from(a[i - 1] != b[j - 1]);
            row[j] = (previous[j] + 1).min(row[j - 1] + 1).min(previous[j - 1] + cost);
            if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                row[j] = row[j].min(previous2[j - 2] + 1);
            }
        }
        previous2 = previous;
        previous = row;
    }
    previous[b.len()]
}

/// Does the grammar's DFA read exactly `units` as one token of `symbol`? True for a keyword spelled as its terminal's
/// name, false for a class such as `Number` whose name is not text it matches.
pub fn lexes_as(grammar: &Grammar, symbol: usize, units: &[u16]) -> bool {
    let mut state = grammar.initial_dfa_state;
    for &unit in units {
        match grammar.dfa_states[state].edges.iter().find(|e| e.character_set.contains(unit)) {
            Some(edge) => state = edge.target_state,
            None => return false,
        }
    }
    grammar.dfa_states[state].accept_symbol == Some(symbol)
}

/// The expected keyword closest to a misspelled word, or `None`. Candidates are the expected terminals whose name is
/// a word that the grammar's own DFA reads back as that terminal (so `then`, not `Number`); the found text must be a
/// word of 2 to 64 units that is not itself a keyword spelled correctly. The distance must not exceed
/// `max(1, max(found length, candidate length) / 3)`; the nearest wins, the first in index order on a tie.
pub fn did_you_mean(grammar: &Grammar, found_symbol: usize, found: &[u16], expected: &[usize]) -> Option<Hint> {
    if found.len() < 2 || found.len() > MAX_SUGGEST_UNITS || !word_like(found) {
        return None;
    }
    let own: Vec<u16> = grammar.symbols[found_symbol].name.encode_utf16().collect();
    if own == found {
        return None; // a keyword spelled correctly, just in the wrong place
    }
    let mut best: Option<(usize, &str)> = None;
    for &symbol in expected {
        let entry = &grammar.symbols[symbol];
        if entry.kind != SymbolKind::Terminal || symbol == found_symbol {
            continue;
        }
        let units: Vec<u16> = entry.name.encode_utf16().collect();
        if units.len() < 2 || !word_like(&units) || !lexes_as(grammar, symbol, &units) {
            continue;
        }
        let distance = edit_distance(found, &units);
        if (distance == 0 && units == found) || distance > 1.max(found.len().max(units.len()) / 3) {
            continue;
        }
        if best.map_or(true, |(d, _)| distance < d) {
            best = Some((distance, &entry.name));
        }
    }
    best.map(|(_, name)| Hint {
        kind: "did-you-mean",
        message: format!("did you mean `{name}`?"),
        replacement: name.to_string(),
    })
}

/// Data step of [`format_error`]: a [`Diagnostic`] for a failed parse, `None` when it was accepted. Needs no source text.
pub fn diagnose(grammar: &Grammar, result: &ParseResult<'_>, source_name: &str) -> Option<Diagnostic> {
    let status = result.status;
    if status == ParseStatus::Accept {
        return None;
    }
    if status == ParseStatus::MemoryError {
        return Some(Diagnostic {
            severity: "error",
            code: "memory-error",
            message: "out of memory".to_string(),
            label: None,
            source: source_name.to_string(),
            range: None,
            found: None,
            expected: Vec::new(),
            hints: Vec::new(),
        });
    }
    let token = result.token.as_ref();
    let data = token.and_then(|t| t.data);
    let shown = data.map(quote);
    let mut expected_names = Vec::new();
    let mut hints = Vec::new();
    let (code, message, label) = match status {
        ParseStatus::SyntaxError => {
            let found = shown.clone().unwrap_or_else(|| "end of input".to_string());
            let expected = if result.lalr_stack.is_empty() {
                result.lalr_state.map(|state| expected_symbols(grammar, state)).unwrap_or_default()
            } else {
                exact_expected_symbols(grammar, &result.lalr_stack)
            };
            let names: Vec<String> = expected.iter().map(|&s| symbol_name(grammar, s)).collect();
            expected_names = expected.iter().map(|&s| grammar.symbols[s].name.clone()).collect();
            if let (Some(token), Some(data)) = (token, data) {
                hints.extend(did_you_mean(grammar, token.symbol, data, &expected));
            }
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
            ("syntax-error", message, label)
        }
        ParseStatus::LexicalError => (
            "lexical-error",
            format!("unexpected character {}", shown.unwrap_or_else(|| "end of input".to_string())),
            "not recognised".to_string(),
        ),
        ParseStatus::TokenError => (
            "tokenizer-error",
            format!("invalid token {}", shown.unwrap_or_else(|| "end of input".to_string())),
            "invalid token".to_string(),
        ),
        _ => ("comment-error", "unterminated comment".to_string(), "comment starts here".to_string()),
    };
    let mut diagnostic = Diagnostic {
        severity: "error",
        code,
        message,
        label: None,
        source: source_name.to_string(),
        range: None,
        found: None,
        expected: expected_names,
        hints,
    };
    if let Some(token) = token {
        diagnostic.label = Some(label);
        diagnostic.range = Some(Range {
            start: Position { offset: token.offset, line: token.line, column: token.column },
            end: Position { offset: token.end_offset, line: token.end_line, column: token.end_column },
        });
        diagnostic.found = Some(Found {
            symbol: grammar.symbols[token.symbol].name.clone(),
            text: data.map(String::from_utf16_lossy),
        });
    }
    Some(diagnostic)
}

/// Every error of a parse: the recovered errors in input order, or the single error, or an empty list.
pub fn diagnose_all(grammar: &Grammar, result: &ParseResult<'_>, source_name: &str) -> Vec<Diagnostic> {
    if result.errors.is_empty() {
        return diagnose(grammar, result, source_name).into_iter().collect();
    }
    result.errors.iter().filter_map(|r| diagnose(grammar, r, source_name)).collect()
}

/// Render step: the compiler-style message of a diagnostic; `text` is the parsed input.
pub fn render_text(diagnostic: &Diagnostic, text: &Utf16Text) -> String {
    let head = format!("{}: {}", diagnostic.severity, diagnostic.message);
    let Some(range) = diagnostic.range else {
        return head;
    };
    let mut lines = vec![head];
    lines.extend(snippet(
        text,
        range.start.line,
        range.start.column,
        range.end.offset.saturating_sub(range.start.offset),
        diagnostic.label.as_deref().unwrap_or(""),
        &diagnostic.source,
    ));
    let pad = " ".repeat(range.start.line.to_string().len());
    for hint in &diagnostic.hints {
        lines.push(format!("{pad} = help: {}", hint.message));
    }
    lines.join("\n")
}

/// Multi-line message for a failed parse, `None` when it was accepted: `render_text(&diagnose(..)?, text)`.
pub fn format_error(grammar: &Grammar, result: &ParseResult<'_>, text: &Utf16Text, source_name: &str) -> Option<String> {
    diagnose(grammar, result, source_name).map(|d| render_text(&d, text))
}

// ---- JSON and LSP: one writer, so the output is byte-identical in every language ----

enum Json {
    Null,
    Int(usize),
    Str(String),
    Arr(Vec<Json>),
    Obj(Vec<(&'static str, Json)>),
}

fn escape(out: &mut String, text: &str) {
    out.push('"');
    for c in text.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\u{8}' => out.push_str("\\b"),
            '\t' => out.push_str("\\t"),
            '\n' => out.push_str("\\n"),
            '\u{c}' => out.push_str("\\f"),
            '\r' => out.push_str("\\r"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
}

fn dump(out: &mut String, value: &Json, pretty: bool, level: usize) {
    let (open, close, count) = match value {
        Json::Null => return out.push_str("null"),
        Json::Int(n) => return out.push_str(&n.to_string()),
        Json::Str(s) => return escape(out, s),
        Json::Arr(items) => ('[', ']', items.len()),
        Json::Obj(items) => ('{', '}', items.len()),
    };
    out.push(open);
    if count == 0 {
        out.push(close);
        return;
    }
    for i in 0..count {
        if i > 0 {
            out.push(',');
        }
        if pretty {
            out.push('\n');
            out.push_str(&"  ".repeat(level + 1));
        }
        match value {
            Json::Arr(items) => dump(out, &items[i], pretty, level + 1),
            Json::Obj(items) => {
                escape(out, items[i].0);
                out.push_str(if pretty { ": " } else { ":" });
                dump(out, &items[i].1, pretty, level + 1);
            }
            _ => {}
        }
    }
    if pretty {
        out.push('\n');
        out.push_str(&"  ".repeat(level));
    }
    out.push(close);
}

fn to_string(value: &Json, pretty: bool) -> String {
    let mut out = String::new();
    dump(&mut out, value, pretty, 0);
    out
}

fn position_json(p: &Position) -> Json {
    Json::Obj(vec![("offset", Json::Int(p.offset)), ("line", Json::Int(p.line)), ("column", Json::Int(p.column))])
}

fn opt_str(value: &Option<String>) -> Json {
    value.as_ref().map_or(Json::Null, |s| Json::Str(s.clone()))
}

fn found_json(found: &Option<Found>) -> Json {
    found.as_ref().map_or(Json::Null, |f| {
        Json::Obj(vec![("symbol", Json::Str(f.symbol.clone())), ("text", opt_str(&f.text))])
    })
}

fn expected_json(d: &Diagnostic) -> Json {
    Json::Arr(d.expected.iter().map(|n| Json::Str(n.clone())).collect())
}

fn hints_json(d: &Diagnostic) -> Json {
    Json::Arr(
        d.hints
            .iter()
            .map(|h| {
                Json::Obj(vec![
                    ("kind", Json::Str(h.kind.to_string())),
                    ("message", Json::Str(h.message.clone())),
                    ("replacement", Json::Str(h.replacement.clone())),
                ])
            })
            .collect(),
    )
}

fn json_object(d: &Diagnostic) -> Json {
    let range = d.range.as_ref().map_or(Json::Null, |r| {
        Json::Obj(vec![("start", position_json(&r.start)), ("end", position_json(&r.end))])
    });
    Json::Obj(vec![
        ("severity", Json::Str(d.severity.to_string())),
        ("code", Json::Str(d.code.to_string())),
        ("message", Json::Str(d.message.clone())),
        ("label", opt_str(&d.label)),
        ("source", Json::Str(d.source.clone())),
        ("range", range),
        ("found", found_json(&d.found)),
        ("expected", expected_json(d)),
        ("hints", hints_json(d)),
    ])
}

fn lsp_object(d: &Diagnostic, tool: &str) -> Json {
    let lsp_position = |line: usize, column: usize| {
        Json::Obj(vec![("line", Json::Int(line)), ("character", Json::Int(column))])
    };
    let (start, end) = match &d.range {
        None => (lsp_position(0, 0), lsp_position(0, 0)),
        Some(r) => (
            lsp_position(r.start.line.saturating_sub(1), r.start.column.saturating_sub(1)),
            lsp_position(r.end.line.saturating_sub(1), r.end.column.saturating_sub(1)),
        ),
    };
    Json::Obj(vec![
        ("range", Json::Obj(vec![("start", start), ("end", end)])),
        ("severity", Json::Int(1)),
        ("code", Json::Str(d.code.to_string())),
        ("source", Json::Str(tool.to_string())),
        ("message", Json::Str(d.message.clone())),
        (
            "data",
            Json::Obj(vec![
                ("file", Json::Str(d.source.clone())),
                ("label", opt_str(&d.label)),
                ("found", found_json(&d.found)),
                ("expected", expected_json(d)),
                ("hints", hints_json(d)),
            ]),
        ),
    ])
}

/// One diagnostic as a JSON object: `severity code message label source range found expected`.
pub fn render_json(diagnostic: &Diagnostic, pretty: bool) -> String {
    to_string(&json_object(diagnostic), pretty)
}

/// A JSON array of [`render_json`] objects (`[]` for none).
pub fn render_json_list(diagnostics: &[Diagnostic], pretty: bool) -> String {
    to_string(&Json::Arr(diagnostics.iter().map(json_object).collect()), pretty)
}

/// One diagnostic as a Language Server Protocol `Diagnostic` object (0-based range, severity 1 = Error); `tool` is
/// the `source` (conventionally `"kessels-gold"`).
pub fn render_lsp(diagnostic: &Diagnostic, pretty: bool, tool: &str) -> String {
    to_string(&lsp_object(diagnostic, tool), pretty)
}

/// The `diagnostics` array of `textDocument/publishDiagnostics`.
pub fn render_lsp_list(diagnostics: &[Diagnostic], pretty: bool, tool: &str) -> String {
    to_string(&Json::Arr(diagnostics.iter().map(|d| lsp_object(d, tool)).collect()), pretty)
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
