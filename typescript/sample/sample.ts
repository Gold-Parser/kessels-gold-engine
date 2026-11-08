// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
// Usage: npm install && npm run sample
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { ConsoleTrace, Lexer, LexStatus, ParseStatus, Parser, SymbolKind, Utf16Text } from '../src/index.js';
import type { ParseResult, ParseTrace, Token } from '../src/index.js';
import * as tree from '../src/tree.js';
import { createSumGrammar } from './sumGrammar.js';

const grammar = createSumGrammar();
const parser = new Parser(grammar);

function dump(token: Token, depth: number, out: string[]): void {
  const indent = '  '.repeat(depth);
  const name = grammar.symbols[token.symbol].name;
  if (token.isReduction) {
    const rule = token.reductionRule;
    out.push(`${indent}${name} [rule ${rule}: ${grammar.rules[rule].description}] @${token.line}:${token.column}`);
    for (const child of token.children) dump(child, depth + 1, out);
  } else {
    out.push(`${indent}${name} '${token.dataText}' @${token.line}:${token.column}`);
  }
}

function report(result: ParseResult): void {
  const out = [`status: ${ParseStatus[result.status]}`];
  if (result.status === ParseStatus.SyntaxError) out.push(`lalr state: ${result.lalrState}`);
  if (result.isAccepted) {
    if (result.token) dump(result.token, 0, out);
    else out.push('(no tokens)');
  } else if (result.token) {
    out.push(`token: '${result.token.dataText}' @${result.token.line}:${result.token.column}`);
  }
  process.stdout.write(out.join('\n') + '\n\n');
}

function run(title: string, input: string, trimReductions: boolean, trace: ParseTrace | null = null): void {
  process.stdout.write(`== ${title} ==\n`);
  report(parser.parseString(input, { trimReductions, trace }));
}

run('A: string, trim=off', '1 + 2 /* block */ + 3 // trailing\n', false);
run('B: string, trim=on', '1 + 2 /* block */ + 3 // trailing\n', true);

// Case C: parse from a file (UTF-8 on disk, BOM sniffing applies).
const dir = mkdtempSync(join(tmpdir(), 'gold-'));
try {
  const file = join(dir, 'input.txt');
  writeFileSync(file, '40 +\r\n  2\r\n', 'utf8');
  process.stdout.write('== C: file with CRLF, trim=on ==\n');
  report(parser.parseFile(file, { trimReductions: true }));
} finally {
  rmSync(dir, { recursive: true, force: true });
}

run('D: syntax error', '1 + + 2', false);
run('E: lexical error', '1 $ 2', false);
run('F: unterminated comment', '1 + /* never closed', false);
run('G: empty input', '', false);
run('H: unicode whitespace', '1 +　2', false);
run('I: trace, trim=on', '1 + 2', true, new ConsoleTrace());
run('J: syntax error at first token', '+ 1', false);
run('K: nested comments', '1 /* a /* b */ c */ + 2', true);
run('L: line comment at EOF', '1 + 2 // no newline', true);
run('M: lone CR and CRLF line breaks', '1\r+\r\n2', true);

const span = (t: Token): string => `${t.line}:${t.column}-${t.endLine}:${t.endColumn} @${t.offset}..${t.endOffset}`;

function lexLine(status: string, token: Token): string {
  const text = token.data === null ? '' : ` '${token.dataText}'`;
  return `${status} ${grammar.symbols[token.symbol].name}${text} ${span(token)}`;
}

const isEof = (lexer: Lexer, token: Token): boolean => lexer.status === LexStatus.Ok && grammar.symbols[token.symbol].kind === SymbolKind.Eof;

function lexWhole(source: string): string[] {
  const lexer = new Lexer(grammar, Utf16Text.fromString(source));
  const lines: string[] = [];
  for (;;) {
    const token = lexer.next()!;
    lines.push(lexLine(lexer.status, token));
    if (isEof(lexer, token)) return lines;
  }
}

