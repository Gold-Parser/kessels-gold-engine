// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/// Kind of a grammar symbol (values match the C SYMBOL* defines).
enum SymbolKind {
  nonTerminal(0),
  terminal(1),
  whiteSpace(2),
  eof(3),
  commentStart(4),
  commentEnd(5),
  commentLine(6),
  error(7);

  const SymbolKind(this.value);

  /// The numeric value of the C define.
  final int value;

  /// The kind with the given numeric value (GOLD template output).
  static SymbolKind fromValue(int value) => values[value];
}

/// Kind of an LALR action (values match the C ACTION* defines).
enum ActionKind {
  shift(1),
  reduce(2),
  goto_(3),
  accept(4);

  const ActionKind(this.value);

  final int value;

  /// The kind with the given numeric value (GOLD template output).
  static ActionKind fromValue(int value) => values[value - 1];
}

/// Outcome of a parse (values match the C PARSE* defines).
enum ParseStatus { accept, lexicalError, tokenError, syntaxError, commentError, memoryError }

/// Outcome of the last [Lexer.next] call.
enum LexStatus {
  /// A terminal, or the EOF token once the input is complete.
  ok,

  /// Chunked input: call `feed` or `finish`, then `next` again.
  needMore,

  /// The token is the unrecognised character.
  lexicalError,

  /// The tables produced a non-terminal (corrupt grammar).
  tokenError,

  /// End of input inside a block comment; the token is the innermost comment start.
  commentError,
}

/// Name of an enum member with a capital first letter ("syntaxError" becomes "SyntaxError"), the spelling every
/// other language port prints.
String pascalName(Enum value) {
  final name = value.name;
  return name.isEmpty ? name : name[0].toUpperCase() + name.substring(1);
}
