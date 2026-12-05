// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
module gold.engine.lalr;

import std.format : format;

import gold.engine.enums;
import gold.engine.flat;
import gold.engine.grammar;
import gold.engine.result;
import gold.engine.token;

/// Outcome of `LalrMachine.feed`.
enum LalrStep { shift, goto_, accept, syntaxError }

/// LALR(1) action-table walker with its parse stack (C: ParseToken, made iterative).
final class LalrMachine
{
    private struct StackEntry
    {
        Token token;
        int stateBeforeShift;
    }

    private Grammar _grammar;
    private FlatTables _tables;
    private bool _trimReductions;
    private IParseTrace _trace;
    private StackEntry[] _stack;
    private size_t _height;
    private int _state;

    // Journal for exact error reporting: while one token is fed, every pop below the stack height that
    // existed when feed() started is remembered (_low = lowest height reached).
    private int[] _journal;
    private int _startState;
    private size_t _low;

    this(FlatTables tables, Grammar grammar, bool trimReductions, IParseTrace trace)
    {
        _tables = tables;
        _grammar = grammar;
        _trimReductions = trimReductions;
        _trace = trace;
        _state = grammar.initialLalrState;
        _startState = _state;
    }

    /// LALR state stack (bottom to top, ending with the current state) as it was when the last `feed` started,
    /// i.e. before that token triggered any reductions.
    int[] errorStack() const
    {
        auto states = new int[](_low + _journal.length + 1);
        size_t n = 0;
        foreach (i; 0 .. _low)
        {
            states[n++] = _stack[i].stateBeforeShift;
        }
        foreach_reverse (state; _journal)
        {
            states[n++] = state;
        }
        states[n] = _startState;
        return states;
    }

    /// Dry run: would terminal `symbol` be accepted from this state stack? Works on a copy of `states`
    /// (bottom to top); only states are needed, no tokens.
    static bool accepts(const Grammar grammar, const(int)[] states, int symbol)
    {
        int[] stack = states.dup;
        foreach (guard; 0 .. 10_000) // guards against cyclic (malformed) tables
        {
            const action = grammar.lalrStates[stack[$ - 1]].findAction(symbol);
            if (action is null)
            {
                return false;
            }
            if (action.kind != ActionKind.reduce)
            {
                return true; // shift or accept
            }
            const rule = grammar.rules[action.target];
            size_t count = rule.symbols.length;
            if (stack.length <= count)
            {
                return false;
            }
            stack.length = stack.length - count;
            const go = grammar.lalrStates[stack[$ - 1]].findAction(rule.head);
            if (go is null || (go.kind != ActionKind.shift && go.kind != ActionKind.goto_))
            {
                return false;
            }
            stack ~= go.target;
        }
        return false;
    }

    /// Number of entries on the parse stack.
    size_t height() const @property
    {
        return _height;
    }

    /// Dry run: would the terminal `symbol` be accepted if the stack were cut to `cut` entries? Reductions are
    /// followed on a virtual stack; nothing is changed.
    bool acceptsAt(size_t cut, int symbol) const
    {
        size_t now = _height;
        int stateAt(size_t i) { return i < now ? _stack[i].stateBeforeShift : _state; }
        size_t baseHeight = cut;
        int[] extra;
        foreach (guard; 0 .. 10_000) // guards against cyclic (malformed) tables
        {
            int top = extra.length > 0 ? extra[$ - 1] : stateAt(baseHeight);
            int cell = _tables.lalrCell(top, symbol);
            if (cell == 0)
            {
                return false;
            }
            if (cast(ActionKind)(cell & 7) != ActionKind.reduce)
            {
                return true; // shift or accept
            }
            const rule = _grammar.rules[cell >> 3];
            size_t pops = rule.symbols.length;
            while (pops > 0 && extra.length > 0)
            {
                extra.length = extra.length - 1;
                pops--;
            }
            if (pops > baseHeight)
            {
                return false;
            }
            baseHeight -= pops;
            int go = _tables.lalrCell(extra.length > 0 ? extra[$ - 1] : stateAt(baseHeight), rule.head);
            auto goKind = cast(ActionKind)(go & 7);
            if (go == 0 || (goKind != ActionKind.shift && goKind != ActionKind.goto_))
            {
                return false;
            }
            extra ~= go >> 3;
        }
        return false;
    }

    /// Pops the parse stack down to `cut` entries (the discarded tokens are dropped).
    void truncate(size_t cut)
    {
        if (cut < _height)
        {
            _state = _stack[cut].stateBeforeShift;
            _height = cut;
        }
    }

    /// Remembers the state of the entry about to be popped when it lies below the lowest height so far.
    private void journalPop()
    {
        if (_height <= _low)
        {
            _low = _height - 1;
            _journal ~= _stack[_height - 1].stateBeforeShift;
        }
    }

