// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

package goldengine

import (
	"fmt"
	"slices"
	"strconv"
	"strings"
	"unicode/utf16"
)

// Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).
// Added on top of the engine port; the layout is identical in every language port.

const (
	diagCR            = 0x0D
	diagLF            = 0x0A
	diagTab           = 0x09
	diagMaxFoundUnits = 40
	diagMaxListed     = 6
)

// ExpectedSymbols returns the terminals the LALR state accepts, ascending by index with EOF last.
func ExpectedSymbols(g *Grammar, lalrState int) []int {
	if lalrState < 0 || lalrState >= len(g.LalrStates) {
		return nil
	}
	var terminals, eof []int
	for _, action := range g.LalrStates[lalrState].Actions {
		if action.Kind == ActionGoto {
			continue
		}
		switch g.Symbols[action.Entry].Kind {
		case SymbolTerminal:
			terminals = append(terminals, action.Entry)
		case SymbolEOF:
			eof = append(eof, action.Entry)
		}
	}
	for _, set := range [][]int{terminals, eof} {
		slices.Sort(set)
	}
	return append(slices.Compact(terminals), slices.Compact(eof)...)
}

// ExactExpectedSymbols returns the terminals that really are acceptable next, ascending by index with EOF
// last. Each terminal is dry-run on a copy of the state stack as it was before the failing token triggered
// its reductions, so LALR lookahead merging cannot add or hide entries.
func ExactExpectedSymbols(g *Grammar, lalrStack []int) []int {
	if len(lalrStack) == 0 {
		return nil
	}
	for _, state := range lalrStack {
		if state < 0 || state >= len(g.LalrStates) {
			return nil
		}
	}
	var terminals, eof []int
	for index, symbol := range g.Symbols {
		switch symbol.Kind {
		case SymbolTerminal:
			terminals = append(terminals, index)
		case SymbolEOF:
			eof = append(eof, index)
		}
	}
	var out []int
	for _, set := range [][]int{terminals, eof} {
		for _, s := range set {
			if Accepts(g, lalrStack, s) {
				out = append(out, s)
			}
		}
	}
	return out
}

// FormatErrors returns all errors of a parse with error recovery (ParserOptions.SyncTokens): one FormatError block
// per error, separated by blank lines, then "N error(s) found" (plus a note when MaxErrors stopped the parse).
// Without recovered errors it is FormatError of the result, so it is safe to call on any result.
func FormatErrors(g *Grammar, result ParseResult, text *Utf16Text, sourceName string) string {
	if len(result.Errors) == 0 {
		return FormatError(g, result, text, sourceName)
	}
	blocks := make([]string, len(result.Errors))
	for i, e := range result.Errors {
		blocks[i] = FormatError(g, e, text, sourceName)
	}
	count := len(blocks)
	noun := "errors"
	if count == 1 {
		noun = "error"
	}
	summary := fmt.Sprintf("%d %s found", count, noun)
	if result.Truncated {
		summary += fmt.Sprintf(" (stopped after %d: too many errors)", count)
	}
	return strings.Join(blocks, "\n\n") + "\n\n" + summary
}

// FormatError returns a multi-line message for a failed parse, or "" when the parse was accepted.
func FormatError(g *Grammar, result ParseResult, text *Utf16Text, sourceName string) string {
	switch result.Status {
	case ParseAccept:
		return ""
	case ParseMemoryError:
		return "error: out of memory"
	}
	token := result.Token
	hasData := token != nil && token.HasData
	shown, found := "", "end of input"
	if hasData {
		shown = diagQuote(token.Data)
		found = shown
	}
	var message, label string
	switch result.Status {
	case ParseSyntaxError:
		var names []string
		expected := ExpectedSymbols(g, result.LalrState)
		if len(result.LalrStack) > 0 {
			expected = ExactExpectedSymbols(g, result.LalrStack)
		}
		for _, symbol := range expected {
			names = append(names, diagSymbolName(g, symbol))
		}
		if len(names) == 0 {
			message = "unexpected " + found
		} else {
			message = "expected " + diagList(names) + ", found " + found
		}
		switch {
		case len(names) == 1:
			label = "expected " + names[0] + " here"
		case hasData:
			label = "unexpected token"
		default:
			label = "unexpected end of input"
		}
	case ParseLexicalError:
		message, label = "unexpected character "+found, "not recognised"
	case ParseTokenError:
		message, label = "invalid token "+found, "invalid token"
	default:
		message, label = "unterminated comment", "comment starts here"
	}
	if token == nil {
		return "error: " + message
	}
	length := 0
	if hasData {
		length = len(token.Data)
	}
	lines := append([]string{"error: " + message}, diagSnippet(text, token.Line, token.Column, length, label, sourceName)...)
	return strings.Join(lines, "\n")
}

