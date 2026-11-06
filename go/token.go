// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

package goldengine

import "unicode/utf16"

// Token is a node of the parse tree. Data is a zero-copy view into the input.
type Token struct {
	ReductionRule int // -1 for terminals
	Children      []*Token
	Symbol        int
	Data          []uint16 // nil when absent
	HasData       bool
	Line          int
	Column        int
}

// IsReduction reports whether the token is a reduction.
func (t *Token) IsReduction() bool { return t.ReductionRule >= 0 }

// DataText materialises the data as a string.
func (t *Token) DataText() string { return string(utf16.Decode(t.Data)) }
