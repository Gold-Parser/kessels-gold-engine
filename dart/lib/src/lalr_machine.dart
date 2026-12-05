// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import 'enums.dart';
import 'flat_tables.dart';
import 'grammar.dart';
import 'parse_result.dart';
import 'token.dart';

/// Outcome of [LalrMachine.feed].
enum LalrStep { shift, goto_, accept, syntaxError }

final class _Entry {
  _Entry(this.token, this.stateBeforeShift);

  final Token token;
  final int stateBeforeShift;
}

/// LALR(1) action-table walker with its parse stack (C: ParseToken, made iterative).
final class LalrMachine {
  LalrMachine(this._tables, this._grammar, this._trimReductions, this._trace)
      : state = _grammar.initialLalrState,
        _startState = _grammar.initialLalrState;

  final FlatTables _tables;
  final Grammar _grammar;
  final bool _trimReductions;
  final ParseTrace? _trace;
  final List<_Entry> _stack = [];

  // Journal for exact error reporting: while one token is fed, every pop below the stack height that
  // existed when feed() started is remembered (_low = lowest height reached).
  final List<int> _journal = [];
  int _startState;
  int _low = 0;

  /// The current LALR state.
  int state;

  /// Number of entries on the parse stack.
  int get height => _stack.length;

  /// Token on top of the parse stack, or null when the stack is empty.
  Token? get top => _stack.isEmpty ? null : _stack.last.token;

  /// LALR state stack (bottom to top, ending with the current state) as it was when the last [feed] started, i.e. before
  /// that token triggered any reductions.
  List<int> errorStack() {
    final states = <int>[];
    for (var i = 0; i < _low; i++) {
      states.add(_stack[i].stateBeforeShift);
    }
    for (var i = _journal.length - 1; i >= 0; i--) {
      states.add(_journal[i]);
    }
    states.add(_startState);
    return states;
  }

  /// Dry run: would terminal [symbol] be accepted from this state stack? Works on a copy of [states] (bottom to top);
  /// only states are needed, no tokens.
  static bool accepts(Grammar grammar, List<int> states, int symbol) {
    final stack = List<int>.of(states);
    for (var guard = 0; guard < 10000; guard++) {
      // guards against cyclic (malformed) tables
      final action = grammar.lalrStates[stack.last].findAction(symbol);
      if (action == null) {
        return false;
      }
      if (action.kind != ActionKind.reduce) {
        return true; // shift or accept
      }
      final rule = grammar.rules[action.target];
      final count = rule.symbols.length;
      if (stack.length <= count) {
        return false;
      }
      stack.length -= count;
      final go = grammar.lalrStates[stack.last].findAction(rule.head);
      if (go == null || (go.kind != ActionKind.shift && go.kind != ActionKind.goto_)) {
        return false;
      }
      stack.add(go.target);
    }
    return false;
  }

  /// Dry run: would the terminal [symbol] be accepted if the stack were cut to [cut] entries? Reductions are followed on
  /// a virtual stack; nothing is changed.
  bool acceptsAt(int cut, int symbol) {
    final now = _stack.length;
    int stateAt(int i) => i < now ? _stack[i].stateBeforeShift : state;
    var baseHeight = cut;
    final extra = <int>[];
    for (var guard = 0; guard < 10000; guard++) {
      final topState = extra.isNotEmpty ? extra.last : stateAt(baseHeight);
      final cell = _tables.lalrCell(topState, symbol);
      if (cell == 0) {
        return false;
      }
      if ((cell & 7) != ActionKind.reduce.value) {
        return true; // shift or accept
      }
      final rule = _grammar.rules[cell >> 3];
      var pops = rule.symbols.length;
      while (pops > 0 && extra.isNotEmpty) {
        extra.removeLast();
        pops--;
      }
      if (pops > baseHeight) {
        return false;
      }
      baseHeight -= pops;
      final go = _tables.lalrCell(extra.isNotEmpty ? extra.last : stateAt(baseHeight), rule.head);
      final goKind = go & 7;
      if (go == 0 || (goKind != ActionKind.shift.value && goKind != ActionKind.goto_.value)) {
        return false;
      }
      extra.add(go >> 3);
    }
    return false;
  }

