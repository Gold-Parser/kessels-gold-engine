// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import 'charset.dart';
import 'enums.dart';

/// Grammar.SymbolArray[] item.
final class Symbol {
  const Symbol(this.kind, this.name);

  final SymbolKind kind;
  final String name;
}

/// Grammar.DfaArray[].Edges[] item.
final class DfaEdge {
  const DfaEdge(this.targetState, this.characterSet);

  final int targetState;
  final CharSet characterSet;
}

/// Grammar.DfaArray[] item. [acceptSymbol] is -1 when the state is not accepting.
final class DfaState {
  const DfaState(this.acceptSymbol, this.edges);

  final int acceptSymbol;
  final List<DfaEdge> edges;

  bool get isAccepting => acceptSymbol >= 0;

  /// First edge whose character set contains [unit], or null.
  DfaEdge? findEdge(int unit) {
    for (final edge in edges) {
      if (edge.characterSet.contains(unit)) {
        return edge;
      }
    }
    return null;
  }
}

/// Grammar.RuleArray[] item.
final class Rule {
  const Rule(this.head, this.symbols, this.description);

  final int head;
  final List<int> symbols;
  final String description;
}

/// Grammar.LalrArray[].Actions[] item.
final class LalrAction {
  const LalrAction(this.entry, this.kind, this.target);

  final int entry;
  final ActionKind kind;
  final int target;
}

/// Grammar.LalrArray[] item.
final class LalrState {
  const LalrState(this.actions);

  final List<LalrAction> actions;

  /// First action registered for [symbol], or null.
  LalrAction? findAction(int symbol) {
    for (final action in actions) {
      if (action.entry == symbol) {
        return action;
      }
    }
    return null;
  }
}

/// GOLD grammar tables, immutable once built. [caseSensitive] is kept for parity but unused, as in C.
final class Grammar {
  Grammar(this.caseSensitive, this.initialSymbol, this.initialDfaState, this.initialLalrState, this.symbols,
      this.rules, this.dfaStates, this.lalrStates);

  /// Symbol index 0 is EOF by GOLD convention.
  static const int eofSymbol = 0;

  /// Symbol index 1 is Error by GOLD convention.
  static const int errorSymbol = 1;

  final bool caseSensitive;
  final int initialSymbol;
  final int initialDfaState;
  final int initialLalrState;
  final List<Symbol> symbols;
  final List<Rule> rules;
  final List<DfaState> dfaStates;
  final List<LalrState> lalrStates;

  SymbolKind kindOf(int symbol) => symbols[symbol].kind;

  String nameOf(int symbol) => symbols[symbol].name;
}
