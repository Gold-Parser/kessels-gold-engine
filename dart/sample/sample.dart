// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// Runs the documented sample cases; output must equal docs/expected_output.txt.
import 'dart:convert';
import 'dart:io';

import '../lib/kessels_gold_engine.dart';
import 'sum_grammar.dart';

final Grammar grammar = createSumGrammar();
final Parser parser = Parser(grammar);

void main() {
  const noTrim = ParserOptions.defaults;
  const trim = ParserOptions(trimReductions: true);
  const source = '1 + 2 /* block */ + 3 // trailing\n';

  run('A: string, trim=off', () => parser.parseString(source, noTrim));
  run('B: string, trim=on', () => parser.parseString(source, trim));
  run('C: file with CRLF, trim=on', () => parseTempFile(trim));
  run('D: syntax error', () => parser.parseString('1 + + 2', noTrim));
  run('E: lexical error', () => parser.parseString('1 \$ 2', noTrim));
  run('F: unterminated comment', () => parser.parseString('1 + /* never closed', noTrim));
  run('G: empty input', () => parser.parseString('', noTrim));
  run('H: unicode whitespace', () => parser.parseString('1 +　2', noTrim));
  run('I: trace, trim=on', () => parser.parseString('1 + 2', ParserOptions(trimReductions: true, trace: ConsoleTrace())));
  run('J: syntax error at first token', () => parser.parseString('+ 1', noTrim));
  run('K: nested comments', () => parser.parseString('1 /* a /* b */ c */ + 2', trim));
  run('L: line comment at EOF', () => parser.parseString('1 + 2 // no newline', trim));
  run('M: lone CR and CRLF line breaks', () => parser.parseString('1\r+\r\n2', trim));
  lexerCases(trim);
  stdout.flush();
}

void lexerCases(ParserOptions trim) {
  const mixed = '40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4';
  stdout.write('== N: lexer-only token list with positions ==\n');
  stdout.write('${lexWhole(mixed).join('\n')}\n\n');

  stdout.write('== O: chunked lexing equals whole-text lexing ==\n');
  const sources = [mixed, '1 \$ 2', '1 + /* never closed', '7 // tail\r\n+ 8'];
  for (var index = 0; index < sources.length; index++) {
    final input = sources[index];
    final whole = lexWhole(input);
    var same = true;
    for (var size = 1; size <= input.length; size++) {
      same = same && _equal(lexChunked(input, size), whole);
    }
    stdout.write('input ${index + 1}: ${whole.length} tokens, chunk sizes 1..${input.length} ${same ? 'identical' : 'DIFFER'}\n');
    for (final line in whole.where((l) => !l.startsWith('Ok '))) {
      stdout.write('  problem: $line\n');
    }
  }
  stdout.write('\n');

  stdout.write('== P: parse tree spans ==\n');
  final sb = StringBuffer();
  dumpSpans(sb, parser.parseString('1 +\n 22 + 3', trim).token!, 0);
  stdout.write('$sb\n');

  treeCases(trim);
}

bool _equal(List<String> a, List<String> b) {
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}

void treeCases(ParserOptions trim) {
  final root = parser.parseString('1 +\n 22 + 3', trim).token!;
  String name(Token t) => Tree.symbolName(grammar, t);
  stdout.write('== Q: tree utilities ==\n');
  stdout.write('sexp: ${Tree.toSexp(grammar, root)}\n');
  stdout.write('pretty:\n${Tree.toSexp(grammar, root, pretty: true)}\n');
  stdout.write('text: ${Tree.text(root)}\n');
  stdout.write('terminals: ${Tree.terminals(root).map((t) => t.data).join(' | ')}\n');
  stdout.write('walk: ${Tree.walk(root).map(name).join(' ')}\n');
  stdout.write('find_all Number: ${Tree.findAll(root, (t) => name(t) == 'Number').map((t) => t.data).join(' ')}\n');
  stdout.write('find_first +: ${span(Tree.findFirst(root, (t) => name(t) == '+')!)}\n');
  stdout.write('find_first Nope: ${Tree.findFirst(root, (t) => name(t) == 'Nope') == null ? '(none)' : 'found'}\n');
  stdout.write('child_named Expr: ${Tree.toSexp(grammar, Tree.childNamed(grammar, root, 'Expr')!)}\n');
  stdout.write('children_named +: ${Tree.childrenNamed(grammar, root, '+').length}\n');
  stdout.write('child_named Nope: ${Tree.childNamed(grammar, root, 'Nope') == null ? '(none)' : 'found'}\n');
  final events = <String>[];
  Tree.visit(root, enter: (t) {
    events.add('>${name(t)}');
    return name(t) != 'Expr';
  }, leave: (t) => events.add('<${name(t)}'));
  stdout.write('visit (skip Expr children): ${events.join(' ')}\n');
  stdout.write('quoting: ${Tree.atom('a "b"\\')} ${Tree.atom('')} ${Tree.atom('x;y')} ${Tree.atom('tab\there')}\n');
  final deep = parser.parseString('1${' + 1' * 20000}', trim).token!;
  stdout.write('deep: ${Tree.walk(deep).length} tokens, ${Tree.terminals(deep).length} terminals, '
      'sexp ${Tree.toSexp(grammar, deep).length} chars, text ${Tree.text(deep).length} chars\n\n');
}

