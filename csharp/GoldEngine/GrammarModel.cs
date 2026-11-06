// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>Grammar.SymbolArray[] item.</summary>
public sealed record Symbol(SymbolKind Kind, string Name);

/// <summary>Grammar.DfaArray[].Edges[] item.</summary>
public sealed record DfaEdge(int TargetState, CharSet CharacterSet);

/// <summary>Grammar.DfaArray[] item. AcceptSymbol is -1 when the state is not accepting.</summary>
public sealed record DfaState(int AcceptSymbol, IReadOnlyList<DfaEdge> Edges)
{
    public bool IsAccepting => AcceptSymbol >= 0;

    /// <summary>First edge whose character set contains <paramref name="unit"/>, or null.</summary>
    public DfaEdge? FindEdge(char unit)
    {
        foreach (var edge in Edges)
        {
            if (edge.CharacterSet.Contains(unit))
            {
                return edge;
            }
        }
        return null;
    }
}

/// <summary>Grammar.RuleArray[] item.</summary>
public sealed record Rule(int Head, IReadOnlyList<int> Symbols, string Description);

/// <summary>Grammar.LalrArray[].Actions[] item.</summary>
public sealed record LalrAction(int Entry, ActionKind Kind, int Target);

/// <summary>Grammar.LalrArray[] item.</summary>
public sealed record LalrState(IReadOnlyList<LalrAction> Actions)
{
    /// <summary>First action registered for <paramref name="symbol"/>, or null.</summary>
    public LalrAction? FindAction(int symbol)
    {
        foreach (var action in Actions)
        {
            if (action.Entry == symbol)
            {
                return action;
            }
        }
        return null;
    }
}

/// <summary>Immutable GOLD grammar tables. CaseSensitive is kept for parity but unused, as in C.</summary>
public sealed record Grammar(
    bool CaseSensitive,
    int InitialSymbol,
    int InitialDfaState,
    int InitialLalrState,
    IReadOnlyList<Symbol> Symbols,
    IReadOnlyList<Rule> Rules,
    IReadOnlyList<DfaState> DfaStates,
    IReadOnlyList<LalrState> LalrStates)
{
    /// <summary>Symbol index 0 is EOF by GOLD convention.</summary>
    public const int EofSymbol = 0;

    /// <summary>Symbol index 1 is Error by GOLD convention.</summary>
    public const int ErrorSymbol = 1;

    public SymbolKind KindOf(int symbol) => Symbols[symbol].Kind;

    public string NameOf(int symbol) => Symbols[symbol].Name;
}
