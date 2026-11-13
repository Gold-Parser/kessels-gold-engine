// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
// Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).
// Added on top of the engine port; the layout is identical in every language port.
import { ActionKind, ParseStatus, SymbolKind } from './enums.js';
import type { Grammar } from './Grammar.js';
import { LalrMachine } from './LalrMachine.js';
import type { ParseResult } from './ParseResult.js';
import type { Utf16Text } from './Utf16Text.js';

const CR = 0x0d;
const LF = 0x0a;
const TAB = 0x09;
const MAX_FOUND_UNITS = 40;
const MAX_LISTED = 6;

/** Terminals the LALR state accepts, ascending by index with EOF last. */
export function expectedSymbols(grammar: Grammar, lalrState: number): number[] {
  if (lalrState < 0 || lalrState >= grammar.lalrStates.length) return [];
  const terminals = new Set<number>();
  const eof = new Set<number>();
  for (const action of grammar.lalrStates[lalrState].actions) {
    if (action.kind === ActionKind.Goto) continue;
    const kind = grammar.symbols[action.entry].kind;
    if (kind === SymbolKind.Terminal) terminals.add(action.entry);
    else if (kind === SymbolKind.Eof) eof.add(action.entry);
  }
  const ascending = (a: number, b: number): number => a - b;
  return [...[...terminals].sort(ascending), ...[...eof].sort(ascending)];
}

/**
 * Terminals that really are acceptable next, ascending by index with EOF last. Each terminal is dry-run on
 * a copy of the state stack as it was before the failing token triggered its reductions, so LALR lookahead
 * merging cannot add or hide entries.
 */
export function exactExpectedSymbols(grammar: Grammar, lalrStack: readonly number[]): number[] {
  if (lalrStack.length === 0 || lalrStack.some((s) => s < 0 || s >= grammar.lalrStates.length)) return [];
  const terminals: number[] = [];
  const eof: number[] = [];
  grammar.symbols.forEach((symbol, index) => {
    if (symbol.kind === SymbolKind.Terminal) terminals.push(index);
    else if (symbol.kind === SymbolKind.Eof) eof.push(index);
  });
  return [...terminals, ...eof].filter((s) => LalrMachine.accepts(grammar, lalrStack, s));
}

/**
 * All errors of a parse with error recovery (ParserOptions.syncTokens): one formatError block per error, separated by
 * blank lines, then "N error(s) found" (plus a note when maxErrors stopped the parse). Without recovered errors this
 * is formatError of the result, so it is safe to call on any result.
 */
export function formatErrors(grammar: Grammar, result: ParseResult, text: Utf16Text, sourceName = '<input>'): string | null {
  if (result.errors.length === 0) return formatError(grammar, result, text, sourceName);
  const blocks = result.errors.map((error) => formatError(grammar, error, text, sourceName) as string);
  const count = blocks.length;
  let summary = `${count} ${count === 1 ? 'error' : 'errors'} found`;
  if (result.truncated) summary += ` (stopped after ${count}: too many errors)`;
  return `${blocks.join('\n\n')}\n\n${summary}`;
}

/** A line/column position; offset is a UTF-16 code-unit index, line and column are 1-based. */
export interface Position {
  readonly offset: number;
  readonly line: number;
  readonly column: number;
}

/** Half-open range of the offending token. */
export interface Range {
  readonly start: Position;
  readonly end: Position;
}

/** The token that was found; text is null at the end of input. */
export interface Found {
  readonly symbol: string;
  readonly text: string | null;
}

/** A suggestion attached to a diagnostic; `replacement` would replace the diagnostic's range. */
export interface Hint {
  readonly kind: 'did-you-mean';
  readonly message: string;
  readonly replacement: string;
}

/**
 * Structured error. range, found and label are null without a token; expected holds terminal names (EOF is "EOF")
 * and is empty unless the error is a syntax error.
 */
export interface Diagnostic {
  readonly severity: 'error';
  readonly code: 'syntax-error' | 'lexical-error' | 'tokenizer-error' | 'comment-error' | 'memory-error';
  readonly message: string;
  readonly label: string | null;
  readonly source: string;
  readonly range: Range | null;
  readonly found: Found | null;
  readonly expected: readonly string[];
  /** Suggestions such as "did you mean". */
  readonly hints: readonly Hint[];
}

const MAX_SUGGEST_UNITS = 64;

