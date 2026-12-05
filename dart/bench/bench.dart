// Benchmark: tokenizer-only and full parse of a large Calc input. Usage: bench FILE [rounds]
import 'package:kessels_gold_engine/kessels_gold_engine.dart';

import 'Calc_grammar.dart';

void main(List<String> args) {
  final rounds = args.length > 1 ? int.parse(args[1]) : 5;
  final text = Utf16Text.fromFile(args[0]);
  final grammar = CalcGrammar.create();
  final mb = text.length / 1e6;
  final parser = Parser(grammar);
  var bestLex = 1e9;
  var bestParse = 1e9;
  var tokens = 0;
  for (var r = 0; r < rounds; r++) {
    final watch = Stopwatch()..start();
    final tokenizer = DfaTokenizer.withTables(TOKENIZER_ARG, text);
    var count = 0;
    while (tokenizer.nextToken()!.symbol != 0) {
      count++;
    }
    tokens = count;
    final lex = watch.elapsedMicroseconds / 1e6;
    if (lex < bestLex) bestLex = lex;

    watch.reset();
    final result = parser.parse(text, const ParserOptions(trimReductions: true));
    if (result.status != ParseStatus.accept) {
      throw StateError('parse failed');
    }
    final parse = watch.elapsedMicroseconds / 1e6;
    if (parse < bestParse) bestParse = parse;
  }
  print('input ${mb.toStringAsFixed(1)} MB, $tokens tokens | tokenize ${bestLex.toStringAsFixed(3)} s '
      '(${(mb / bestLex).round()} MB/s) | parse ${bestParse.toStringAsFixed(3)} s (${(mb / bestParse).round()} MB/s)');
}
