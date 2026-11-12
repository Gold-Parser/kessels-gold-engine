// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
// Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).
// Added on top of the engine port; the layout is identical in every language port.
import { ActionKind, ParseStatus, SymbolKind } from './enums.js';
import { LalrMachine } from './LalrMachine.js';

const CR = 0x0d;
const LF = 0x0a;
const TAB = 0x09;
const MAX_FOUND_UNITS = 40;
const MAX_LISTED = 6;

/**
 * Terminals the LALR state accepts, ascending by index with EOF last.
 * @param {import('./Grammar.js').Grammar} grammar
 * @param {number} lalrState
 * @returns {number[]}
 */
export function expectedSymbols(grammar, lalrState) {
  if (lalrState < 0 || lalrState >= grammar.lalrStates.length) return [];
  const terminals = new Set();
  const eof = new Set();
  for (const action of grammar.lalrStates[lalrState].actions) {
    if (action.kind === ActionKind.Goto) continue;
    const kind = grammar.symbols[action.entry].kind;
    if (kind === SymbolKind.Terminal) terminals.add(action.entry);
    else if (kind === SymbolKind.Eof) eof.add(action.entry);
  }
  const ascending = (a, b) => a - b;
  return [...[...terminals].sort(ascending), ...[...eof].sort(ascending)];
}

/**
 * Terminals that really are acceptable next, ascending by index with EOF last. Each terminal is dry-run on
 * a copy of the state stack as it was before the failing token triggered its reductions, so LALR lookahead
 * merging cannot add or hide entries.
 * @param {import('./Grammar.js').Grammar} grammar
 * @param {readonly number[]} lalrStack
 * @returns {number[]}
 */
export function exactExpectedSymbols(grammar, lalrStack) {
  if (lalrStack.length === 0 || lalrStack.some((s) => s < 0 || s >= grammar.lalrStates.length)) return [];
  const terminals = [];
  const eof = [];
  grammar.symbols.forEach((symbol, index) => {
    if (symbol.kind === SymbolKind.Terminal) terminals.push(index);
    else if (symbol.kind === SymbolKind.Eof) eof.push(index);
  });
  return [...terminals, ...eof].filter((s) => LalrMachine.accepts(grammar, lalrStack, s));
}

/**
 * @typedef {{offset: number, line: number, column: number}} Position UTF-16 offset; 1-based line and column
 * @typedef {{start: Position, end: Position}} Range
 * @typedef {{symbol: string, text: string | null}} Found text is null at the end of input
 * @typedef {object} Diagnostic
 * @property {'error'} severity
 * @property {string} code syntax-error | lexical-error | tokenizer-error | comment-error | memory-error
 * @property {string} message
 * @property {string | null} label
 * @property {string} source
 * @property {Range | null} range
 * @property {Found | null} found
 * @property {string[]} expected terminal names (EOF is "EOF"); empty unless a syntax error
 */

/** UTF-16 units as a string with lone surrogates replaced by U+FFFD. */
function unitsToString(units) {
  let out = '';
  for (let i = 0; i < units.length; i++) {
    const u = units[i];
    if (u >= 0xd800 && u <= 0xdbff && i + 1 < units.length && units[i + 1] >= 0xdc00 && units[i + 1] <= 0xdfff) {
      out += String.fromCharCode(u, units[++i]);
    } else {
      out += u >= 0xd800 && u <= 0xdfff ? '\ufffd' : String.fromCharCode(u);
    }
  }
  return out;
}

/**
 * Data step of formatError: a Diagnostic for a failed parse, null when it was accepted. Needs no source text.
 * @param {import('./Grammar.js').Grammar} grammar
 * @param {import('./ParseResult.js').ParseResult} result
 * @param {string} [sourceName]
 * @returns {Diagnostic | null}
 */
export function diagnose(grammar, result, sourceName = '<input>') {
  const { status, token } = result;
  if (status === ParseStatus.Accept) return null;
  if (status === ParseStatus.MemoryError) {
    return { severity: 'error', code: 'memory-error', message: 'out of memory', label: null, source: sourceName,
      range: null, found: null, expected: [] };
  }
  const data = token?.data ?? null;
  const shown = data !== null ? quote(data) : null;
  let message;
  let label;
  let code;
  let expectedNames = [];
  if (status === ParseStatus.SyntaxError) {
    const found = shown ?? 'end of input';
    const expected = result.lalrStack.length > 0
      ? exactExpectedSymbols(grammar, result.lalrStack)
      : expectedSymbols(grammar, result.lalrState);
    const names = expected.map((s) => symbolName(grammar, s));
    expectedNames = expected.map((s) => grammar.symbols[s].name);
    message = names.length === 0 ? `unexpected ${found}` : `expected ${list(names)}, found ${found}`;
    label = names.length === 1 ? `expected ${names[0]} here` : shown !== null ? 'unexpected token' : 'unexpected end of input';
    code = 'syntax-error';
  } else if (status === ParseStatus.LexicalError) {
    [message, label, code] = [`unexpected character ${shown ?? 'end of input'}`, 'not recognised', 'lexical-error'];
  } else if (status === ParseStatus.TokenError) {
    [message, label, code] = [`invalid token ${shown ?? 'end of input'}`, 'invalid token', 'tokenizer-error'];
  } else {
    [message, label, code] = ['unterminated comment', 'comment starts here', 'comment-error'];
  }
  if (token === null || token === undefined) {
    return { severity: 'error', code, message, label: null, source: sourceName, range: null, found: null, expected: expectedNames };
  }
  return {
    severity: 'error', code, message, label, source: sourceName,
    range: {
      start: { offset: token.offset, line: token.line, column: token.column },
      end: { offset: token.endOffset, line: token.endLine, column: token.endColumn },
    },
    found: { symbol: grammar.symbols[token.symbol].name, text: data === null ? null : unitsToString(data) },
    expected: expectedNames,
  };
}