func diagSymbolName(g *Grammar, symbol int) string {
	if g.Symbols[symbol].Kind == SymbolEOF {
		return "end of input"
	}
	return "`" + g.Symbols[symbol].Name + "`"
}

func diagList(names []string) string {
	switch n := len(names); {
	case n == 1:
		return names[0]
	case n <= diagMaxListed:
		return strings.Join(names[:n-1], ", ") + " or " + names[n-1]
	default:
		return "one of " + strings.Join(names[:diagMaxListed], ", ") + " or " + strconv.Itoa(n-diagMaxListed) + " more"
	}
}

func diagQuote(data []uint16) string {
	var body strings.Builder
	for _, unit := range data[:min(len(data), diagMaxFoundUnits)] {
		if unit >= 32 && unit <= 126 {
			body.WriteByte(byte(unit))
		} else {
			fmt.Fprintf(&body, "[%04X]", unit)
		}
	}
	more := ""
	if len(data) > diagMaxFoundUnits {
		more = "..."
	}
	return "`" + body.String() + more + "`"
}

// diagLineBounds returns [start, end) of the 1-based line; end excludes the line break.
func diagLineBounds(units []uint16, line int) (start, end int) {
	current := 1
	for index := 0; current < line && index < len(units); index++ {
		unit := units[index]
		if unit == diagLF || (unit == diagCR && index+1 < len(units) && units[index+1] != diagLF) {
			current++
			start = index + 1
		}
	}
	end = start
	for end < len(units) && units[end] != diagLF && units[end] != diagCR {
		end++
	}
	return start, end
}

func diagWidth(units []uint16, index, start int) int {
	unit := units[index]
	switch {
	case unit == diagTab:
		return 4
	case unit >= 0xDC00 && unit <= 0xDFFF && index > start && units[index-1] >= 0xD800 && units[index-1] <= 0xDBFF:
		return 0
	}
	return 1
}

func diagDisplay(units []uint16, start, end int) string {
	shown := make([]uint16, 0, end-start)
	for _, unit := range units[start:end] {
		switch {
		case unit == diagTab:
			shown = append(shown, ' ', ' ', ' ', ' ')
		case unit < 32 || unit == 127:
			shown = append(shown, '?')
		default:
			shown = append(shown, unit)
		}
	}
	return string(utf16.Decode(shown))
}

func diagNumbered(number, gutter int, row string) string {
	line := fmt.Sprintf("%*d |", gutter, number)
	if row != "" {
		line += " " + row
	}
	return line
}

func diagSnippet(text *Utf16Text, line, column, length int, label, sourceName string) []string {
	units := text.Slice(0, text.Len())
	start, end := diagLineBounds(units, line)
	first := min(max(start+column-1, start), end)
	last := min(max(first+length, first), end)
	offset, span := 0, 0
	for i := start; i < first; i++ {
		offset += diagWidth(units, i, start)
	}
	for i := first; i < last; i++ {
		span += diagWidth(units, i, start)
	}
	span = max(span, 1)
	gutter := len(strconv.Itoa(line))
	pad := strings.Repeat(" ", gutter)

	lines := []string{fmt.Sprintf("%s--> %s:%d:%d", pad, sourceName, line, column), pad + " |"}
	if line > 1 {
		previousStart, previousEnd := diagLineBounds(units, line-1)
		lines = append(lines, diagNumbered(line-1, gutter, diagDisplay(units, previousStart, previousEnd)))
	}
	lines = append(lines, diagNumbered(line, gutter, diagDisplay(units, start, end)))
	lines = append(lines, pad+" | "+strings.Repeat(" ", offset)+strings.Repeat("^", span)+" "+label)
	return lines
}
