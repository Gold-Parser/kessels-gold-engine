// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/// Parser output node: a terminal ([reductionRule] == -1) or a reduction with children.
/// [line]/[column] are 1-based and mark the first unit. [offset]/[endOffset] are UTF-16 code-unit indexes from the start
/// of the input (end exclusive); [endLine]/[endColumn] is the position just after the last unit. A reduction spans
/// its first to its last child (an empty reduction sits at the lookahead).
final class Token {
  static const int terminalRule = -1;

  Token.terminal(this.symbol, this.data, this.line, this.column,
      [this.offset = 0, int? endLine, int? endColumn, this.endOffset = 0])
      : reductionRule = terminalRule,
        children = const [],
        endLine = endLine ?? line,
        endColumn = endColumn ?? column;

  /// A reduction that initially sits at the lookahead (an empty reduction keeps that position).
  Token.reduction(this.reductionRule, this.symbol, int childCount, int line, int column, int offset)
      : children = List<Token?>.filled(childCount, null).cast<Token>(),
        data = null,
        line = line,
        column = column,
        offset = offset,
        endLine = line,
        endColumn = column,
        endOffset = offset;

  final int reductionRule;
  final List<Token> children;

  /// Symbol index (a trimmed reduction changes it to the head of the rule that trimmed it).
  int symbol;

  /// The text of a terminal; null for reductions and EOF.
  final String? data;

  int line;
  int column;

  /// UTF-16 code-unit index of the first unit.
  int offset;

  /// Line of the position just after the last unit.
  int endLine;

  /// Column of the position just after the last unit.
  int endColumn;

  /// UTF-16 code-unit index just after the last unit.
  int endOffset;

  bool get isReduction => reductionRule >= 0;
}
