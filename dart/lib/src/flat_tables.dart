// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import 'dart:typed_data';

import 'grammar.dart';

/// Cache-friendly copy of the DFA and LALR tables, compiled once from a [Grammar] (see docs/PERFORMANCE.md).
/// The public Grammar types stay the source of truth; lookups give exactly the same answers as scanning them.
final class FlatTables {
  /// Code units below this value use the per-state lookup row; others scan the edges.
  static const int _asciiLimit = 256;

  /// Dense LALR tables are used up to this many (state x symbol) cells; bigger grammars scan the action lists.
  static const int _maxDenseLalrCells = 4000000;

  FlatTables(this.grammar)
      : _dfaAscii = Int32List(grammar.dfaStates.length * _asciiLimit)..fillRange(0, grammar.dfaStates.length * _asciiLimit, -1),
        _dfaAccept = Int32List(grammar.dfaStates.length),
        _symbolCount = grammar.symbols.length {
    for (var state = 0; state < grammar.dfaStates.length; state++) {
      _dfaAccept[state] = grammar.dfaStates[state].acceptSymbol;
      for (final edge in grammar.dfaStates[state].edges) {
        // first matching edge wins, like the scan
        for (var unit = 0; unit < _asciiLimit; unit++) {
          final cell = state * _asciiLimit + unit;
          if (_dfaAscii[cell] < 0 && edge.characterSet.contains(unit)) {
            _dfaAscii[cell] = edge.targetState;
          }
        }
      }
    }

    final lalrCount = grammar.lalrStates.length;
    if (lalrCount * _symbolCount <= _maxDenseLalrCells) {
      final dense = Int32List(lalrCount * _symbolCount);
      for (var state = 0; state < lalrCount; state++) {
        for (final action in grammar.lalrStates[state].actions) {
          final cell = state * _symbolCount + action.entry;
          if (dense[cell] == 0) {
            dense[cell] = _encode(action); // first action wins
          }
        }
      }
      _lalrDense = dense;
    }
  }

  /// The grammar these tables were compiled from.
  final Grammar grammar;

  final Int32List _dfaAscii;
  final Int32List _dfaAccept;
  final int _symbolCount;
  Int32List? _lalrDense;

  int get initialDfaState => grammar.initialDfaState;

  /// Next DFA state for a code unit, or -1.
  int dfaNext(int state, int unit) {
    if (unit < _asciiLimit) {
      return _dfaAscii[state * _asciiLimit + unit];
    }
    final edge = grammar.dfaStates[state].findEdge(unit);
    return edge == null ? -1 : edge.targetState;
  }

  /// Accepting symbol of a DFA state, or -1.
  int dfaAccept(int state) => _dfaAccept[state];

  /// First action of [state] for [symbol] as `(target << 3) | kind`, or 0 when there is none (same answer as scanning
  /// `LalrState.actions` in order).
  int lalrCell(int state, int symbol) {
    final dense = _lalrDense;
    if (dense != null) {
      return dense[state * _symbolCount + symbol];
    }
    final action = grammar.lalrStates[state].findAction(symbol);
    return action == null ? 0 : _encode(action);
  }

  static int _encode(LalrAction action) => (action.target << 3) | action.kind.value;
}