String span(Token t) => '${t.line}:${t.column}-${t.endLine}:${t.endColumn} @${t.offset}..${t.endOffset}';

String lexLine(LexStatus status, Token t) =>
    "${pascalName(status)} ${grammar.nameOf(t.symbol)}${t.data == null ? '' : " '${t.data}'"} ${span(t)}";

bool isEof(Lexer lexer, Token t) => lexer.status == LexStatus.ok && grammar.kindOf(t.symbol) == SymbolKind.eof;

List<String> lexWhole(String input) {
  final lexer = Lexer(grammar, Utf16Text.fromString(input));
  final lines = <String>[];
  while (true) {
    final t = lexer.next()!;
    lines.add(lexLine(lexer.status, t));
    if (isEof(lexer, t)) {
      return lines;
    }
  }
}

List<String> lexChunked(String input, int size) {
  final lexer = Lexer.streaming(FlatTables(grammar));
  final lines = <String>[];
  for (var start = 0; start < input.length; start += size) {
    lexer.feed(input.substring(start, start + size > input.length ? input.length : start + size));
    drain(lexer, lines);
  }
  lexer.finish();
  drain(lexer, lines);
  return lines;
}

void drain(Lexer lexer, List<String> lines) {
  while (true) {
    final t = lexer.next();
    if (lexer.status == LexStatus.needMore) {
      return;
    }
    lines.add(lexLine(lexer.status, t!));
    if (isEof(lexer, t)) {
      return;
    }
  }
}

void dumpSpans(StringBuffer sb, Token t, int depth) {
  sb.write('${'  ' * depth}${grammar.nameOf(t.symbol)}');
  if (!t.isReduction) {
    sb.write(" '${t.data}'");
  }
  sb.write(' ${span(t)}\n');
  for (final child in t.children) {
    dumpSpans(sb, child, depth + 1);
  }
}

ParseResult parseTempFile(ParserOptions trim) {
  final dir = Directory.systemTemp.createTempSync('kessels_gold_dart');
  final file = File('${dir.path}/input.txt');
  try {
    file.writeAsBytesSync(utf8.encode('40 +\r\n  2\r\n'));
    return parser.parseFile(file.path, trim);
  } finally {
    dir.deleteSync(recursive: true);
  }
}

void run(String title, ParseResult Function() parse) {
  stdout.write('== $title ==\n');
  final result = parse();
  final sb = StringBuffer('status: ${pascalName(result.status)}\n');
  if (result.status == ParseStatus.syntaxError) {
    sb.write('lalr state: ${result.lalrState}\n');
  }
  if (result.isAccepted) {
    if (result.token == null) {
      sb.write('(no tokens)\n');
    } else {
      dump(sb, result.token!, 0);
    }
  } else if (result.token != null) {
    final token = result.token!;
    sb.write("token: '${token.data}' @${token.line}:${token.column}\n");
  }
  sb.write('\n');
  stdout.write(sb);
}

void dump(StringBuffer sb, Token token, int depth) {
  sb.write('${'  ' * depth}${grammar.nameOf(token.symbol)}');
  if (token.isReduction) {
    sb.write(' [rule ${token.reductionRule}: ${grammar.rules[token.reductionRule].description}]');
  } else {
    sb.write(" '${token.data}'");
  }
  sb.write(' @${token.line}:${token.column}\n');
  for (final child in token.children) {
    dump(sb, child, depth + 1);
  }
}
