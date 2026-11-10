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
 * Multi-line message for a failed parse, null when the parse was accepted.
 * @param {import('./Grammar.js').Grammar} grammar
 * @param {import('./ParseResult.js').ParseResult} result
 * @param {import('./Utf16Text.js').Utf16Text} text the text that was parsed
 * @param {string} [sourceName] shown after the arrow
 * @returns {string | null}
 */
export function formatError(grammar, result, text, sourceName = '<input>') {
  const { status, token } = result;
  if (status === ParseStatus.Accept) return null;
  if (status === ParseStatus.MemoryError) return 'error: out of memory';
  const data = token?.data ?? null;
  const shown = data !== null ? quote(data) : null;
  let message;
  let label;
  if (status === ParseStatus.SyntaxError) {
    const found = shown ?? 'end of input';
    const expected = result.lalrStack.length > 0
      ? exactExpectedSymbols(grammar, result.lalrStack)
      : expectedSymbols(grammar, result.lalrState);
    const names = expected.map((s) => symbolName(grammar, s));
    message = names.length === 0 ? `unexpected ${found}` : `expected ${list(names)}, found ${found}`;
    label = names.length === 1 ? `expected ${names[0]} here` : shown !== null ? 'unexpected token' : 'unexpected end of input';
  } else if (status === ParseStatus.LexicalError) {
    [message, label] = [`unexpected character ${shown ?? 'end of input'}`, 'not recognised'];
  } else if (status === ParseStatus.TokenError) {
    [message, label] = [`invalid token ${shown ?? 'end of input'}`, 'invalid token'];
  } else {
    [message, label] = ['unterminated comment', 'comment starts here'];
  }
  if (token === null || token === undefined) return `error: ${message}`;
  const length = data !== null ? data.length : 0;
  return [`error: ${message}`, ...snippet(text, token.line, token.column, length, label, sourceName)].join('\n');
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
