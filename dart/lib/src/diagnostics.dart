// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).
// Added on top of the engine port; the layout is identical in every language port.
import 'diagnostic.dart';
import 'enums.dart';
import 'grammar.dart';
import 'lalr_machine.dart';
import 'parse_result.dart';
import 'token.dart';
import 'utf16_text.dart';

const int _maxFoundUnits = 40;
const int _maxListed = 6;
const int _maxSuggestUnits = 64;

/// Compiler-style messages, structured diagnostics and their renderers.
abstract final class Diagnostics {
  /// Terminals the LALR state accepts, ascending by index with EOF last.
  static List<int> expectedSymbols(Grammar grammar, int lalrState) {
    if (lalrState < 0 || lalrState >= grammar.lalrStates.length) {
      return const [];
    }
    final terminals = <int>{};
    final eof = <int>{};
    for (final action in grammar.lalrStates[lalrState].actions) {
      if (action.kind == ActionKind.goto_) {
        continue;
      }
      final kind = grammar.kindOf(action.entry);
      if (kind == SymbolKind.terminal) {
        terminals.add(action.entry);
      } else if (kind == SymbolKind.eof) {
        eof.add(action.entry);
      }
    }
    return [...(terminals.toList()..sort()), ...(eof.toList()..sort())];
  }

  /// Terminals that really are acceptable next, ascending by index with EOF last. Each terminal is dry-run on a copy of
  /// the state stack as it was before the failing token triggered its reductions, so LALR lookahead merging cannot add
  /// or hide entries.
  static List<int> exactExpectedSymbols(Grammar grammar, List<int> lalrStack) {
    if (lalrStack.isEmpty || lalrStack.any((s) => s < 0 || s >= grammar.lalrStates.length)) {
      return const [];
    }
    final terminals = <int>[];
    final eof = <int>[];
    for (var symbol = 0; symbol < grammar.symbols.length; symbol++) {
      final kind = grammar.kindOf(symbol);
      if (kind == SymbolKind.terminal) {
        terminals.add(symbol);
      } else if (kind == SymbolKind.eof) {
        eof.add(symbol);
      }
    }
    return [...terminals, ...eof].where((s) => LalrMachine.accepts(grammar, lalrStack, s)).toList();
  }

  /// All errors of a parse with error recovery (`ParserOptions.syncTokens`): one [formatError] block per error,
  /// separated by blank lines, then "N error(s) found" (plus a note when `maxErrors` stopped the parse). Without
  /// recovered errors this is [formatError] of the result, so it is safe to call on any result. Null when accepted.
  static String? formatErrors(Grammar grammar, ParseResult result, Utf16Text text, [String sourceName = '<input>']) {
    if (result.errors.isEmpty) {
      return formatError(grammar, result, text, sourceName);
    }
    final count = result.errors.length;
    final blocks = result.errors.map((e) => formatError(grammar, e, text, sourceName)).join('\n\n');
    var summary = '$count ${count == 1 ? 'error' : 'errors'} found';
    if (result.truncated) {
      summary += ' (stopped after $count: too many errors)';
    }
    return '$blocks\n\n$summary';
  }

  /// ASCII lower case, so that every language port compares the same way.
  static int _fold(int unit) => unit >= 65 && unit <= 90 ? unit + 32 : unit;

  /// ASCII letters, digits and _, not starting with a digit.
  static bool _wordLike(List<int> units) {
    if (units.isEmpty || (units[0] >= 48 && units[0] <= 57)) {
      return false;
    }
    return units.every((u) => (u >= 65 && u <= 90) || (u >= 97 && u <= 122) || (u >= 48 && u <= 57) || u == 95);
  }

