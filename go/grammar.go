// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

package goldengine

// Symbol is a grammar symbol.
type Symbol struct {
	Kind SymbolKind
	Name string
}

// DfaEdge is a DFA transition; CharacterSet must be sorted.
type DfaEdge struct {
	TargetState  int
	CharacterSet []uint16
}

// DfaState is a DFA state; AcceptSymbol is -1 when not accepting.
type DfaState struct {
	AcceptSymbol int
	Edges        []DfaEdge
}

// Rule is a grammar production.
type Rule struct {
	Head        int
	Symbols     []int
	Description string
}

// LalrAction is one entry of an LALR state.
type LalrAction struct {
	Entry  int
	Kind   ActionKind
	Target int
}

// LalrState is a row of the LALR table.
type LalrState struct {
	Actions []LalrAction
}

// Grammar holds all compiled tables.
type Grammar struct {
	CaseSensitive    bool
	InitialSymbol    int
	InitialDfaState  int
	InitialLalrState int
	Symbols          []Symbol
	Rules            []Rule
	DfaStates        []DfaState
	LalrStates       []LalrState
}

// CharSetFromString builds a sorted UTF-16 set from a string already sorted by code unit.
func CharSetFromString(s string) []uint16 { return utf16Encode(s) }
