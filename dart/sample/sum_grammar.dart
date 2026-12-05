// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import '../lib/kessels_gold_engine.dart';

/// Hand-built tables of the sample "Sum" grammar (see docs/DESIGN.md section 8).
Grammar createSumGrammar() {
  final symbols = [
    const Symbol(SymbolKind.eof, 'EOF'),
    const Symbol(SymbolKind.error, 'Error'),
    const Symbol(SymbolKind.whiteSpace, 'Whitespace'),
    const Symbol(SymbolKind.commentLine, '//'),
    const Symbol(SymbolKind.commentStart, '/*'),
    const Symbol(SymbolKind.commentEnd, '*/'),
    const Symbol(SymbolKind.terminal, 'Number'),
    const Symbol(SymbolKind.terminal, '+'),
    const Symbol(SymbolKind.nonTerminal, 'Expr'),
    const Symbol(SymbolKind.nonTerminal, 'Program'),
  ];

  final digits = CharSet('0123456789');
  final plus = CharSet('+');
  final slash = CharSet('/');
  final star = CharSet('*');
  final whitespace = CharSet('\t\n\v\f\r      　');

  final dfa = [
    DfaState(-1, [DfaEdge(1, digits), DfaEdge(2, plus), DfaEdge(3, whitespace), DfaEdge(4, slash), DfaEdge(7, star)]),
    DfaState(6, [DfaEdge(1, digits)]),
    const DfaState(7, []),
    DfaState(2, [DfaEdge(3, whitespace)]),
    DfaState(-1, [DfaEdge(5, slash), DfaEdge(6, star)]),
    const DfaState(3, []),
    const DfaState(4, []),
    DfaState(-1, [DfaEdge(8, slash)]),
    const DfaState(5, []),
  ];

  const rules = [
    Rule(9, [8], '<Program> ::= <Expr>'),
    Rule(8, [8, 7, 6], '<Expr> ::= <Expr> + Number'),
    Rule(8, [6], '<Expr> ::= Number'),
  ];

  const lalr = [
    LalrState([LalrAction(6, ActionKind.shift, 1), LalrAction(8, ActionKind.goto_, 2), LalrAction(9, ActionKind.goto_, 3)]),
    LalrState([LalrAction(0, ActionKind.reduce, 2), LalrAction(7, ActionKind.reduce, 2)]),
    LalrState([LalrAction(0, ActionKind.reduce, 0), LalrAction(7, ActionKind.shift, 4)]),
    LalrState([LalrAction(0, ActionKind.accept, 0)]),
    LalrState([LalrAction(6, ActionKind.shift, 5)]),
    LalrState([LalrAction(0, ActionKind.reduce, 1), LalrAction(7, ActionKind.reduce, 1)]),
  ];

  return Grammar(true, 9, 0, 0, symbols, rules, dfa, lalr);
}
