// Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (run by run_test.sh).
// The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
import 'dart:io';

import 'package:kessels_gold_engine/kessels_gold_engine.dart';

import 'Kw_grammar.dart';
import 'Stmts_grammar.dart';

void main() {
  final grammar = StmtsGrammar.create();
  const sync = [';', '}'];
  const cases = <(String, List<String>, int)>[
    ('1 + 2; 3 * 4;', sync, 100),
    ('1 + ; 2 * 3;', sync, 100),
    ('1 2; 3 + ; 4 * ; 5;', sync, 100),
    ('{ 1 + ; 2; } 3;', sync, 100),
    ('1 + 2; \$ 3; 4 @ 5;', sync, 100),
    ('(1 +; 2; 3;', sync, 100),
    ('4; (1 + ; 5;', sync, 100),
    ('1 + 2', sync, 100),
    ('1; 2 + 3', sync, 100),
    ('1 +\n;\n2 * ;\n3;', sync, 100),
    ('1 2; 3 + ; 4 * ; 5;', sync, 2),
    ('1 + ; 2;', <String>[], 100),
  ];
  final parser = Parser(grammar);
  var number = 0;
  for (final (source, syncTokens, limit) in cases) {
    number++;
    final options = ParserOptions(trimReductions: true, syncTokens: syncTokens, maxErrors: limit);
    final text = Utf16Text.fromString(source);
    final result = parser.parse(text, options);
    final label = limit != 100 ? 'max_errors=2' : syncTokens.isEmpty ? 'no recovery' : 'sync ; }';
    stdout.write('== $number: ${source.replaceAll('\n', '\\n')}  [$label] ==\n');
    stdout.write('status: ${pascalName(result.status)}\n');
    stdout.write('errors: ${result.errors.length}\n');
    stdout.write('truncated: ${result.truncated ? 'true' : 'false'}\n');
    stdout.write('tree: ${result.tree != null ? Tree.toSexp(grammar, result.tree!) : '(none)'}\n');
    final message = Diagnostics.formatErrors(grammar, result, text, 'input.txt');
    if (message != null) {
      stdout.write('diagnostics:\n$message\n');
      final errors = Diagnostics.diagnoseAll(grammar, result, 'input.txt');
      stdout.write('json:\n${Diagnostics.renderJsonList(errors)}\n');
      stdout.write('lsp:\n${Diagnostics.renderLspList(errors)}\n');
    }
    stdout.write('\n');
  }
  try {
    parser.parse(Utf16Text.fromString('1;'), const ParserOptions(syncTokens: ['nope']));
    stdout.write('unknown sync token: accepted (wrong)\n');
  } on ArgumentError {
    stdout.write('unknown sync token: rejected\n');
  }

  // "did you mean": the Kw grammar has keywords next to an identifier class (see tools/pgt/make_kw_grammar.py)
  final kw = KwGrammar.create();
  const hintCases = [
    'if x thne y = 1;',
    'while x dp y = 1;',
    'if x THEN y = 1;',
    'if x thn y = 1;',
    'if x thenn y = 1;',
    'if x qqqq y = 1;',
    'if x then;',
    'print 1',
    'while x d y = 1;',
    'pritn 1;',
    'print if;',
    'if x then y = 1; while (x dooo',
  ];
  number = 0;
  for (final source in hintCases) {
    number++;
    final text = Utf16Text.fromString(source);
    final result = Parser(kw).parse(text, const ParserOptions(trimReductions: true));
    final diagnostic = Diagnostics.diagnose(kw, result, 'input.txt')!;
    stdout.write('== hint $number: $source ==\n');
    stdout.write('${Diagnostics.renderText(diagnostic, text)}\n');
    stdout.write('json:\n${Diagnostics.renderJson(diagnostic)}\n');
    stdout.write('lsp:\n${Diagnostics.renderLsp(diagnostic)}\n\n');
  }
}
