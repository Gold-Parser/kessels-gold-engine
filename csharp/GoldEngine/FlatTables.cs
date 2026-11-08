// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>
/// Cache-friendly copy of the DFA and LALR tables, compiled once from a <see cref="Grammar"/> (see docs/PERFORMANCE.md).
/// The public Grammar types stay the source of truth; lookups give exactly the same answers as scanning them.
/// </summary>
public sealed class FlatTables
{
    /// <summary>Code units below this value use the per-state lookup row; others scan the edges.</summary>
    private const int AsciiLimit = 256;

    /// <summary>Dense LALR tables are used up to this many (state x symbol) cells; bigger grammars scan the action lists.</summary>
    private const int MaxDenseLalrCells = 4_000_000;

    private readonly Grammar _grammar;
    private readonly int[] _dfaAscii;
    private readonly int[] _dfaAccept;
    private readonly int _symbolCount;
    private readonly int[]? _lalrDense;

    /// <summary>The grammar these tables were compiled from.</summary>
    public Grammar Grammar => _grammar;

    public FlatTables(Grammar grammar)
    {
        _grammar = grammar;
        int dfaCount = grammar.DfaStates.Count;
        _dfaAscii = new int[dfaCount * AsciiLimit];
        Array.Fill(_dfaAscii, -1);
        _dfaAccept = new int[dfaCount];
        for (int state = 0; state < dfaCount; state++)
        {
            _dfaAccept[state] = grammar.DfaStates[state].AcceptSymbol;
            foreach (DfaEdge edge in grammar.DfaStates[state].Edges)
            {
                // first matching edge wins, like the scan
                for (int unit = 0; unit < AsciiLimit; unit++)
                {
                    int cell = (state * AsciiLimit) + unit;
                    if (_dfaAscii[cell] < 0 && edge.CharacterSet.Contains((char)unit))
                    {
                        _dfaAscii[cell] = edge.TargetState;
                    }
                }
            }
        }

        _symbolCount = grammar.Symbols.Count;
        int lalrCount = grammar.LalrStates.Count;
        if ((long)lalrCount * _symbolCount <= MaxDenseLalrCells)
        {
            _lalrDense = new int[lalrCount * _symbolCount];
            for (int state = 0; state < lalrCount; state++)
            {
                foreach (LalrAction action in grammar.LalrStates[state].Actions)
                {
                    int cell = (state * _symbolCount) + action.Entry;
                    if (_lalrDense[cell] == 0)
                    {
                        _lalrDense[cell] = Encode(action); // first action wins
                    }
                }
            }
        }
    }

    public int InitialDfaState => _grammar.InitialDfaState;

    /// <summary>Next DFA state for a code unit, or -1.</summary>
    public int DfaNext(int state, char unit)
    {
        if (unit < AsciiLimit)
        {
            return _dfaAscii[(state * AsciiLimit) + unit];
        }

        DfaEdge? edge = _grammar.DfaStates[state].FindEdge(unit);
        return edge is null ? -1 : edge.TargetState;
    }

    /// <summary>Accepting symbol of a DFA state, or -1.</summary>
    public int DfaAccept(int state) => _dfaAccept[state];

    /// <summary>
    /// First action of <paramref name="state"/> for <paramref name="symbol"/> as (target &lt;&lt; 3) | kind, or 0 when
    /// there is none (same answer as scanning <see cref="LalrState.Actions"/> in order).
    /// </summary>
    public int LalrCell(int state, int symbol)
    {
        if (_lalrDense is not null)
        {
            return _lalrDense[(state * _symbolCount) + symbol];
        }

        LalrAction? action = _grammar.LalrStates[state].FindAction(symbol);
        return action is null ? 0 : Encode(action);
    }

    private static int Encode(LalrAction action) => (action.Target << 3) | (int)action.Kind;
}
