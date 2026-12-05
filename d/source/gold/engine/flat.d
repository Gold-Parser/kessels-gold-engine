// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
module gold.engine.flat;

import gold.engine.grammar;

/// Cache-friendly copy of the DFA and LALR tables, compiled once from a `Grammar` (see docs/PERFORMANCE.md).
/// The public Grammar types stay the source of truth; lookups give exactly the same answers as scanning them.
final class FlatTables
{
    /// Code units below this value use the per-state lookup row; others scan the edges.
    private enum asciiLimit = 256;

    /// Dense LALR tables are used up to this many (state x symbol) cells; bigger grammars scan the action lists.
    private enum maxDenseLalrCells = 4_000_000;

    private Grammar _grammar;
    private int[] _dfaAscii;
    private int[] _dfaAccept;
    private size_t _symbolCount;
    private int[] _lalrDense;
    private bool _dense;

    this(Grammar grammar)
    {
        _grammar = grammar;
        size_t dfaCount = grammar.dfaStates.length;
        _dfaAscii = new int[dfaCount * asciiLimit];
        _dfaAscii[] = -1;
        _dfaAccept = new int[dfaCount];
        foreach (state; 0 .. dfaCount)
        {
            _dfaAccept[state] = grammar.dfaStates[state].acceptSymbol;
            foreach (ref edge; grammar.dfaStates[state].edges)
            {
                // first matching edge wins, like the scan
                foreach (unit; 0 .. asciiLimit)
                {
                    size_t cell = state * asciiLimit + unit;
                    if (_dfaAscii[cell] < 0 && edge.characterSet.contains(cast(wchar) unit))
                    {
                        _dfaAscii[cell] = edge.targetState;
                    }
                }
            }
        }

        _symbolCount = grammar.symbols.length;
        size_t lalrCount = grammar.lalrStates.length;
        if (lalrCount * _symbolCount <= maxDenseLalrCells)
        {
            _dense = true;
            _lalrDense = new int[lalrCount * _symbolCount];
            foreach (state; 0 .. lalrCount)
            {
                foreach (ref action; grammar.lalrStates[state].actions)
                {
                    size_t cell = state * _symbolCount + action.entry;
                    if (_lalrDense[cell] == 0)
                    {
                        _lalrDense[cell] = encode(action); // first action wins
                    }
                }
            }
        }
    }

    /// The grammar these tables were compiled from.
    Grammar grammar() @property
    {
        return _grammar;
    }

    int initialDfaState() const @property
    {
        return _grammar.initialDfaState;
    }

    /// Next DFA state for a code unit, or -1.
    int dfaNext(int state, wchar unit) const
    {
        if (unit < asciiLimit)
        {
            return _dfaAscii[state * asciiLimit + unit];
        }

        const edge = _grammar.dfaStates[state].findEdge(unit);
        return edge is null ? -1 : edge.targetState;
    }

    /// Accepting symbol of a DFA state, or -1.
    int dfaAccept(int state) const
    {
        return _dfaAccept[state];
    }

    /// First action of `state` for `symbol` as `(target << 3) | kind`, or 0 when there is none
    /// (same answer as scanning `LalrState.actions` in order).
    int lalrCell(int state, int symbol) const
    {
        if (_dense)
        {
            return _lalrDense[state * _symbolCount + symbol];
        }

        const action = _grammar.lalrStates[state].findAction(symbol);
        return action is null ? 0 : encode(*action);
    }

    private static int encode(const LalrAction action)
    {
        return (action.target << 3) | cast(int) action.kind;
    }
}
