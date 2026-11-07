// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

package goldengine

// FlatTables is a cache-friendly copy of the DFA and LALR tables, compiled once from a Grammar (see
// docs/PERFORMANCE.md). The public Grammar types stay the source of truth; lookups give exactly the same answers as
// scanning them.
type FlatTables struct {
	grammar     *Grammar
	dfaAscii    []int32 // dfaAscii[state*asciiLimit+unit] = next state or -1, for code units < asciiLimit
	dfaAccept   []int32
	symbolCount int
	lalrDense   []int32 // (target << 3) | kind, 0 = no action; nil when the grammar is too large
}

const (
	// Code units below asciiLimit use the per-state lookup row; others scan the edges.
	asciiLimit = 256
	// Dense LALR tables are used up to this many (state x symbol) cells; bigger grammars scan the action lists.
	maxDenseLalrCells = 4_000_000
)

// NewFlatTables compiles the lookup tables of g.
func NewFlatTables(g *Grammar) *FlatTables {
	t := &FlatTables{grammar: g, symbolCount: len(g.Symbols)}
	t.dfaAscii = make([]int32, len(g.DfaStates)*asciiLimit)
	for i := range t.dfaAscii {
		t.dfaAscii[i] = -1
	}
	t.dfaAccept = make([]int32, len(g.DfaStates))
	for state := range g.DfaStates {
		t.dfaAccept[state] = int32(g.DfaStates[state].AcceptSymbol)
		for _, edge := range g.DfaStates[state].Edges { // first matching edge wins, like the scan
			for unit := 0; unit < asciiLimit; unit++ {
				cell := &t.dfaAscii[state*asciiLimit+unit]
				if *cell < 0 && charSetContains(edge.CharacterSet, uint16(unit)) {
					*cell = int32(edge.TargetState)
				}
			}
		}
	}
	if len(g.LalrStates)*t.symbolCount <= maxDenseLalrCells {
		t.lalrDense = make([]int32, len(g.LalrStates)*t.symbolCount)
		for state := range g.LalrStates {
			for _, action := range g.LalrStates[state].Actions {
				cell := &t.lalrDense[state*t.symbolCount+action.Entry]
				if *cell == 0 { // first action wins
					*cell = int32(action.Target)<<3 | int32(action.Kind)
				}
			}
		}
	}
	return t
}

// dfaNext returns the next DFA state for a code unit, or -1.
func (t *FlatTables) dfaNext(state int, unit uint16) int {
	if unit < asciiLimit {
		return int(t.dfaAscii[state*asciiLimit+int(unit)])
	}
	edges := t.grammar.DfaStates[state].Edges
	for i := range edges {
		if charSetContains(edges[i].CharacterSet, unit) {
			return edges[i].TargetState
		}
	}
	return -1
}

// lalrAction returns the first action of state for symbol (same answer as scanning LalrState.Actions in order).
func (t *FlatTables) lalrAction(state, symbol int) (LalrAction, bool) {
	if t.lalrDense != nil {
		cell := t.lalrDense[state*t.symbolCount+symbol]
		if cell == 0 {
			return LalrAction{}, false
		}
		return LalrAction{Entry: symbol, Kind: ActionKind(cell & 7), Target: int(cell >> 3)}, true
	}
	acts := t.grammar.LalrStates[state].Actions
	for i := range acts {
		if acts[i].Entry == symbol {
			return acts[i], true
		}
	}
	return LalrAction{}, false
}
