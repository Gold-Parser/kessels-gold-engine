// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
// Usage: npm install && npm run sample
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { ConsoleTrace, ParseStatus, Parser } from '../src/index.js';
import type { ParseResult, ParseTrace, Token } from '../src/index.js';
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
