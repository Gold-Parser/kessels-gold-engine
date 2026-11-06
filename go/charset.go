// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

package goldengine

import "slices"

// charSetContains reports whether c is in the sorted set.
// Small sets use a linear scan, larger ones a binary search.
func charSetContains(set []uint16, c uint16) bool {
	if len(set) < 11 {
		for _, x := range set {
			if x == c {
				return true
			}
		}
		return false
	}
	lo, hi := 0, len(set)-1
	for lo <= hi {
		mid := int(uint(lo+hi) >> 1)
		switch {
		case set[mid] == c:
			return true
		case set[mid] < c:
			lo = mid + 1
		default:
			hi = mid - 1
		}
	}
	return false
}

// NewCharSet builds a character set from UTF-16 code units in any order (as written by the GOLD
// grammar template): the result is sorted and free of duplicates, as DfaEdge.CharacterSet requires.
func NewCharSet(units ...uint16) []uint16 {
	set := append([]uint16(nil), units...)
	slices.Sort(set)
	return slices.Compact(set)
}
