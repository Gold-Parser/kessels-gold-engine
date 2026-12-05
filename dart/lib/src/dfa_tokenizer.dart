// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import 'flat_tables.dart';
import 'grammar.dart';
import 'token.dart';
import 'utf16_text.dart';

/// Longest-match DFA scanner (C: RetrieveToken / ReadString) that also tracks line and column.
final class DfaTokenizer {
  /// Compiles the flat tables itself; prefer [DfaTokenizer.withTables] when scanning many texts.
  DfaTokenizer(Grammar grammar, Utf16Text text) : this.withTables(FlatTables(grammar), text);

  DfaTokenizer.withTables(FlatTables tables, Utf16Text text) : this.continued(tables, text, 1, 1, 0, true);

  /// Continues a chunked input: [line], [column] and [offset] give the position of the first unit of [text]. With
  /// [complete] false more input may follow, so a token touching the end of the text is not decided yet and
  /// [nextToken] returns null.
  DfaTokenizer.continued(this._tables, this._text, this.line, this.column, int offset, this._complete) : _base = offset;

  final FlatTables _tables;
  final Utf16Text _text;
  final int _base;
  int _position = 0;
  bool _complete;

  int line;
  int column;

  /// Absolute index (UTF-16 units) of the next unit to read.
  int get offset => _base + _position;

  /// True once no more input follows.
  bool get isComplete => _complete;

  /// Declares that no more input follows (see the constructor).
  void setComplete() => _complete = true;

  /// The units that have not been consumed yet.
  String get remaining => _text.slice(_position, _text.length - _position);

  /// Scans the next terminal. EOF has symbol 0 and no data; unknown input yields a 1-unit Error token.
  /// Returns null when a chunked input must grow before the token can be decided.
  Token? nextToken() {
    final startLine = line;
    final startColumn = column;
    final s = _text.units;
    final length = s.length;
    if (_position >= length) {
      return _complete
          ? Token.terminal(Grammar.eofSymbol, null, startLine, startColumn, offset, startLine, startColumn, offset)
          : null;
    }

    var dfa = _tables.initialDfaState;
    var scanned = 0;
    var acceptDfa = -1;
    var acceptLength = 0;
    while (_position + scanned < length) {
      if (_tables.dfaAccept(dfa) >= 0) {
        acceptDfa = dfa;
        acceptLength = scanned;
      }
      final next = _tables.dfaNext(dfa, s.codeUnitAt(_position + scanned));
      if (next < 0) {
        break;
      }
      dfa = next;
      scanned++;
    }

    if (!_complete && _position + scanned >= length) {
      return null; // the match might still grow
    }
    if (_tables.dfaAccept(dfa) >= 0) {
      return _read(_tables.dfaAccept(dfa), scanned, startLine, startColumn);
    }
    if (acceptDfa >= 0) {
      return _read(_tables.dfaAccept(acceptDfa), acceptLength, startLine, startColumn);
    }
    return _read(Grammar.errorSymbol, 1, startLine, startColumn);
  }

  /// Skips the rest of the current line including its terminator (after a line-comment symbol). Returns false when a
  /// chunked input ended before the line break (or right after a CR that might be followed by an LF); the units seen so
  /// far are consumed and the call is repeated after more input arrived.
  bool skipLineComment() {
    final s = _text.units;
    final length = s.length;
    while (_position < length && s.codeUnitAt(_position) != 13 && s.codeUnitAt(_position) != 10) {
      _position++;
    }
    if (!_complete && (_position >= length || (s.codeUnitAt(_position) == 13 && _position + 1 >= length))) {
      return false;
    }
    if (_position < length && s.codeUnitAt(_position) == 13) {
      _position++;
    }
    if (_position < length && s.codeUnitAt(_position) == 10) {
      _position++;
    }
    line++;
    column = 1;
    return true;
  }

  Token _read(int symbol, int count, int startLine, int startColumn) {
    final s = _text.units;
    final length = s.length;
    final start = _position;
    for (var i = 0; i < count; i++) {
      final unit = s.codeUnitAt(_position);
      if (unit == 13 && _position + 1 < length && s.codeUnitAt(_position + 1) != 10) {
        line++;
        column = 0;
      }
      if (unit == 10) {
        line++;
        column = 0;
      }
      _position++;
      column++;
    }
    return Token.terminal(symbol, s.substring(start, start + count), startLine, startColumn, _base + start, line,
        column, _base + _position);
  }
}
