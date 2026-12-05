// Lexer-only and chunked access to the tokenizer (comments and white space handled).
// Added on top of the Kessels engine port; the layout is identical in every language port.
// The parser itself reads its tokens through this class, so both always agree.
import 'dfa_tokenizer.dart';
import 'enums.dart';
import 'flat_tables.dart';
import 'grammar.dart';
import 'parse_result.dart';
import 'token.dart';
import 'utf16_text.dart';

/// Yields the significant terminals of an input: no tree, no LALR machine.
/// White space and comments (nested block comments and line comments) are skipped exactly like the parser does.
/// After EOF the EOF token is returned again on every call. A lexical error does not stop the lexer; it continues
/// behind the character.
final class Lexer {
  Lexer(Grammar grammar, Utf16Text text) : this.withTables(FlatTables(grammar), text);

  Lexer.withTables(FlatTables tables, Utf16Text text, [ParseTrace? trace])
      : this._(tables, DfaTokenizer.withTables(tables, text), trace, false);

  Lexer._(this._tables, this._tokenizer, this._trace, this._streaming);

  /// A lexer that receives its input in pieces: [feed] chunks, then [finish]. A token is only returned when it is
  /// certain that more input cannot change it, so the token stream (symbols, text, line, column, offsets) is identical
  /// for every way of cutting the input.
  factory Lexer.streaming(FlatTables tables, [ParseTrace? trace]) => Lexer._(
      tables, DfaTokenizer.continued(tables, Utf16Text.fromString(''), 1, 1, 0, false), trace, true);

  final FlatTables _tables;
  final ParseTrace? _trace;
  final bool _streaming;
  final List<Token> _comments = [];
  DfaTokenizer _tokenizer;
  bool _skippingLine = false;

  /// Outcome of the last [next].
  LexStatus status = LexStatus.ok;

  /// The token of the last error status, otherwise null.
  Token? errorToken;

  int get line => _tokenizer.line;

  int get column => _tokenizer.column;

  int get offset => _tokenizer.offset;

  /// Appends input (streaming lexers only). Chunks may split tokens, surrogate pairs and CR LF.
  void feed(String chunk) {
    if (!_streaming) {
      throw StateError('feed() needs a lexer created with Lexer.streaming()');
    }
    final old = _tokenizer;
    if (old.isComplete) {
      throw StateError('feed() after finish()');
    }
    _tokenizer = DfaTokenizer.continued(
        _tables, Utf16Text.fromString(old.remaining + chunk), old.line, old.column, old.offset, false);
  }

  /// Declares the input complete (streaming lexers only).
  void finish() {
    if (_streaming) {
      _tokenizer.setComplete();
    }
  }

  /// The next significant token, or null when the status is [LexStatus.needMore].
  Token? next() {
    final grammar = _tables.grammar;
    while (true) {
      if (_skippingLine) {
        if (!_tokenizer.skipLineComment()) {
          status = LexStatus.needMore;
          return null;
        }
        _skippingLine = false;
      }

      final token = _tokenizer.nextToken();
      if (token == null) {
        status = LexStatus.needMore;
        return null;
      }
      final kind = grammar.kindOf(token.symbol);

      if (_comments.isNotEmpty) {
        switch (kind) {
          case SymbolKind.commentStart:
            _comments.add(token);
          case SymbolKind.commentEnd:
            _comments.removeLast();
          case SymbolKind.eof:
            final start = _comments.last;
            _comments.clear();
            return _fail(LexStatus.commentError, start);
          default:
            break;
        }
        continue;
      }

      switch (kind) {
        case SymbolKind.commentStart:
          _trace?.write('Parse: skipping comment.');
          _comments.add(token);
        case SymbolKind.commentLine:
          _skippingLine = true;
        case SymbolKind.error:
          return _fail(LexStatus.lexicalError, token);
        case SymbolKind.whiteSpace:
          break;
        case SymbolKind.nonTerminal:
          _trace?.write("Error: tokenizer returned SYMBOLNONTERMINAL '${token.data}'.");
          return _fail(LexStatus.tokenError, token);
        default:
          status = LexStatus.ok;
          return token;
      }
    }
  }

  /// Terminals until EOF (not yielded), an error or, when streaming, the end of the fed input. Afterwards [status] tells
  /// which of those happened; iterating again continues.
  Iterable<Token> get tokens sync* {
    final grammar = _tables.grammar;
    while (true) {
      final token = next();
      if (token == null || status != LexStatus.ok || grammar.kindOf(token.symbol) == SymbolKind.eof) {
        return;
      }
      yield token;
    }
  }

  Token _fail(LexStatus failure, Token token) {
    status = failure;
    errorToken = token;
    return token;
  }
}