/**
 * Every error of a parse: the recovered errors in input order, or the single error, or [] for an accepted parse.
 * @returns {Diagnostic[]}
 */
export function diagnoseAll(grammar, result, sourceName = '<input>') {
  const results = result.errors.length > 0 ? result.errors : [result];
  return results.map((r) => diagnose(grammar, r, sourceName)).filter((d) => d !== null);
}

/**
 * Render step: the compiler-style message of a diagnostic; `text` is the parsed Utf16Text.
 * @param {Diagnostic} diagnostic
 * @param {import('./Utf16Text.js').Utf16Text} text
 * @returns {string}
 */
export function renderText(diagnostic, text) {
  const head = `${diagnostic.severity}: ${diagnostic.message}`;
  const where = diagnostic.range;
  if (where === null) return head;
  const length = where.end.offset - where.start.offset;
  return [head, ...snippet(text, where.start.line, where.start.column, length, diagnostic.label ?? '', diagnostic.source)].join('\n');
}

/**
 * Multi-line message for a failed parse, null when the parse was accepted: renderText(diagnose(...), text).
 * @param {import('./Grammar.js').Grammar} grammar
 * @param {import('./ParseResult.js').ParseResult} result
 * @param {import('./Utf16Text.js').Utf16Text} text
 * @param {string} [sourceName]
 * @returns {string | null}
 */
export function formatError(grammar, result, text, sourceName = '<input>') {
  const diagnostic = diagnose(grammar, result, sourceName);
  return diagnostic === null ? null : renderText(diagnostic, text);
}

// ---- JSON and LSP: one writer, so the output is byte-identical in every language ----

function escape(text) {
  let out = '"';
  for (const c of text) {
    const code = c.codePointAt(0);
    if (c === '"') out += '\\"';
    else if (c === '\\') out += '\\\\';
    else if (code === 8) out += '\\b';
    else if (code === 9) out += '\\t';
    else if (code === 10) out += '\\n';
    else if (code === 12) out += '\\f';
    else if (code === 13) out += '\\r';
    else if (code < 0x20) out += `\\u${code.toString(16).padStart(4, '0')}`;
    else out += c;
  }
  return `${out}"`;
}

/** Values: null, number, string, array, plain object (insertion-ordered). */
function dump(value, pretty, level = 0) {
  if (value === null || value === undefined) return 'null';
  if (typeof value === 'number') return String(value);
  if (typeof value === 'string') return escape(value);
  const isList = Array.isArray(value);
  const entries = isList ? value : Object.entries(value);
  if (entries.length === 0) return isList ? '[]' : '{}';
  const items = isList
    ? entries.map((v) => dump(v, pretty, level + 1))
    : entries.map(([k, v]) => `${escape(k)}:${pretty ? ' ' : ''}${dump(v, pretty, level + 1)}`);
  const [open, close] = isList ? ['[', ']'] : ['{', '}'];
  if (!pretty) return `${open}${items.join(',')}${close}`;
  const inner = '  '.repeat(level + 1);
  return `${open}\n${items.map((i) => inner + i).join(',\n')}\n${'  '.repeat(level)}${close}`;
}

const positionObject = (p) => ({ offset: p.offset, line: p.line, column: p.column });
const foundObject = (f) => (f === null ? null : { symbol: f.symbol, text: f.text });

function jsonObject(d) {
  const range = d.range === null ? null : { start: positionObject(d.range.start), end: positionObject(d.range.end) };
  return { severity: d.severity, code: d.code, message: d.message, label: d.label, source: d.source,
    range, found: foundObject(d.found), expected: [...d.expected] };
}

function lspObject(d, tool) {
  let start;
  let end;
  if (d.range === null) {
    start = { line: 0, character: 0 };
    end = { line: 0, character: 0 };
  } else {
    start = { line: d.range.start.line - 1, character: d.range.start.column - 1 };
    end = { line: d.range.end.line - 1, character: d.range.end.column - 1 };
  }
  return { range: { start, end }, severity: 1, code: d.code, source: tool, message: d.message,
    data: { file: d.source, label: d.label, found: foundObject(d.found), expected: [...d.expected] } };
}

/** One diagnostic as a JSON object: severity code message label source range found expected. */
export function renderJson(diagnostic, pretty = false) {
  return dump(jsonObject(diagnostic), pretty);
}