  /// Pops the parse stack down to [cut] entries (the discarded tokens are dropped).
  void truncate(int cut) {
    if (cut < _stack.length) {
      state = _stack[cut].stateBeforeShift;
      _stack.length = cut;
    }
  }

  /// Remembers the state of the entry about to be popped when it lies below the lowest height so far.
  void _journalPop() {
    if (_stack.length <= _low) {
      _low = _stack.length - 1;
      _journal.add(_stack.last.stateBeforeShift);
    }
  }

  LalrStep feed(Token input) {
    _startState = state;
    _low = _stack.length;
    _journal.clear();
    while (true) {
      final cell = _tables.lalrCell(state, input.symbol);
      if (cell == 0) {
        _trace?.write('LALR Syntax error: symbol ${input.symbol} not found in LALR table $state.');
        return LalrStep.syntaxError;
      }

      final target = cell >> 3;
      switch (cell & 7) {
        case 4: // accept
          _trace?.write('LALR Accept: Target=$target');
          return LalrStep.accept;
        case 1: // shift
          return _advance(input, target, true);
        case 3: // goto
          return _advance(input, target, false);
        case 2: // reduce
          if (!_reduce(input, target)) {
            return LalrStep.syntaxError;
          }
        default:
          return LalrStep.syntaxError;
      }
    }
  }

  LalrStep _advance(Token token, int target, bool shift) {
    final previous = state;
    state = target;
    _trace?.write('${shift ? 'LALR Shift' : 'LALR Goto'}: Lalr=$state');
    _stack.add(_Entry(token, previous));
    return shift ? LalrStep.shift : LalrStep.goto_;
  }

  /// Applies the goto for a non-terminal token; false when the tables have no such action.
  bool _stepNonTerminal(Token token) {
    final cell = _tables.lalrCell(state, token.symbol);
    final kind = cell & 7;
    if (cell == 0 || (kind != ActionKind.goto_.value && kind != ActionKind.shift.value)) {
      return false;
    }
    _advance(token, cell >> 3, kind == ActionKind.shift.value);
    return true;
  }

  bool _reduce(Token input, int ruleIndex) {
    final rule = _grammar.rules[ruleIndex];
    _trace?.write('LALR Reduce: Lalr=$state TargetRule=${_describe(rule.head)} ==> ${rule.description}');
    final symbols = rule.symbols;

    if (_trimReductions && symbols.length == 1 && _grammar.kindOf(symbols[0]) == SymbolKind.nonTerminal) {
      _trace?.write('LALR TrimReduction.');
      if (_stack.isEmpty) {
        return false;
      }
      _journalPop();
      final top = _stack.removeLast();
      state = top.stateBeforeShift;
      top.token.symbol = rule.head;
      return _stepNonTerminal(top.token);
    }

    final count = symbols.length;
    if (_stack.length < count) {
      return false;
    }
    final reduction = Token.reduction(ruleIndex, rule.head, count, input.line, input.column, input.offset);
    for (var i = count; i > 0; i--) {
      _journalPop();
      final popped = _stack.removeLast();
      _tracePop(popped, symbols[i - 1]);
      reduction.children[i - 1] = popped.token;
      state = popped.stateBeforeShift;
      if (i == count) {
        reduction.endLine = popped.token.endLine;
        reduction.endColumn = popped.token.endColumn;
        reduction.endOffset = popped.token.endOffset;
      }
      reduction.line = popped.token.line;
      reduction.column = popped.token.column;
      reduction.offset = popped.token.offset;
    }
    _trace?.write('Calling Lalr 1: Lalr=$state Symbol=${_describe(rule.head)}');
    if (!_stepNonTerminal(reduction)) {
      return false;
    }
    _trace?.write('Calling Lalr 2: Lalr=$state Symbol=${_describe(input.symbol)}');
    return true;
  }

  void _tracePop(_Entry popped, int ruleSymbol) {
    final trace = _trace;
    if (trace == null) {
      return;
    }
    final data = popped.token.data;
    final value = data != null ? " Value='$data'" : '';
    trace.write('  + Symbol=${_describe(popped.token.symbol)} RuleSymbol=${_describe(ruleSymbol)}$value Lalr=${popped.stateBeforeShift}');
  }

  String _describe(int symbol) => '${_grammar.nameOf(symbol)}[$symbol]';
}
