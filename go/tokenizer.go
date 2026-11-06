// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

package goldengine

// DfaTokenizer scans tokens with longest-match semantics and tracks line/column.
type DfaTokenizer struct {
	grammar *Grammar
	text    *Utf16Text
	pos     int
	Line    int
	Column  int
}

// NewDfaTokenizer creates a tokenizer positioned at the start of text.
func NewDfaTokenizer(g *Grammar, text *Utf16Text) *DfaTokenizer {
	return &DfaTokenizer{grammar: g, text: text, Line: 1, Column: 1}
}

// NextToken returns the next symbol and its data view (ok=false means no data, i.e. EOF).
func (t *DfaTokenizer) NextToken() (symbol int, data []uint16, ok bool) {
	n := t.text.Len()
	if t.pos >= n {
		return eofSymbol, nil, false
	}
	dfas := t.grammar.DfaStates
	dfa, length, acceptDfa, acceptLen := t.grammar.InitialDfaState, 0, -1, 0
	for t.pos+length < n {
		if dfas[dfa].AcceptSymbol >= 0 {
			acceptDfa, acceptLen = dfa, length
		}
		c := t.text.At(t.pos + length)
		edges := dfas[dfa].Edges
		found := -1
		for i := range edges {
			if charSetContains(edges[i].CharacterSet, c) {
				found = i
				break
			}
		}
		if found < 0 {
			break
		}
		dfa = edges[found].TargetState
		length++
	}
	if dfas[dfa].AcceptSymbol >= 0 {
		return dfas[dfa].AcceptSymbol, t.read(length), true
	}
	if acceptDfa >= 0 {
		return dfas[acceptDfa].AcceptSymbol, t.read(acceptLen), true
	}
	return errorSymbol, t.read(1), true
}

func (t *DfaTokenizer) read(count int) []uint16 {
	n := t.text.Len()
	start := t.pos
	for i := 0; i < count; i++ {
		c := t.text.At(t.pos)
		if c == '\r' && t.pos+1 < n && t.text.At(t.pos+1) != '\n' {
			t.Line++
			t.Column = 0
		}
		if c == '\n' {
			t.Line++
			t.Column = 0
		}
		t.pos++
		t.Column++
	}
	return t.text.Slice(start, count)
}

// SkipLineComment skips the rest of the current line including its terminator.
func (t *DfaTokenizer) SkipLineComment() {
	n := t.text.Len()
	for t.pos < n && t.text.At(t.pos) != '\r' && t.text.At(t.pos) != '\n' {
		t.pos++
	}
	if t.pos < n && t.text.At(t.pos) == '\r' {
		t.pos++
	}
	if t.pos < n && t.text.At(t.pos) == '\n' {
		t.pos++
	}
	t.Line++
	t.Column = 1
}