  /// Optimal-string-alignment (Damerau-Levenshtein) distance of two unit sequences, ASCII case-insensitive:
  /// insertions, deletions, substitutions and swaps of two neighbouring units each cost 1.
  static int editDistance(List<int> left, List<int> right) {
    final a = left.map(_fold).toList();
    final b = right.map(_fold).toList();
    var previous2 = List<int>.filled(b.length + 1, 0);
    var previous = List<int>.generate(b.length + 1, (j) => j);
    for (var i = 1; i <= a.length; i++) {
      final row = List<int>.filled(b.length + 1, 0);
      row[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        var best = previous[j] + 1;
        if (row[j - 1] + 1 < best) best = row[j - 1] + 1;
        if (previous[j - 1] + cost < best) best = previous[j - 1] + cost;
        row[j] = best;
        if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] && previous2[j - 2] + 1 < row[j]) {
          row[j] = previous2[j - 2] + 1;
        }
      }
      previous2 = previous;
      previous = row;
    }
    return previous[b.length];
  }

  /// Does the grammar's DFA read exactly [units] as one token of [symbol]? True for a keyword spelled as its terminal's
  /// name, false for a class such as Number whose name is not text it matches.
  static bool lexesAs(Grammar grammar, int symbol, List<int> units) {
    var state = grammar.initialDfaState;
    for (final unit in units) {
      final edge = grammar.dfaStates[state].findEdge(unit);
      if (edge == null) {
        return false;
      }
      state = edge.targetState;
    }
    return grammar.dfaStates[state].acceptSymbol == symbol;
  }

  /// The expected keyword closest to a misspelled word, or null. Candidates are the expected terminals whose name is a
  /// word that the grammar's own DFA reads back as that terminal (so `then`, not `Number`); the found text must be a
  /// word of 2 to 64 units that is not itself a keyword spelled correctly. The distance must not exceed
  /// max(1, max(found length, candidate length) / 3); the nearest wins, the first in index order on a tie.
  static Hint? didYouMean(Grammar grammar, int foundSymbol, String found, List<int> expected) {
    final word = found.codeUnits;
    if (word.length < 2 || word.length > _maxSuggestUnits || !_wordLike(word)) {
      return null;
    }
    if (_sameUnits(grammar.nameOf(foundSymbol).codeUnits, word)) {
      return null; // a keyword spelled correctly, just in the wrong place
    }

    var bestDistance = -1;
    String? bestName;
    for (final symbol in expected) {
      if (grammar.kindOf(symbol) != SymbolKind.terminal || symbol == foundSymbol) {
        continue;
      }
      final name = grammar.nameOf(symbol);
      final candidate = name.codeUnits;
      if (candidate.length < 2 || !_wordLike(candidate) || !lexesAs(grammar, symbol, candidate)) {
        continue;
      }
      final distance = editDistance(word, candidate);
      final longest = word.length > candidate.length ? word.length : candidate.length;
      final limit = longest ~/ 3 > 1 ? longest ~/ 3 : 1;
      if ((distance == 0 && _sameUnits(candidate, word)) || distance > limit) {
        continue;
      }
      if (bestName == null || distance < bestDistance) {
        bestDistance = distance;
        bestName = name;
      }
    }
    return bestName == null ? null : Hint('did-you-mean', 'did you mean `$bestName`?', bestName);
  }

  static bool _sameUnits(List<int> a, List<int> b) {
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

  /// Data step of [formatError]: a [Diagnostic] for a failed parse, null when it was accepted.
  static Diagnostic? diagnose(Grammar grammar, ParseResult result, [String sourceName = '<input>']) {
    if (result.status == ParseStatus.accept) {
      return null;
    }
    if (result.status == ParseStatus.memoryError) {
      return Diagnostic('error', 'memory-error', 'out of memory', null, sourceName, null, null, const [], const []);
    }

    final Token? token = result.token;
    final String? data = token?.data;
    final String? shown = data == null ? null : _quote(data);
    String message;
    String label;
    String code;
    var expectedNames = <String>[];
    var hints = <Hint>[];
    switch (result.status) {
      case ParseStatus.syntaxError:
        final found = shown ?? 'end of input';
        final expected = result.lalrStack.isNotEmpty
            ? exactExpectedSymbols(grammar, result.lalrStack)
            : expectedSymbols(grammar, result.lalrState);
        final names = expected.map((s) => _symbolName(grammar, s)).toList();
        expectedNames = expected.map(grammar.nameOf).toList();
        if (token != null && data != null) {
          final hint = didYouMean(grammar, token.symbol, data, expected);
          hints = hint == null ? [] : [hint];
        }
        message = names.isEmpty ? 'unexpected $found' : 'expected ${_list(names)}, found $found';
        label = names.length == 1
            ? 'expected ${names[0]} here'
            : shown != null
                ? 'unexpected token'
                : 'unexpected end of input';
        code = 'syntax-error';
      case ParseStatus.lexicalError:
        (message, label, code) = ('unexpected character ${shown ?? 'end of input'}', 'not recognised', 'lexical-error');
      case ParseStatus.tokenError:
        (message, label, code) = ('invalid token ${shown ?? 'end of input'}', 'invalid token', 'tokenizer-error');
      default:
        (message, label, code) = ('unterminated comment', 'comment starts here', 'comment-error');
    }

    if (token == null) {
      return Diagnostic('error', code, message, null, sourceName, null, null, expectedNames, const []);
    }
    final where = SourceRange(
        Position(token.offset, token.line, token.column), Position(token.endOffset, token.endLine, token.endColumn));
    return Diagnostic('error', code, message, label, sourceName, where,
        Found(grammar.nameOf(token.symbol), data == null ? null : _wellFormed(data)), expectedNames, hints);
  }

  /// Every error of a parse: the recovered errors in input order, or the single error, or an empty list.
  static List<Diagnostic> diagnoseAll(Grammar grammar, ParseResult result, [String sourceName = '<input>']) {
    final results = result.errors.isNotEmpty ? result.errors : [result];
    return [
      for (final r in results)
        if (diagnose(grammar, r, sourceName) case final d?) d,
    ];
  }

  /// Render step: the compiler-style message of a diagnostic; [text] is the parsed input.
  static String renderText(Diagnostic diagnostic, Utf16Text text) {
    final head = '${diagnostic.severity}: ${diagnostic.message}';
    final where = diagnostic.range;
    if (where == null) {
      return head;
    }
    final lines = <String>[head];
    lines.addAll(_snippet(text.units, where.start.line, where.start.column, where.end.offset - where.start.offset,
        diagnostic.label ?? '', diagnostic.source));
    final pad = ' ' * where.start.line.toString().length;
    for (final hint in diagnostic.hints) {
      lines.add('$pad = help: ${hint.message}');
    }
    return lines.join('\n');
  }

  /// Multi-line message for a failed parse, null when it was accepted: `renderText(diagnose(...))`.
  static String? formatError(Grammar grammar, ParseResult result, Utf16Text text, [String sourceName = '<input>']) {
    final diagnostic = diagnose(grammar, result, sourceName);
    return diagnostic == null ? null : renderText(diagnostic, text);
  }

  /// The units as a string, a lone surrogate replaced by U+FFFD.
  static String _wellFormed(String data) {
    final out = <int>[];
    for (var i = 0; i < data.length; i++) {
      final u = data.codeUnitAt(i);
      if (u >= 0xD800 && u <= 0xDBFF && i + 1 < data.length && _isLow(data.codeUnitAt(i + 1))) {
        out.add(u);
        out.add(data.codeUnitAt(++i));
      } else {
        out.add(u >= 0xD800 && u <= 0xDFFF ? 0xFFFD : u);
      }
    }
    return String.fromCharCodes(out);
  }

  static bool _isLow(int u) => u >= 0xDC00 && u <= 0xDFFF;

  static bool _isHigh(int u) => u >= 0xD800 && u <= 0xDBFF;

  // ---- JSON and LSP: one writer, so the output is byte-identical in every language ----

  static void _escape(StringBuffer out, String text) {
    out.write('"');
    for (final c in text.codeUnits) {
      switch (c) {
        case 0x22:
          out.write('\\"');
        case 0x5C:
          out.write('\\\\');
        case 8:
          out.write('\\b');
        case 9:
          out.write('\\t');
        case 10:
          out.write('\\n');
        case 12:
          out.write('\\f');
        case 13:
          out.write('\\r');
        default:
          if (c < 0x20) {
            out.write('\\u${c.toRadixString(16).padLeft(4, '0')}');
          } else {
            out.writeCharCode(c);
          }
      }
    }
    out.write('"');
  }

  /// Values: null, int, String, Map (an ordered object) and List (an array).
  static void _dump(StringBuffer out, Object? value, bool pretty, int level) {
    switch (value) {
      case null:
        out.write('null');
        return;
      case int number:
        out.write(number);
        return;
      case String text:
        _escape(out, text);
        return;
    }

    final isObject = value is Map;
    final items = isObject ? (value as Map<String, Object?>).entries.toList() : (value as List<Object?>);
    out.write(isObject ? '{' : '[');
    if (items.isEmpty) {
      out.write(isObject ? '}' : ']');
      return;
    }
    for (var i = 0; i < items.length; i++) {
      if (i > 0) {
        out.write(',');
      }
      if (pretty) {
        out.write('\n${' ' * (2 * (level + 1))}');
      }
      if (isObject) {
        final entry = items[i] as MapEntry<String, Object?>;
        _escape(out, entry.key);
        out.write(pretty ? ': ' : ':');
        _dump(out, entry.value, pretty, level + 1);
      } else {
        _dump(out, items[i], pretty, level + 1);
      }
    }
    if (pretty) {
      out.write('\n${' ' * (2 * level)}');
    }
    out.write(isObject ? '}' : ']');
  }

  static String _dumpValue(Object? value, bool pretty) {
    final out = StringBuffer();
    _dump(out, value, pretty, 0);
    return out.toString();
  }

  static Map<String, Object?> _positionObject(Position p) => {'offset': p.offset, 'line': p.line, 'column': p.column};

  static Map<String, Object?>? _foundObject(Found? f) => f == null ? null : {'symbol': f.symbol, 'text': f.text};

  static List<Object?> _hintsList(Diagnostic d) => [
        for (final h in d.hints) {'kind': h.kind, 'message': h.message, 'replacement': h.replacement},
      ];

  static Map<String, Object?> _jsonObject(Diagnostic d) => {
        'severity': d.severity,
        'code': d.code,
        'message': d.message,
        'label': d.label,
        'source': d.source,
        'range': d.range == null
            ? null
            : {'start': _positionObject(d.range!.start), 'end': _positionObject(d.range!.end)},
        'found': _foundObject(d.found),
        'expected': List<Object?>.of(d.expected),
        'hints': _hintsList(d),
      };

  static Map<String, Object?> _lspObject(Diagnostic d, String tool) {
    Map<String, Object?> start = {'line': 0, 'character': 0};
    Map<String, Object?> end = {'line': 0, 'character': 0};
    final r = d.range;
    if (r != null) {
      start = {'line': r.start.line - 1, 'character': r.start.column - 1};
      end = {'line': r.end.line - 1, 'character': r.end.column - 1};
    }
    return {
      'range': {'start': start, 'end': end},
      'severity': 1,
      'code': d.code,
      'source': tool,
      'message': d.message,
      'data': {
        'file': d.source,
        'label': d.label,
        'found': _foundObject(d.found),
        'expected': List<Object?>.of(d.expected),
        'hints': _hintsList(d),
      },
    };
  }

  /// One diagnostic as a JSON object: severity code message label source range found expected hints.
  static String renderJson(Diagnostic diagnostic, {bool pretty = false}) => _dumpValue(_jsonObject(diagnostic), pretty);

  /// A JSON array of [renderJson] objects (`[]` for none).
  static String renderJsonList(Iterable<Diagnostic> diagnostics, {bool pretty = false}) =>
      _dumpValue(diagnostics.map(_jsonObject).toList(), pretty);

  /// One diagnostic as a Language Server Protocol Diagnostic object (0-based range, severity 1 = Error).
  static String renderLsp(Diagnostic diagnostic, {bool pretty = false, String tool = 'kessels-gold'}) =>
      _dumpValue(_lspObject(diagnostic, tool), pretty);

  /// The `diagnostics` array of textDocument/publishDiagnostics.
  static String renderLspList(Iterable<Diagnostic> diagnostics, {bool pretty = false, String tool = 'kessels-gold'}) =>
      _dumpValue(diagnostics.map((d) => _lspObject(d, tool)).toList(), pretty);

  static String _symbolName(Grammar grammar, int symbol) =>
      grammar.kindOf(symbol) == SymbolKind.eof ? 'end of input' : '`${grammar.nameOf(symbol)}`';

  static String _list(List<String> names) {
    if (names.length == 1) {
      return names[0];
    }
    if (names.length <= _maxListed) {
      return '${names.sublist(0, names.length - 1).join(', ')} or ${names.last}';
    }
    return 'one of ${names.sublist(0, _maxListed).join(', ')} or ${names.length - _maxListed} more';
  }

  static String _quote(String data) {
    final body = StringBuffer();
    final shown = data.length < _maxFoundUnits ? data.length : _maxFoundUnits;
    for (var i = 0; i < shown; i++) {
      final unit = data.codeUnitAt(i);
      if (unit >= 32 && unit <= 126) {
        body.writeCharCode(unit);
      } else {
        body.write('[${unit.toRadixString(16).toUpperCase().padLeft(4, '0')}]');
      }
    }
    return '`$body${data.length > _maxFoundUnits ? '...' : ''}`';
  }

  /// [start, end) of the 1-based line; the end excludes the line break.
  static (int, int) _lineBounds(String units, int line) {
    var start = 0;
    var current = 1;
    for (var index = 0; current < line && index < units.length; index++) {
      final unit = units.codeUnitAt(index);
      if (unit == 10 || (unit == 13 && index + 1 < units.length && units.codeUnitAt(index + 1) != 10)) {
        current++;
        start = index + 1;
      }
    }
    var end = start;
    while (end < units.length && units.codeUnitAt(end) != 10 && units.codeUnitAt(end) != 13) {
      end++;
    }
    return (start, end);
  }

  static int _width(String units, int index, int start) {
    final unit = units.codeUnitAt(index);
    if (unit == 9) {
      return 4;
    }
    return _isLow(unit) && index > start && _isHigh(units.codeUnitAt(index - 1)) ? 0 : 1;
  }

  static String _display(String units, int start, int end) {
    final shown = <int>[];
    for (var i = start; i < end; i++) {
      final unit = units.codeUnitAt(i);
      if (unit == 9) {
        shown.addAll(const [32, 32, 32, 32]);
      } else {
        shown.add(unit < 32 || unit == 127 ? 63 : unit);
      }
    }
    return String.fromCharCodes(shown);
  }

  static String _numbered(int number, int gutter, String row) =>
      '${number.toString().padLeft(gutter)} |${row.isEmpty ? '' : ' $row'}';

  static List<String> _snippet(String units, int line, int column, int length, String label, String sourceName) {
    final (start, end) = _lineBounds(units, line);
    final first = _max(start, _min(start + column - 1, end));
    final last = _max(first, _min(first + length, end));
    var offset = 0;
    for (var i = start; i < first; i++) {
      offset += _width(units, i, start);
    }
    var span = 0;
    for (var i = first; i < last; i++) {
      span += _width(units, i, start);
    }
    span = _max(1, span);
    final gutter = line.toString().length;
    final pad = ' ' * gutter;

    final lines = <String>['$pad--> $sourceName:$line:$column', '$pad |'];
    if (line > 1) {
      final (previousStart, previousEnd) = _lineBounds(units, line - 1);
      lines.add(_numbered(line - 1, gutter, _display(units, previousStart, previousEnd)));
    }
    lines.add(_numbered(line, gutter, _display(units, start, end)));
    lines.add('$pad | ${' ' * offset}${'^' * span} $label');
    return lines;
  }

  static int _min(int a, int b) => a < b ? a : b;

  static int _max(int a, int b) => a > b ? a : b;
}
