// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>Outcome of <see cref="LalrMachine.Feed"/>.</summary>
public enum LalrStep { Shift, Goto, Accept, SyntaxError }

/// <summary>LALR(1) action-table walker with its parse stack (C: ParseToken, made iterative).</summary>
public sealed class LalrMachine
{
    private readonly record struct StackEntry(Token Token, int StateBeforeShift);

    private readonly Grammar _grammar;
    private readonly bool _trimReductions;
    private readonly IParseTrace? _trace;
    private readonly List<StackEntry> _stack = new();

    public LalrMachine(Grammar grammar, bool trimReductions, IParseTrace? trace)
    {
        _grammar = grammar;
        _trimReductions = trimReductions;
        _trace = trace;
        State = grammar.InitialLalrState;
    }

    public int State { get; private set; }

    /// <summary>Token on top of the parse stack, or null when the stack is empty.</summary>
    public Token? Top => _stack.Count == 0 ? null : _stack[^1].Token;

    public LalrStep Feed(Token input)
    {
        while (true)
        {
            var action = _grammar.LalrStates[State].FindAction(input.Symbol);
            if (action is null)
            {
                Emit($"LALR Syntax error: symbol {input.Symbol} not found in LALR table {State}.");
                return LalrStep.SyntaxError;
            }
            switch (action.Kind)
            {
                case ActionKind.Accept:
                    Emit($"LALR Accept: Target={action.Target}");
                    return LalrStep.Accept;
                case ActionKind.Shift:
                case ActionKind.Goto:
                    return Advance(input, action);
                case ActionKind.Reduce:
                    if (!Reduce(input, action.Target))
                    {
                        return LalrStep.SyntaxError;
                    }
                    break;
                default:
                    return LalrStep.SyntaxError;
            }
        }
    }

    private LalrStep Advance(Token token, LalrAction action)
    {
        int previous = State;
        State = action.Target;
        bool shift = action.Kind == ActionKind.Shift;
        Emit($"{(shift ? "LALR Shift" : "LALR Goto")}: Lalr={State}");
        _stack.Add(new StackEntry(token, previous));
        return shift ? LalrStep.Shift : LalrStep.Goto;
    }

    /// <summary>Applies the goto for a non-terminal token; false when the tables have no such action.</summary>
    private bool StepNonTerminal(Token token)
    {
        var action = _grammar.LalrStates[State].FindAction(token.Symbol);
        if (action is null || action.Kind is not (ActionKind.Goto or ActionKind.Shift))
        {
            return false;
        }
        Advance(token, action);
        return true;
    }

    private bool Reduce(Token input, int ruleIndex)
    {
        var rule = _grammar.Rules[ruleIndex];
        Emit($"LALR Reduce: Lalr={State} TargetRule={Describe(rule.Head)} ==> {rule.Description}");
        var symbols = rule.Symbols;

        if (_trimReductions && symbols.Count == 1 && _grammar.KindOf(symbols[0]) == SymbolKind.NonTerminal)
        {
            Emit("LALR TrimReduction.");
            if (_stack.Count == 0)
            {
                return false;
            }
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
        var reduction = Token.Reduction(ruleIndex, rule.Head, count, input.Line, input.Column);
        for (int i = count; i > 0; i--)
        {
            var popped = _stack[^1];
            _stack.RemoveAt(_stack.Count - 1);
            TracePop(popped, symbols[i - 1]);
            reduction.SetChild(i - 1, popped.Token);
            State = popped.StateBeforeShift;
            reduction.Line = popped.Token.Line;
            reduction.Column = popped.Token.Column;
        }
        Emit($"Calling Lalr 1: Lalr={State} Symbol={Describe(rule.Head)}");
        if (!StepNonTerminal(reduction))
        {
            return false;
        }
        Emit($"Calling Lalr 2: Lalr={State} Symbol={Describe(input.Symbol)}");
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

    private void Emit(string line) => _trace?.Write(line);
}