function lexChunked(source: string, size: number): string[] {
  const lexer = Lexer.streaming(grammar);
  const lines: string[] = [];
  const drain = (): void => {
    for (;;) {
      const token = lexer.next();
      if (token === null) return;
      lines.push(lexLine(lexer.status, token));
      if (isEof(lexer, token)) return;
    }
  };
  for (let start = 0; start < source.length; start += size) {
    lexer.feed(source.slice(start, start + size));
    drain();
  }
  lexer.finish();
  drain();
  return lines;
}

function dumpSpans(token: Token, depth: number, out: string[]): void {
  const text = token.isReduction ? '' : ` '${token.dataText}'`;
  out.push(`${'  '.repeat(depth)}${grammar.symbols[token.symbol].name}${text} ${span(token)}`);
  for (const child of token.children) dumpSpans(child, depth + 1, out);
}

const mixed = '40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4';
process.stdout.write(`== N: lexer-only token list with positions ==\n${lexWhole(mixed).join('\n')}\n\n`);

process.stdout.write('== O: chunked lexing equals whole-text lexing ==\n');
[mixed, '1 $ 2', '1 + /* never closed', '7 // tail\r\n+ 8'].forEach((source, index) => {
  const whole = lexWhole(source);
  let same = true;
  for (let size = 1; size <= source.length; size++) {
    same = same && JSON.stringify(lexChunked(source, size)) === JSON.stringify(whole);
  }
  process.stdout.write(`input ${index + 1}: ${whole.length} tokens, chunk sizes 1..${source.length} ${same ? 'identical' : 'DIFFER'}\n`);
  for (const line of whole) if (!line.startsWith('Ok ')) process.stdout.write(`  problem: ${line}\n`);
});
process.stdout.write('\n');

process.stdout.write('== P: parse tree spans ==\n');
const spans: string[] = [];
dumpSpans(parser.parseString('1 +\n 22 + 3', { trimReductions: true }).token!, 0, spans);
process.stdout.write(`${spans.join('\n')}\n\n`);

{
  const root = parser.parseString('1 +\n 22 + 3', { trimReductions: true }).token!;
  const name = (t: Token): string => tree.symbolName(grammar, t);
  const out = process.stdout;
  out.write('== Q: tree utilities ==\n');
  out.write(`sexp: ${tree.toSexp(grammar, root)}\n`);
  out.write(`pretty:\n${tree.toSexp(grammar, root, { pretty: true })}\n`);
  out.write(`text: ${tree.text(root)}\n`);
  out.write(`terminals: ${[...tree.terminals(root)].map((t: Token) => t.dataText).join(' | ')}\n`);
  out.write(`walk: ${[...tree.walk(root)].map(name).join(' ')}\n`);
  out.write(`find_all Number: ${tree.findAll(root, (t: Token) => name(t) === 'Number').map((t: Token) => t.dataText).join(' ')}\n`);
  out.write(`find_first +: ${span(tree.findFirst(root, (t: Token) => name(t) === '+')!)}\n`);
  out.write(`find_first Nope: ${tree.findFirst(root, (t: Token) => name(t) === 'Nope') === null ? '(none)' : 'found'}\n`);
  out.write(`child_named Expr: ${tree.toSexp(grammar, tree.childNamed(grammar, root, 'Expr')!)}\n`);
  out.write(`children_named +: ${tree.childrenNamed(grammar, root, '+').length}\n`);
  out.write(`child_named Nope: ${tree.childNamed(grammar, root, 'Nope') === null ? '(none)' : 'found'}\n`);
  const events: string[] = [];
  tree.visit(root, {
    enter: (t: Token) => { events.push(`>${name(t)}`); return name(t) !== 'Expr'; },
    leave: (t: Token) => { events.push(`<${name(t)}`); },
  });
  out.write(`visit (skip Expr children): ${events.join(' ')}\n`);
  out.write(`quoting: ${['a "b"\\', '', 'x;y', 'tab\there'].map(tree.atom).join(' ')}\n`);
  const deep = parser.parseString(`1${' + 1'.repeat(20000)}`, { trimReductions: true }).token!;
  out.write(`deep: ${[...tree.walk(deep)].length} tokens, ${[...tree.terminals(deep)].length} terminals, ` +
    `sexp ${tree.toSexp(grammar, deep).length} chars, text ${tree.text(deep).length} chars\n\n`);
}
