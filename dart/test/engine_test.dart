// Small smoke test without a test framework: dart run test/engine_test.dart
import '../lib/kessels_gold_engine.dart';
import '../sample/sum_grammar.dart';

void main() {
  final g = createSumGrammar();
  final parser = Parser(g);
  final ok = parser.parseString('1 + 2', const ParserOptions(trimReductions: true));
  assert(ok.isAccepted);
  final bad = parser.parseString('1 + + 2');
  assert(bad.status == ParseStatus.syntaxError);
  final d = Diagnostics.diagnose(g, bad, 'x')!;
  assert(d.expected.length == 1 && d.expected[0] == 'Number');
  assert(Diagnostics.editDistance('thne'.codeUnits, 'then'.codeUnits) == 1);
  print('ok');
}
