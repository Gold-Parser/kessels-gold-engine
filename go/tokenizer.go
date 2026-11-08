// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

package goldengine

// DfaTokenizer scans tokens with longest-match semantics and tracks line/column/offset.
type DfaTokenizer struct {
	tables   *FlatTables
	text     *Utf16Text
	pos      int
	base     int // absolute offset of text[0]
	Line     int
	Column   int
	complete bool
}

// NewDfaTokenizer creates a tokenizer positioned at the start of text. Build the tables once with NewFlatTables
// and share them between tokenizers.
func NewDfaTokenizer(tables *FlatTables, text *Utf16Text) *DfaTokenizer {
	return ResumeDfaTokenizer(tables, text, 1, 1, 0, true)
}

// ResumeDfaTokenizer continues a chunked input: line, column and offset give the position of the first unit of
// text. With complete == false more input may follow, so a token touching the end of text is not decided yet and
// NextToken returns nil.
func ResumeDfaTokenizer(tables *FlatTables, text *Utf16Text, line, column, offset int, complete bool) *DfaTokenizer {
	return &DfaTokenizer{tables: tables, text: text, Line: line, Column: column, base: offset, complete: complete}
}

// Offset is the absolute index (UTF-16 units) of the next unit to read.
func (t *DfaTokenizer) Offset() int { return t.base + t.pos }

// SetComplete declares that no more input follows.
func (t *DfaTokenizer) SetComplete() { t.complete = true }

// IsComplete reports whether no more input follows.
func (t *DfaTokenizer) IsComplete() bool { return t.complete }

// Remaining returns the units that have not been consumed yet (a zero-copy view).
func (t *DfaTokenizer) Remaining() []uint16 { return t.text.Slice(t.pos, t.text.Len()-t.pos) }

// NextToken scans the next terminal. EOF has symbol 0 and no data; unknown input yields a 1-unit error token.
// ok is false when a chunked input must grow before the token can be decided. The token is returned by value, so
// scanning allocates nothing until the caller keeps a pointer.
func (t *DfaTokenizer) NextToken() (tok Token, ok bool) {
	n := t.text.Len()
	if t.pos >= n {
		if !t.complete {
			return Token{}, false
		}
		off := t.Offset()
		return Token{ReductionRule: -1, Symbol: eofSymbol, Line: t.Line, Column: t.Column, Offset: off,
			EndLine: t.Line, EndColumn: t.Column, EndOffset: off}, true
	}
	tables := t.tables
	dfa, length, acceptDfa, acceptLen := tables.grammar.InitialDfaState, 0, -1, 0
	for t.pos+length < n {
		if tables.dfaAccept[dfa] >= 0 {
			acceptDfa, acceptLen = dfa, length
		}
		next := tables.dfaNext(dfa, t.text.At(t.pos+length))
		if next < 0 {
			break
		}
		dfa = next
		length++
	}
	if !t.complete && t.pos+length >= n {
		return Token{}, false // the match might still grow
	}
	if accept := tables.dfaAccept[dfa]; accept >= 0 {
		return t.read(int(accept), length), true
	}
	if acceptDfa >= 0 {
		return t.read(int(tables.dfaAccept[acceptDfa]), acceptLen), true
	}
	return t.read(errorSymbol, 1), true
}

func (t *DfaTokenizer) read(symbol, count int) Token {
	n := t.text.Len()
	start := t.pos
	line, column := t.Line, t.Column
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
	return Token{ReductionRule: -1, Symbol: symbol, Data: t.text.Slice(start, count), HasData: true,
		Line: line, Column: column, Offset: t.base + start,
		EndLine: t.Line, EndColumn: t.Column, EndOffset: t.base + t.pos}
}

// SkipLineComment skips the rest of the current line including its terminator (after a line-comment symbol). It
// returns false when a chunked input ended before the line break (or right after a CR that might be followed by
// an LF); the units seen so far are consumed and the call is repeated after more input arrived.
func (t *DfaTokenizer) SkipLineComment() bool {
	n := t.text.Len()
	for t.pos < n && t.text.At(t.pos) != '\r' && t.text.At(t.pos) != '\n' {
		t.pos++
	}
	if !t.complete && (t.pos >= n || (t.text.At(t.pos) == '\r' && t.pos+1 >= n)) {
		return false
	}
	if t.pos < n && t.text.At(t.pos) == '\r' {
		t.pos++
	}
	if t.pos < n && t.text.At(t.pos) == '\n' {
		t.pos++
	}
	t.Line++
	t.Column = 1
	return true
}
