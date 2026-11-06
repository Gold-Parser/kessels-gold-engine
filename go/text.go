// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

package goldengine

import (
	"os"
	"unicode/utf16"
)

// Utf16Text is an immutable sequence of UTF-16 code units.
type Utf16Text struct {
	units []uint16
}

func utf16Encode(s string) []uint16 { return utf16.Encode([]rune(s)) }

// NewUtf16TextFromString converts a Go string to UTF-16.
func NewUtf16TextFromString(s string) *Utf16Text { return &Utf16Text{units: utf16Encode(s)} }

// NewUtf16TextFromUnits wraps existing code units without copying.
func NewUtf16TextFromUnits(units []uint16) *Utf16Text { return &Utf16Text{units: units} }

// NewUtf16TextFromFile reads a file, sniffing a BOM (UTF-8, UTF-16LE/BE); default UTF-8.
func NewUtf16TextFromFile(path string) (*Utf16Text, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	return NewUtf16TextFromBytes(data), nil
}

// NewUtf16TextFromBytes decodes bytes using BOM sniffing; default UTF-8.
func NewUtf16TextFromBytes(data []byte) *Utf16Text {
	switch {
	case len(data) >= 2 && data[0] == 0xFF && data[1] == 0xFE:
		return &Utf16Text{units: decode16(data[2:], false)}
	case len(data) >= 2 && data[0] == 0xFE && data[1] == 0xFF:
		return &Utf16Text{units: decode16(data[2:], true)}
	case len(data) >= 3 && data[0] == 0xEF && data[1] == 0xBB && data[2] == 0xBF:
		data = data[3:]
	}
	return NewUtf16TextFromString(string(data))
}

func decode16(b []byte, bigEndian bool) []uint16 {
	out := make([]uint16, len(b)/2)
	for i := range out {
		if bigEndian {
			out[i] = uint16(b[2*i])<<8 | uint16(b[2*i+1])
		} else {
			out[i] = uint16(b[2*i+1])<<8 | uint16(b[2*i])
		}
	}
	return out
}

// Len returns the number of code units.
func (t *Utf16Text) Len() int { return len(t.units) }

// At returns the code unit at index i.
func (t *Utf16Text) At(i int) uint16 { return t.units[i] }

// Slice returns a zero-copy view (capacity capped).
func (t *Utf16Text) Slice(start, length int) []uint16 {
	return t.units[start : start+length : start+length]
}
