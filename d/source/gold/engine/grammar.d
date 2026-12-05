// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
module gold.engine.grammar;

import gold.engine.charset;
import gold.engine.enums;

/// Grammar.SymbolArray[] item.
struct Symbol
{
    SymbolKind kind;
    string name;
}

/// Grammar.DfaArray[].Edges[] item.
struct DfaEdge
{
    int targetState;
    CharSet characterSet;
}

/// Grammar.DfaArray[] item. `acceptSymbol` is -1 when the state is not accepting.
struct DfaState
{
    int acceptSymbol;
    DfaEdge[] edges;

    bool isAccepting() const @property
    {
        return acceptSymbol >= 0;
    }

    /// First edge whose character set contains `unit`, or null.
    const(DfaEdge)* findEdge(wchar unit) const
    {
        foreach (ref edge; edges)
        {
            if (edge.characterSet.contains(unit))
            {
                return &edge;
            }
        }
        return null;
    }
}

/// Grammar.RuleArray[] item.
struct Rule
{
    int head;
    int[] symbols;
    string description;
}

/// Grammar.LalrArray[].Actions[] item.
struct LalrAction
{
    int entry;
    ActionKind kind;
    int target;
}

/// Grammar.LalrArray[] item.
struct LalrState
{
    LalrAction[] actions;

    /// First action registered for `symbol`, or null.
    const(LalrAction)* findAction(int symbol) const
    {
        foreach (ref action; actions)
        {
            if (action.entry == symbol)
            {
                return &action;
            }
        }
        return null;
    }
}

/// GOLD grammar tables, treated as immutable once built. `caseSensitive` is kept for parity but unused, as in C.
final class Grammar
{
    /// Symbol index 0 is EOF by GOLD convention.
    enum eofSymbol = 0;

    /// Symbol index 1 is Error by GOLD convention.
    enum errorSymbol = 1;

    bool caseSensitive;
    int initialSymbol;
    int initialDfaState;
    int initialLalrState;
    Symbol[] symbols;
    Rule[] rules;
    DfaState[] dfaStates;
    LalrState[] lalrStates;

    this(bool caseSensitive, int initialSymbol, int initialDfaState, int initialLalrState,
        Symbol[] symbols, Rule[] rules, DfaState[] dfaStates, LalrState[] lalrStates)
    {
        this.caseSensitive = caseSensitive;
        this.initialSymbol = initialSymbol;
        this.initialDfaState = initialDfaState;
        this.initialLalrState = initialLalrState;
        this.symbols = symbols;
        this.rules = rules;
        this.dfaStates = dfaStates;
        this.lalrStates = lalrStates;
    }

    SymbolKind kindOf(int symbol) const
    {
        return symbols[symbol].kind;
    }

    string nameOf(int symbol) const
    {
        return symbols[symbol].name;
    }
}
