// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import 'enums.dart';
import 'flat_tables.dart';
import 'grammar.dart';
import 'lalr_machine.dart';
import 'lexer.dart';
import 'parse_result.dart';
import 'token.dart';
import 'utf16_text.dart';

/// Parser driver (C: Parse). Stateless between calls, so one instance can be reused.
final class Parser {
  Parser(this._grammar) : _tables = FlatTables(_grammar);

  final Grammar _grammar;
  final FlatTables _tables;

  ParseResult parseString(String text, [ParserOptions options = ParserOptions.defaults]) =>
      parse(Utf16Text.fromString(text), options);

  ParseResult parseFile(String path, [ParserOptions options = ParserOptions.defaults]) =>
      parse(Utf16Text.fromFile(path), options);

  ParseResult parse(Utf16Text text, [ParserOptions options = ParserOptions.defaults]) {
    if (text.length == 0) {
      return ParseResult(ParseStatus.accept, null);
    }

    final trace = options.trace;
    final sync = _resolveSyncTokens(options);
    final recover = sync != null;
    final maxErrors = options.maxErrors;
    final lexer = Lexer.withTables(_tables, text, trace);
    final machine = LalrMachine(_tables, _grammar, options.trimReductions, trace);
    final errors = <ParseResult>[];

    ParseResult finish(Token? tree, [bool truncated = false]) => errors[0].withErrors(errors, tree, truncated);

    // Cuts the stack at the deepest entry that accepts `symbol`; false if no entry does.
    bool resync(int symbol) {
      var height = machine.height;
      while (height >= 0 && !machine.acceptsAt(height, symbol)) {
        height--;
      }
      if (height < 0) {
        return false;
      }
      machine.truncate(height);
      return true;
    }

    var skipping = false; // after a syntax error: dropping tokens until a synchronizing token
    Token? token;
    while (true) {
      if (token == null) {
        token = lexer.next()!;
        if (lexer.status != LexStatus.ok) {
          final failure = ParseResult(
              switch (lexer.status) {
                LexStatus.lexicalError => ParseStatus.lexicalError,
                LexStatus.tokenError => ParseStatus.tokenError,
                _ => ParseStatus.commentError,
              },
              token);
          final broken = lexer.status == LexStatus.tokenError;
          token = null;
          if (!recover || broken) {
            if (errors.isNotEmpty) {
              errors.add(failure);
              return finish(null);
            }
            return failure;
          }
          errors.add(failure); // lexical and comment errors: report, drop the token, go on
          if (errors.length >= maxErrors) {
            return finish(null, true);
          }
          continue;
        }
      }
      final symbol = token.symbol;
      final atEnd = _grammar.kindOf(symbol) == SymbolKind.eof;

      if (skipping) {
        // Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts.
        if ((!sync![symbol] && !atEnd) || !resync(symbol)) {
          if (atEnd) {
            return finish(null);
          }
          token = null;
          continue;
        }
        skipping = false;
      }

      trace?.write("Token Read: Lalr=${machine.state} Symbol=${_grammar.nameOf(symbol)}[$symbol] Value='${token.data ?? '(null)'}'");
      final step = machine.feed(token);
      if (step == LalrStep.syntaxError) {
        final failure = ParseResult(ParseStatus.syntaxError, token,
            lalrState: machine.state, lalrStack: machine.errorStack());
        if (!recover) {
          return failure;
        }
        errors.add(failure);
        if (errors.length >= maxErrors) {
          return finish(null, true);
        }
        skipping = true; // the offending token is looked at again: it may be the synchronizing token
        continue;
      }
      token = null;
      if (step == LalrStep.accept) {
        final root = machine.top;
        if (errors.isNotEmpty) {
          return finish(root);
        }
        return ParseResult(ParseStatus.accept, root, tree: recover ? root : null);
      }
    }
  }

  /// Flags of the synchronizing terminals, or null when recovery is off. Unknown names throw.
  List<bool>? _resolveSyncTokens(ParserOptions options) {
    final names = options.syncTokens;
    if (names == null || names.isEmpty) {
      return null;
    }
    final flags = List<bool>.filled(_grammar.symbols.length, false);
    for (final name in names) {
      var index = -1;
      for (var i = 0; i < _grammar.symbols.length; i++) {
        if (_grammar.kindOf(i) == SymbolKind.terminal && _grammar.nameOf(i) == name) {
          index = i;
          break;
        }
      }
      if (index < 0) {
        throw ArgumentError.value(name, 'options.syncTokens', 'unknown synchronizing token: $name');
      }
      flags[index] = true;
    }
    return flags;
  }
}
