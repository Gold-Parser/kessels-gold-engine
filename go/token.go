// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

package goldengine

import "unicode/utf16"

// Token is a node of the parse tree. Data is a zero-copy view into the input.
//
// Line/Column are 1-based and mark the first unit. Offset/EndOffset are UTF-16 code-unit indexes from the start of
// the input (end exclusive); EndLine/EndColumn is the position just after the last unit. A reduction spans its
// first to its last child (an empty reduction sits at the lookahead).
type Token struct {
	ReductionRule int // -1 for terminals
	Children      []*Token
	Symbol        int
	Data          []uint16 // nil when absent
	HasData       bool
	Line          int
	Column        int
	Offset        int
	EndLine       int
	EndColumn     int
	EndOffset     int
}

// IsReduction reports whether the token is a reduction.
func (t *Token) IsReduction() bool { return t.ReductionRule >= 0 }

// DataText materialises the data as a string.
func (t *Token) DataText() string { return string(utf16.Decode(t.Data)) }