/** ASCII lower case, so that every language port compares the same way. */
const fold = (unit: number): number => (unit >= 65 && unit <= 90 ? unit + 32 : unit);

/** ASCII letters, digits and _, not starting with a digit. */
function wordLike(units: readonly number[]): boolean {
  return units.length > 0 && !(units[0] >= 48 && units[0] <= 57)
    && units.every((u) => (u >= 65 && u <= 90) || (u >= 97 && u <= 122) || (u >= 48 && u <= 57) || u === 95);
}

/**
 * Optimal-string-alignment (Damerau-Levenshtein) distance of two unit sequences, ASCII case-insensitive: insertions,
 * deletions, substitutions and swaps of two neighbouring units each cost 1.
 */
export function editDistance(left: ArrayLike<number>, right: ArrayLike<number>): number {
  const a = Array.from(left, fold);
  const b = Array.from(right, fold);
  let previous2: number[] = [];
  let previous = Array.from({ length: b.length + 1 }, (_, j) => j);
  for (let i = 1; i <= a.length; i++) {
    const row = [i];
    for (let j = 1; j <= b.length; j++) {
      const cost = a[i - 1] === b[j - 1] ? 0 : 1;
      row[j] = Math.min(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + cost);
      if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) row[j] = Math.min(row[j], previous2[j - 2] + 1);
    }
    previous2 = previous;
    previous = row;
  }
  return previous[b.length];
}

/**
 * Does the grammar's DFA read exactly `units` as one token of `symbol`? True for a keyword spelled as its terminal's
 * name, false for a class such as Number whose name is not text it matches.
 */
export function lexesAs(grammar: Grammar, symbol: number, units: readonly number[]): boolean {
  let state = grammar.initialDfaState;
  for (const unit of units) {
    const edge = grammar.dfaStates[state].edges.find((e) => e.characterSet.contains(unit));
    if (edge === undefined) return false;
    state = edge.targetState;
  }
  return grammar.dfaStates[state].acceptSymbol === symbol;
}

/**
 * The expected keyword closest to a misspelled word, or null. Candidates are the expected terminals whose name is a
 * word that the grammar's own DFA reads back as that terminal (so `then`, not `Number`); the found text must be a word
 * of 2 to 64 units that is not itself a keyword spelled correctly. The distance must not exceed
 * max(1, max(found length, candidate length) / 3); the nearest wins, the first in index order on a tie.
 */
export function didYouMean(grammar: Grammar, foundSymbol: number, found: ArrayLike<number>, expected: readonly number[]): Hint | null {
  const word = Array.from(found);
  if (word.length < 2 || word.length > MAX_SUGGEST_UNITS || !wordLike(word)) return null;
  const own = grammar.symbols[foundSymbol].name;
  if (own.length === word.length && word.every((u, i) => own.charCodeAt(i) === u)) return null; // right keyword, wrong place
  let best: [number, string] | null = null;
  for (const symbol of expected) {
    const entry = grammar.symbols[symbol];
    if (entry.kind !== SymbolKind.Terminal || symbol === foundSymbol) continue;
    const units = Array.from(entry.name, (c) => c.charCodeAt(0));
    if (units.length < 2 || units.some((u) => u > 127) || !wordLike(units) || !lexesAs(grammar, symbol, units)) continue;
    const distance = editDistance(word, units);
    const same = units.length === word.length && units.every((u, i) => u === word[i]);
    if ((distance === 0 && same) || distance > Math.max(1, Math.floor(Math.max(word.length, units.length) / 3))) continue;
    if (best === null || distance < best[0]) best = [distance, entry.name];
  }
  return best === null ? null : { kind: 'did-you-mean', message: `did you mean \`${best[1]}\`?`, replacement: best[1] };
}

