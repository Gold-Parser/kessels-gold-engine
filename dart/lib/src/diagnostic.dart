// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/// A position: [offset] is a UTF-16 code-unit index; [line] and [column] are 1-based.
final class Position {
  const Position(this.offset, this.line, this.column);

  final int offset;
  final int line;
  final int column;
}

/// Half-open range of the offending token.
final class SourceRange {
  const SourceRange(this.start, this.end);

  final Position start;
  final Position end;
}

/// The token that was found; [text] is null at the end of input.
final class Found {
  const Found(this.symbol, this.text);

  final String symbol;
  final String? text;
}

/// A suggestion: [kind] is "did-you-mean"; [replacement] would replace the diagnostic's range.
final class Hint {
  const Hint(this.kind, this.message, this.replacement);

  final String kind;
  final String message;
  final String replacement;
}

/// Structured error (see docs/DIAGNOSTICS.md): the data step of `Diagnostics.formatError`. [range], [found] and [label]
/// are null without a token; [expected] holds terminal names (EOF is "EOF") and is empty unless the error is a syntax
/// error. [hints] are suggestions such as "did you mean". [code] is syntax-error, lexical-error, tokenizer-error,
/// comment-error or memory-error. Render it with `Diagnostics.renderText`, `renderJson` or `renderLsp`.
final class Diagnostic {
  const Diagnostic(this.severity, this.code, this.message, this.label, this.source, this.range, this.found,
      this.expected, this.hints);

  final String severity;
  final String code;
  final String message;
  final String? label;
  final String source;
  final SourceRange? range;
  final Found? found;
  final List<String> expected;
  final List<Hint> hints;
}