    int state() const @property
    {
        return _state;
    }

    /// Token on top of the parse stack, or null when the stack is empty.
    Token top() @property
    {
        return _height == 0 ? null : _stack[_height - 1].token;
    }

    LalrStep feed(Token input)
    {
        _startState = _state;
        _low = _height;
        _journal.length = 0;
        assumeSafeAppend(_journal);
        while (true)
        {
            int cell = _tables.lalrCell(_state, input.symbol);
            if (cell == 0)
            {
                if (_trace !is null)
                {
                    _trace.write(format("LALR Syntax error: symbol %d not found in LALR table %d.", input.symbol, _state));
                }
                return LalrStep.syntaxError;
            }

            int target = cell >> 3;
            final switch (cast(ActionKind)(cell & 7))
            {
                case ActionKind.accept:
                    if (_trace !is null)
                    {
                        _trace.write(format("LALR Accept: Target=%d", target));
                    }
                    return LalrStep.accept;
                case ActionKind.shift:
                    return advance(input, target, true);
                case ActionKind.goto_:
                    return advance(input, target, false);
                case ActionKind.reduce:
                    if (!reduce(input, target))
                    {
                        return LalrStep.syntaxError;
                    }
                    break;
            }
        }
    }

    private LalrStep advance(Token token, int target, bool shift)
    {
        int previous = _state;
        _state = target;
        if (_trace !is null)
        {
            _trace.write(format("%s: Lalr=%d", shift ? "LALR Shift" : "LALR Goto", _state));
        }
        push(StackEntry(token, previous));
        return shift ? LalrStep.shift : LalrStep.goto_;
    }

    private void push(StackEntry entry)
    {
        if (_height == _stack.length)
        {
            _stack.length = _height < 16 ? 16 : _height * 2;
        }
        _stack[_height++] = entry;
    }

    /// Applies the goto for a non-terminal token; false when the tables have no such action.
    private bool stepNonTerminal(Token token)
    {
        int cell = _tables.lalrCell(_state, token.symbol);
        auto kind = cast(ActionKind)(cell & 7);
        if (cell == 0 || (kind != ActionKind.goto_ && kind != ActionKind.shift))
        {
            return false;
        }
        advance(token, cell >> 3, kind == ActionKind.shift);
        return true;
    }

    private bool reduce(Token input, int ruleIndex)
    {
        const rule = _grammar.rules[ruleIndex];
        if (_trace !is null)
        {
            _trace.write(format("LALR Reduce: Lalr=%d TargetRule=%s ==> %s", _state, describe(rule.head), rule.description));
        }
        const symbols = rule.symbols;

        if (_trimReductions && symbols.length == 1 && _grammar.kindOf(symbols[0]) == SymbolKind.nonTerminal)
        {
            if (_trace !is null)
            {
                _trace.write("LALR TrimReduction.");
            }
            if (_height == 0)
            {
                return false;
            }
            journalPop();
            auto top = _stack[_height - 1];
            _height--;
            _state = top.stateBeforeShift;
            top.token.setSymbol(rule.head);
            return stepNonTerminal(top.token);
        }

        int count = cast(int) symbols.length;
        if (_height < count)
        {
            return false;
        }
        auto reduction = Token.reduction(ruleIndex, rule.head, count, input.line, input.column, input.offset);
        for (int i = count; i > 0; i--)
        {
            journalPop();
            auto popped = _stack[_height - 1];
            _height--;
            tracePop(popped, symbols[i - 1]);
            reduction.setChild(i - 1, popped.token);
            _state = popped.stateBeforeShift;
            if (i == count)
            {
                reduction.setEnd(popped.token);
            }
            reduction.setStart(popped.token);
        }
        if (_trace !is null)
        {
            _trace.write(format("Calling Lalr 1: Lalr=%d Symbol=%s", _state, describe(rule.head)));
        }
        if (!stepNonTerminal(reduction))
        {
            return false;
        }
        if (_trace !is null)
        {
            _trace.write(format("Calling Lalr 2: Lalr=%d Symbol=%s", _state, describe(input.symbol)));
        }
        return true;
    }

    private void tracePop(StackEntry popped, int ruleSymbol)
    {
        if (_trace is null)
        {
            return;
        }
        string value = popped.token.hasData ? " Value='" ~ popped.token.dataText ~ "'" : "";
        _trace.write(format("  + Symbol=%s RuleSymbol=%s%s Lalr=%d", describe(popped.token.symbol), describe(ruleSymbol),
            value, popped.stateBeforeShift));
    }

    private string describe(int symbol) const
    {
        return format("%s[%d]", _grammar.nameOf(symbol), symbol);
    }
}