/** UTF-16 units as a string with lone surrogates replaced by U+FFFD. */
function unitsToString(units: Uint16Array): string {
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

/** Data step of formatError: a Diagnostic for a failed parse, null when it was accepted. Needs no source text. */
export function diagnose(grammar: Grammar, result: ParseResult, sourceName = '<input>'): Diagnostic | null {
  const { status, token } = result;
  if (status === ParseStatus.Accept) return null;
  if (status === ParseStatus.MemoryError) {
    return { severity: 'error', code: 'memory-error', message: 'out of memory', label: null, source: sourceName,
      range: null, found: null, expected: [], hints: [] };
  }
  const data = token?.data ?? null;
  const shown = data !== null ? quote(data) : null;
  let message: string;
  let label: string;
  let code: Diagnostic['code'];
  let expectedNames: string[] = [];
  let hints: Hint[] = [];
  if (status === ParseStatus.SyntaxError) {
    const found = shown ?? 'end of input';
    const expected = result.lalrStack.length > 0
      ? exactExpectedSymbols(grammar, result.lalrStack)
      : expectedSymbols(grammar, result.lalrState);
    const names = expected.map((s) => symbolName(grammar, s));
    expectedNames = expected.map((s) => grammar.symbols[s].name);
    if (token !== null && token !== undefined && data !== null) {
      const hint = didYouMean(grammar, token.symbol, data, expected);
      hints = hint === null ? [] : [hint];
    }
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
    return { severity: 'error', code, message, label: null, source: sourceName, range: null, found: null, expected: expectedNames, hints: [] };
  }
  return {
    severity: 'error', code, message, label, source: sourceName,
    range: {
      start: { offset: token.offset, line: token.line, column: token.column },
      end: { offset: token.endOffset, line: token.endLine, column: token.endColumn },
    },
    found: { symbol: grammar.symbols[token.symbol].name, text: data === null ? null : unitsToString(data) },
    expected: expectedNames,
    hints,
  };
}

/** Every error of a parse: the recovered errors in input order, or the single error, or [] for an accepted parse. */
export function diagnoseAll(grammar: Grammar, result: ParseResult, sourceName = '<input>'): Diagnostic[] {
  const results = result.errors.length > 0 ? result.errors : [result];
  return results.map((r) => diagnose(grammar, r, sourceName)).filter((d): d is Diagnostic => d !== null);
}

/** Render step: the compiler-style message of a diagnostic; `text` is the parsed input. */
export function renderText(diagnostic: Diagnostic, text: Utf16Text): string {
  const head = `${diagnostic.severity}: ${diagnostic.message}`;
  const where = diagnostic.range;
  if (where === null) return head;
  const length = where.end.offset - where.start.offset;
  const pad = ' '.repeat(String(where.start.line).length);
  const lines = [head, ...snippet(text, where.start.line, where.start.column, length, diagnostic.label ?? '', diagnostic.source)];
  for (const hint of diagnostic.hints) lines.push(`${pad} = help: ${hint.message}`);
  return lines.join('\n');
}

/** Multi-line message for a failed parse, null when the parse was accepted: renderText(diagnose(...), text). */
export function formatError(grammar: Grammar, result: ParseResult, text: Utf16Text, sourceName = '<input>'): string | null {
  const diagnostic = diagnose(grammar, result, sourceName);
  return diagnostic === null ? null : renderText(diagnostic, text);
}

// ---- JSON and LSP: one writer, so the output is byte-identical in every language ----

type JsonValue = null | number | string | JsonValue[] | { [key: string]: JsonValue };

function escape(text: string): string {
  let out = '"';
  for (const c of text) {
    const code = c.codePointAt(0) as number;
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

function dump(value: JsonValue, pretty: boolean, level = 0): string {
  if (value === null) return 'null';
  if (typeof value === 'number') return String(value);
  if (typeof value === 'string') return escape(value);
  const isList = Array.isArray(value);
  const items = isList
    ? (value as JsonValue[]).map((v) => dump(v, pretty, level + 1))
    : Object.entries(value as { [key: string]: JsonValue }).map(([k, v]) => `${escape(k)}:${pretty ? ' ' : ''}${dump(v, pretty, level + 1)}`);
  if (items.length === 0) return isList ? '[]' : '{}';
  const [open, close] = isList ? ['[', ']'] : ['{', '}'];
  if (!pretty) return `${open}${items.join(',')}${close}`;
  const inner = '  '.repeat(level + 1);
  return `${open}\n${items.map((i) => inner + i).join(',\n')}\n${'  '.repeat(level)}${close}`;
}

const positionObject = (p: Position): JsonValue => ({ offset: p.offset, line: p.line, column: p.column });
const foundObject = (f: Found | null): JsonValue => (f === null ? null : { symbol: f.symbol, text: f.text });

const hintsArray = (d: Diagnostic): JsonValue =>
  d.hints.map((h) => ({ kind: h.kind, message: h.message, replacement: h.replacement }));

function jsonObject(d: Diagnostic): JsonValue {
  const range = d.range === null ? null : { start: positionObject(d.range.start), end: positionObject(d.range.end) };
  return { severity: d.severity, code: d.code, message: d.message, label: d.label, source: d.source,
    range, found: foundObject(d.found), expected: [...d.expected], hints: hintsArray(d) };
}

function lspObject(d: Diagnostic, tool: string): JsonValue {
  let start: JsonValue;
  let end: JsonValue;
  if (d.range === null) {
    start = { line: 0, character: 0 };
    end = { line: 0, character: 0 };
  } else {
    start = { line: d.range.start.line - 1, character: d.range.start.column - 1 };
    end = { line: d.range.end.line - 1, character: d.range.end.column - 1 };
  }
  return { range: { start, end }, severity: 1, code: d.code, source: tool, message: d.message,
    data: { file: d.source, label: d.label, found: foundObject(d.found), expected: [...d.expected], hints: hintsArray(d) } };
}

/** One diagnostic as a JSON object: severity code message label source range found expected. */
export function renderJson(diagnostic: Diagnostic, pretty = false): string {
  return dump(jsonObject(diagnostic), pretty);
}

/** A JSON array of renderJson objects (`[]` for none). */
export function renderJsonList(diagnostics: readonly Diagnostic[], pretty = false): string {
  return dump(diagnostics.map(jsonObject), pretty);
}

/** One diagnostic as a Language Server Protocol Diagnostic object (0-based range, severity 1 = Error). */
export function renderLsp(diagnostic: Diagnostic, pretty = false, tool = 'kessels-gold'): string {
  return dump(lspObject(diagnostic, tool), pretty);
}

/** The `diagnostics` array of textDocument/publishDiagnostics. */
export function renderLspList(diagnostics: readonly Diagnostic[], pretty = false, tool = 'kessels-gold'): string {
  return dump(diagnostics.map((d) => lspObject(d, tool)), pretty);
}

function symbolName(grammar: Grammar, symbol: number): string {
  const entry = grammar.symbols[symbol];
  return entry.kind === SymbolKind.Eof ? 'end of input' : `\`${entry.name}\``;
}

function list(names: string[]): string {
  if (names.length === 1) return names[0];
  if (names.length <= MAX_LISTED) return `${names.slice(0, -1).join(', ')} or ${names[names.length - 1]}`;
  return `one of ${names.slice(0, MAX_LISTED).join(', ')} or ${names.length - MAX_LISTED} more`;
}

function quote(data: Uint16Array): string {
  let body = '';
  for (let i = 0; i < Math.min(data.length, MAX_FOUND_UNITS); i++) {
    const unit = data[i];
    body += unit >= 32 && unit <= 126 ? String.fromCharCode(unit) : `[${unit.toString(16).toUpperCase().padStart(4, '0')}]`;
  }
  return `\`${body}${data.length > MAX_FOUND_UNITS ? '...' : ''}\``;
}

/** [start, end) of the 1-based line; the end excludes the line break. */
function lineBounds(text: Utf16Text, line: number): [number, number] {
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

function width(text: Utf16Text, index: number, start: number): number {
  const unit = text.at(index);
  if (unit === TAB) return 4;
  if (unit >= 0xdc00 && unit <= 0xdfff && index > start) {
    const previous = text.at(index - 1);
    if (previous >= 0xd800 && previous <= 0xdbff) return 0;
  }
  return 1;
}

function display(text: Utf16Text, start: number, end: number): string {
  const shown: number[] = [];
  for (let i = start; i < end; i++) {
    const unit = text.at(i);
    if (unit === TAB) shown.push(0x20, 0x20, 0x20, 0x20);
    else shown.push(unit < 32 || unit === 127 ? 0x3f : unit);
  }
  let out = '';
  for (let i = 0; i < shown.length; i += 4096) out += String.fromCharCode(...shown.slice(i, i + 4096)); // chunked: spread has an argument limit
  return out;
}

function snippet(text: Utf16Text, line: number, column: number, length: number, label: string, sourceName: string): string[] {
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
  const numbered = (number: number, row: string): string => `${String(number).padStart(gutter)} |${row === '' ? '' : ` ${row}`}`;
  const lines = [`${pad}--> ${sourceName}:${line}:${column}`, `${pad} |`];
  if (line > 1) lines.push(numbered(line - 1, display(text, ...lineBounds(text, line - 1))));
  lines.push(numbered(line, display(text, start, end)));
  lines.push(`${pad} | ${' '.repeat(offset)}${'^'.repeat(span)} ${label}`);
  return lines;
}
