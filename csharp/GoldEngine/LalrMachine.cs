// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>Outcome of <see cref="LalrMachine.Feed"/>.</summary>
public enum LalrStep { Shift, Goto, Accept, SyntaxError }

/// <summary>LALR(1) action-table walker with its parse stack (C: ParseToken, made iterative).</summary>
public sealed class LalrMachine
{
    private readonly record struct StackEntry(Token Token, int StateBeforeShift);

    private readonly Grammar _grammar;
    private readonly FlatTables _tables;
    private readonly bool _trimReductions;
    private readonly IParseTrace? _trace;
    private readonly List<StackEntry> _stack = new();

    // Journal for exact error reporting: while one token is fed, every pop below the stack height that
    // existed when Feed() started is remembered (_low = lowest height reached).
    private readonly List<int> _journal = new();
    private int _startState;
    private int _low;

    public LalrMachine(FlatTables tables, Grammar grammar, bool trimReductions, IParseTrace? trace)
    {
        _tables = tables;
        _grammar = grammar;
        _trimReductions = trimReductions;
        _trace = trace;
        State = grammar.InitialLalrState;
        _startState = State;
    }

    /// <summary>
    /// LALR state stack (bottom to top, ending with the current state) as it was when the last
    /// <see cref="Feed"/> started, i.e. before that token triggered any reductions.
    /// </summary>
    public int[] ErrorStack()
    {
        var states = new List<int>(_low + _journal.Count + 1);
        for (int i = 0; i < _low; i++)
        {
            states.Add(_stack[i].StateBeforeShift);
        }
        for (int i = _journal.Count - 1; i >= 0; i--)
        {
            states.Add(_journal[i]);
        }
        states.Add(_startState);
        return [.. states];
    }

    /// <summary>
    /// Dry run: would terminal <paramref name="symbol"/> be accepted from this state stack? Works on a copy of
    /// <paramref name="states"/> (bottom to top); only states are needed, no tokens.
    /// </summary>
    public static bool Accepts(Grammar grammar, IReadOnlyList<int> states, int symbol)
    {
        var stack = new List<int>(states);
        for (int guard = 0; guard < 10_000; guard++) // guards against cyclic (malformed) tables
        {
            LalrAction? action = grammar.LalrStates[stack[^1]].FindAction(symbol);
            if (action is null)
            {
                return false;
            }
            if (action.Kind != ActionKind.Reduce)
            {
                return true; // shift or accept
            }
            var rule = grammar.Rules[action.Target];
            int count = rule.Symbols.Count;
            if (stack.Count <= count)
            {
                return false;
            }
            stack.RemoveRange(stack.Count - count, count);
            LalrAction? go = grammar.LalrStates[stack[^1]].FindAction(rule.Head);
            if (go is null || go.Kind is not (ActionKind.Shift or ActionKind.Goto))
            {
                return false;
            }
            stack.Add(go.Target);
        }
        return false;
    }

    /// <summary>Number of entries on the parse stack.</summary>
    public int Height => _stack.Count;

    /// <summary>
    /// Dry run: would the terminal <paramref name="symbol"/> be accepted if the stack were cut to <paramref name="height"/>
    /// entries? Reductions are followed on a virtual stack; nothing is changed.
    /// </summary>
    public bool AcceptsAt(int height, int symbol)
    {
        int now = _stack.Count;
        int StateAt(int i) => i < now ? _stack[i].StateBeforeShift : State;
        int baseHeight = height;
        var extra = new List<int>();
        for (int guard = 0; guard < 10_000; guard++) // guards against cyclic (malformed) tables
        {
            int top = extra.Count > 0 ? extra[^1] : StateAt(baseHeight);
            int cell = _tables.LalrCell(top, symbol);
            if (cell == 0)
            {
                return false;
            }
            if ((ActionKind)(cell & 7) != ActionKind.Reduce)
            {
                return true; // shift or accept
            }
            var rule = _grammar.Rules[cell >> 3];
            int pops = rule.Symbols.Count;
            while (pops > 0 && extra.Count > 0)
            {
                extra.RemoveAt(extra.Count - 1);
                pops--;
            }
            if (pops > baseHeight)
            {
                return false;
            }
            baseHeight -= pops;
            int go = _tables.LalrCell(extra.Count > 0 ? extra[^1] : StateAt(baseHeight), rule.Head);
            var goKind = (ActionKind)(go & 7);
            if (go == 0 || goKind is not (ActionKind.Shift or ActionKind.Goto))
            {
                return false;
            }
            extra.Add(go >> 3);
        }
        return false;
    }

