// Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (run by run_test.sh).
// The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
import { ParseStatus, Parser, Utf16Text, diagnoseAll, formatErrors, renderJsonList, renderLspList } from 'kessels-gold-engine';
import * as tree from 'kessels-gold-engine/tree';
import { createStmtsGrammar } from './StmtsGrammar.js';

const grammar = createStmtsGrammar();
const SYNC = [';', '}'];

const CASES = [
  ['1 + 2; 3 * 4;', SYNC, 100],
  ['1 + ; 2 * 3;', SYNC, 100],
  ['1 2; 3 + ; 4 * ; 5;', SYNC, 100],
  ['{ 1 + ; 2; } 3;', SYNC, 100],
  ['1 + 2; $ 3; 4 @ 5;', SYNC, 100],
  ['(1 +; 2; 3;', SYNC, 100],
  ['4; (1 + ; 5;', SYNC, 100],
  ['1 + 2', SYNC, 100],
  ['1; 2 + 3', SYNC, 100],
  ['1 +\n;\n2 * ;\n3;', SYNC, 100],
  ['1 2; 3 + ; 4 * ; 5;', SYNC, 2],
  ['1 + ; 2;', [], 100],
];

CASES.forEach(([source, sync, limit], index) => {
  const parser = new Parser(grammar, { trimReductions: true, syncTokens: sync, maxErrors: limit });
  const text = Utf16Text.fromString(source);
  const result = parser.parse(text);
  const label = limit !== 100 ? 'max_errors=2' : sync.length === 0 ? 'no recovery' : 'sync ; }';
  console.log(`== ${index + 1}: ${source.replaceAll('\n', '\\n')}  [${label}] ==`);
  console.log(`status: ${Object.keys(ParseStatus).find((name) => ParseStatus[name] === result.status)}`);
  console.log(`errors: ${result.errors.length}`);
  console.log(`truncated: ${result.truncated ? 'true' : 'false'}`);
  console.log(`tree: ${result.tree !== null ? tree.toSexp(grammar, result.tree) : '(none)'}`);
  const message = formatErrors(grammar, result, text, 'input.txt');
  if (message !== null) {
    console.log('diagnostics:');
    console.log(message);
    const errors = diagnoseAll(grammar, result, 'input.txt');
    console.log('json:');
    console.log(renderJsonList(errors));
    console.log('lsp:');
    console.log(renderLspList(errors));
  }
  console.log();
});

try {
  new Parser(grammar, { syncTokens: ['nope'] });
  console.log('unknown sync token: accepted (wrong)');
} catch {
  console.log('unknown sync token: rejected');
}