/** A JSON array of renderJson objects (`[]` for none). */
export function renderJsonList(diagnostics, pretty = false) {
  return dump(diagnostics.map(jsonObject), pretty);
}

/** One diagnostic as a Language Server Protocol Diagnostic object (0-based range, severity 1 = Error). */
export function renderLsp(diagnostic, pretty = false, tool = 'kessels-gold') {
  return dump(lspObject(diagnostic, tool), pretty);
}

/** The `diagnostics` array of textDocument/publishDiagnostics. */
export function renderLspList(diagnostics, pretty = false, tool = 'kessels-gold') {
  return dump(diagnostics.map((d) => lspObject(d, tool)), pretty);
}

/**
 * All errors of a parse with error recovery (Parser option syncTokens): one formatError block per error, separated by
 * blank lines, then `N error(s) found` (plus a note when maxErrors stopped the parse). Without recovered errors this
 * is formatError of the result, so it is safe to call on any result.
 * @param {import('./Grammar.js').Grammar} grammar
 * @param {import('./ParseResult.js').ParseResult} result
 * @param {import('./Utf16Text.js').Utf16Text} text
 * @param {string} [sourceName]
 * @returns {string | null}
 */
export function formatErrors(grammar, result, text, sourceName = '<input>') {
  if (result.errors.length === 0) return formatError(grammar, result, text, sourceName);
  const blocks = result.errors.map((error) => formatError(grammar, error, text, sourceName));
  const count = blocks.length;
  let summary = `${count} error${count !== 1 ? 's' : ''} found`;
  if (result.truncated) summary += ` (stopped after ${count}: too many errors)`;
  return `${blocks.join('\n\n')}\n\n${summary}`;
}

function symbolName(grammar, symbol) {
  const entry = grammar.symbols[symbol];
  return entry.kind === SymbolKind.Eof ? 'end of input' : `\`${entry.name}\``;
}

function list(names) {
  if (names.length === 1) return names[0];
  if (names.length <= MAX_LISTED) return `${names.slice(0, -1).join(', ')} or ${names[names.length - 1]}`;
  return `one of ${names.slice(0, MAX_LISTED).join(', ')} or ${names.length - MAX_LISTED} more`;
}

function quote(data) {
  let body = '';
  for (let i = 0; i < Math.min(data.length, MAX_FOUND_UNITS); i++) {
    const unit = data[i];
    body += unit >= 32 && unit <= 126 ? String.fromCharCode(unit) : `[${unit.toString(16).toUpperCase().padStart(4, '0')}]`;
  }
  return `\`${body}${data.length > MAX_FOUND_UNITS ? '...' : ''}\``;
}

/** [start, end) of the 1-based line; the end excludes the line break. */
function lineBounds(text, line) {
  const length = text.length;
  let start = 0;
  let current = 1;
  for (let index = 0; current < line && index < length; index++) {
    const unit = text.at(index);
    if (unit === LF || (unit === CR && index + 1 < length && text.at(index + 1) !== LF)) {
      current++;
      start = index + 1;
    }
  }
  let end = start;
  while (end < length && text.at(end) !== LF && text.at(end) !== CR) end++;
  return [start, end];
}

function width(text, index, start) {
  const unit = text.at(index);
  if (unit === TAB) return 4;
  if (unit >= 0xdc00 && unit <= 0xdfff && index > start) {
    const previous = text.at(index - 1);
    if (previous >= 0xd800 && previous <= 0xdbff) return 0;
  }
  return 1;
}

function display(text, start, end) {
  const shown = [];
  for (let i = start; i < end; i++) {
    const unit = text.at(i);
    if (unit === TAB) shown.push(0x20, 0x20, 0x20, 0x20);
    else shown.push(unit < 32 || unit === 127 ? 0x3f : unit);
  }
  let out = '';
  for (let i = 0; i < shown.length; i += 4096) out += String.fromCharCode(...shown.slice(i, i + 4096)); // chunked: spread has an argument limit
  return out;
}

function snippet(text, line, column, length, label, sourceName) {
  const [start, end] = lineBounds(text, line);
  const first = Math.max(start, Math.min(start + column - 1, end));
  const last = Math.max(first, Math.min(first + length, end));
  let offset = 0;
  for (let i = start; i < first; i++) offset += width(text, i, start);
  let span = 0;
  for (let i = first; i < last; i++) span += width(text, i, start);
  span = Math.max(1, span);
  const gutter = String(line).length;
  const pad = ' '.repeat(gutter);
  const numbered = (number, row) => `${String(number).padStart(gutter)} |${row === '' ? '' : ` ${row}`}`;
  const lines = [`${pad}--> ${sourceName}:${line}:${column}`, `${pad} |`];
  if (line > 1) lines.push(numbered(line - 1, display(text, ...lineBounds(text, line - 1))));
  lines.push(numbered(line, display(text, start, end)));
  lines.push(`${pad} | ${' '.repeat(offset)}${'^'.repeat(span)} ${label}`);
  return lines;
}