    /// <summary>Pops the parse stack down to <paramref name="height"/> entries (the discarded tokens are dropped).</summary>
    public void Truncate(int height)
    {
        if (height < _stack.Count)
        {
            State = _stack[height].StateBeforeShift;
            _stack.RemoveRange(height, _stack.Count - height);
        }
    }

    /// <summary>Remembers the state of the entry about to be popped when it lies below the lowest height so far.</summary>
    private void JournalPop()
    {
        if (_stack.Count <= _low)
        {
            _low = _stack.Count - 1;
            _journal.Add(_stack[^1].StateBeforeShift);
        }
    }

    public int State { get; private set; }

    /// <summary>Token on top of the parse stack, or null when the stack is empty.</summary>
    public Token? Top => _stack.Count == 0 ? null : _stack[^1].Token;

    public LalrStep Feed(Token input)
    {
        _startState = State;
        _low = _stack.Count;
        _journal.Clear();
        while (true)
        {
            int cell = _tables.LalrCell(State, input.Symbol);
            if (cell == 0)
            {
                _trace?.Write($"LALR Syntax error: symbol {input.Symbol} not found in LALR table {State}.");
                return LalrStep.SyntaxError;
            }

            int target = cell >> 3;
            switch ((ActionKind)(cell & 7))
            {
                case ActionKind.Accept:
                    _trace?.Write($"LALR Accept: Target={target}");
                    return LalrStep.Accept;
                case ActionKind.Shift:
                    return Advance(input, target, true);
                case ActionKind.Goto:
                    return Advance(input, target, false);
                case ActionKind.Reduce:
                    if (!Reduce(input, target))
                    {
                        return LalrStep.SyntaxError;
                    }
                    break;
                default:
                    return LalrStep.SyntaxError;
            }
        }
    }

    private LalrStep Advance(Token token, int target, bool shift)
    {
        int previous = State;
        State = target;
        _trace?.Write($"{(shift ? "LALR Shift" : "LALR Goto")}: Lalr={State}");
        _stack.Add(new StackEntry(token, previous));
        return shift ? LalrStep.Shift : LalrStep.Goto;
    }

    /// <summary>Applies the goto for a non-terminal token; false when the tables have no such action.</summary>
    private bool StepNonTerminal(Token token)
    {
        int cell = _tables.LalrCell(State, token.Symbol);
        var kind = (ActionKind)(cell & 7);
        if (cell == 0 || kind is not (ActionKind.Goto or ActionKind.Shift))
        {
            return false;
        }
        Advance(token, cell >> 3, kind == ActionKind.Shift);
        return true;
    }

    private bool Reduce(Token input, int ruleIndex)
    {
        var rule = _grammar.Rules[ruleIndex];
        _trace?.Write($"LALR Reduce: Lalr={State} TargetRule={Describe(rule.Head)} ==> {rule.Description}");
        var symbols = rule.Symbols;

        if (_trimReductions && symbols.Count == 1 && _grammar.KindOf(symbols[0]) == SymbolKind.NonTerminal)
        {
            _trace?.Write("LALR TrimReduction.");
            if (_stack.Count == 0)
            {
                return false;
            }
            JournalPop();
            var top = _stack[^1];
            _stack.RemoveAt(_stack.Count - 1);
            State = top.StateBeforeShift;
            top.Token.Symbol = rule.Head;
            return StepNonTerminal(top.Token);
        }

        int count = symbols.Count;
        if (_stack.Count < count)
        {
            return false;
        }
        var reduction = Token.Reduction(ruleIndex, rule.Head, count, input.Line, input.Column, input.Offset);
        for (int i = count; i > 0; i--)
        {
            JournalPop();
            var popped = _stack[^1];
            _stack.RemoveAt(_stack.Count - 1);
            TracePop(popped, symbols[i - 1]);
            reduction.SetChild(i - 1, popped.Token);
            State = popped.StateBeforeShift;
            if (i == count)
            {
                reduction.SetEnd(popped.Token);
            }
            reduction.SetStart(popped.Token);
        }
        _trace?.Write($"Calling Lalr 1: Lalr={State} Symbol={Describe(rule.Head)}");
        if (!StepNonTerminal(reduction))
        {
            return false;
        }
        _trace?.Write($"Calling Lalr 2: Lalr={State} Symbol={Describe(input.Symbol)}");
        return true;
    }

    private void TracePop(StackEntry popped, int ruleSymbol)
    {
        if (_trace is null)
        {
            return;
        }
        string value = popped.Token.Data is { } data ? $" Value='{data}'" : "";
        _trace.Write($"  + Symbol={Describe(popped.Token.Symbol)} RuleSymbol={Describe(ruleSymbol)}{value} Lalr={popped.StateBeforeShift}");
    }

    private string Describe(int symbol) => $"{_grammar.NameOf(symbol)}[{symbol}]";

    
}
