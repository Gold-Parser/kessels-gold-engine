// Benchmark: tokenizer-only and full parse of a large Calc input. Usage: node bench.js FILE [rounds]
import * as engine from 'kessels-gold-engine';
import { createCalcGrammar } from './CalcGrammar.js';

const { DfaTokenizer, FlatTables, Parser, ParseStatus, Utf16Text } = engine;
const rounds = Number(process.argv[3] ?? 5);
const text = Utf16Text.fromFile(process.argv[2]);
const grammar = createCalcGrammar();
const mb = text.length / 1e6;
const parser = new Parser(grammar);
const tables = typeof FlatTables === 'function' ? new FlatTables(grammar) : grammar;
let bestLex = Infinity;
let bestParse = Infinity;
let tokens = 0;
for (let r = 0; r < rounds; r++) {
  let start = performance.now();
  const tokenizer = new DfaTokenizer(tables, text);
  let count = 0;
  while (tokenizer.nextToken().symbol !== 0) count++;
  tokens = count;
  bestLex = Math.min(bestLex, (performance.now() - start) / 1000);

  start = performance.now();
  const result = parser.parse(text, { trimReductions: true });
  if (result.status !== ParseStatus.Accept) throw new Error('parse failed');
  bestParse = Math.min(bestParse, (performance.now() - start) / 1000);
}
console.log(`input ${mb.toFixed(1)} MB, ${tokens} tokens | tokenize ${bestLex.toFixed(3)} s (${(mb / bestLex).toFixed(0)} MB/s) | parse ${bestParse.toFixed(3)} s (${(mb / bestParse).toFixed(0)} MB/s)`);
