// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import 'dart:io';

import 'enums.dart';
import 'token.dart';

/// Sink for the engine's debug messages; one finished line (no newline) per call.
abstract interface class ParseTrace {
  void write(String line);
}

/// Writes trace lines to standard output.
final class ConsoleTrace implements ParseTrace {
  @override
  void write(String line) => stdout.write('$line\n');
}

/// Per-parse options. [trace] may be null (tracing off). [syncTokens] are names of terminals to resynchronize on after
/// a syntax error (error recovery, e.g. ";" and "}"); null or empty = stop at the first error. [maxErrors] stops a
/// recovering parse after that many errors. An unknown name (or a nonterminal) makes `Parser.parse` throw an
/// [ArgumentError].
final class ParserOptions {
  const ParserOptions({this.trimReductions = false, this.trace, this.syncTokens, this.maxErrors = 100});

  static const ParserOptions defaults = ParserOptions();

  final bool trimReductions;
  final ParseTrace? trace;
  final List<String>? syncTokens;
  final int maxErrors;
}

/// Result of a parse. [token] is the root on success, the offending token on error (may be null).
/// [lalrStack] (syntax errors only) is the LALR state stack, bottom to top, before the failing token caused any
/// reduction; see `Diagnostics.exactExpectedSymbols`.
/// With error recovery ([ParserOptions.syncTokens]) [errors] lists every error found, in input order, each as a
/// ParseResult of its own (so `Diagnostics.formatError` works on it); status/token/lalrState/lalrStack then describe the
/// first error. [tree] is the parse tree when the input was parsed to the end (also after recovered errors), otherwise
/// null; [truncated] is true when parsing stopped because `maxErrors` was reached.
final class ParseResult {
  ParseResult(this.status, this.token,
      {this.lalrState = -1, this.lalrStack = const [], this.errors = const [], this.tree, this.truncated = false});

  final ParseStatus status;
  final Token? token;
  final int lalrState;

  /// Never null; empty unless the status is [ParseStatus.syntaxError].
  final List<int> lalrStack;

  /// Every error found with error recovery; empty without recovery.
  final List<ParseResult> errors;

  /// The parse tree, also after recovered errors; null when the parse could not run to the end (or without recovery).
  final Token? tree;

  /// Parsing stopped because `maxErrors` was reached.
  final bool truncated;

  bool get isAccepted => status == ParseStatus.accept;

  /// This result as the first error of [allErrors], with the tree and truncation flag.
  ParseResult withErrors(List<ParseResult> allErrors, Token? tree, bool truncated) => ParseResult(status, token,
      lalrState: lalrState, lalrStack: lalrStack, errors: allErrors, tree: tree, truncated: truncated);
}
