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

// Position is a point in the input: Offset is a UTF-16 code-unit index; Line and Column are 1-based.
type Position struct{ Offset, Line, Column int }

// Range is the half-open range of the offending token.
type Range struct{ Start, End Position }

// Found is the token that was found; Text is nil at the end of input.
type Found struct {
	Symbol string
	Text   *string
}

// Hint is a suggestion: Kind is "did-you-mean"; Replacement would replace the diagnostic's range.
type Hint struct{ Kind, Message, Replacement string }

// Diagnostic is a structured error (see docs/DIAGNOSTICS.md): the data step of FormatError. Range, Found and Label
// are nil without a token; Expected holds terminal names (EOF is "EOF") and is empty unless the error is a syntax
// error. Code is syntax-error, lexical-error, tokenizer-error, comment-error or memory-error.
type Diagnostic struct {
	Severity string
	Code     string
	Message  string
	Label    *string
	Source   string
	Range    *Range
	Found    *Found
	Expected []string
	Hints    []Hint // suggestions such as "did you mean"
}

const maxSuggestUnits = 64

// diagFold is ASCII lower case, so that every language port compares the same way.
func diagFold(unit uint16) uint16 {
	if unit >= 65 && unit <= 90 {
		return unit + 32
	}
	return unit
}

// diagWordLike: ASCII letters, digits and _, not starting with a digit.
func diagWordLike(units []uint16) bool {
	if len(units) == 0 || (units[0] >= 48 && units[0] <= 57) {
		return false
	}
	for _, u := range units {
		if !((u >= 65 && u <= 90) || (u >= 97 && u <= 122) || (u >= 48 && u <= 57) || u == 95) {
			return false
		}
	}
	return true
}

// EditDistance is the optimal-string-alignment (Damerau-Levenshtein) distance of two unit slices, ASCII
// case-insensitive: insertions, deletions, substitutions and swaps of two neighbouring units each cost 1.
func EditDistance(left, right []uint16) int {
	a := make([]uint16, len(left))
	for i, u := range left {
		a[i] = diagFold(u)
	}
	b := make([]uint16, len(right))
	for i, u := range right {
		b[i] = diagFold(u)
	}
	previous2 := make([]int, len(b)+1)
	previous := make([]int, len(b)+1)
	for j := range previous {
		previous[j] = j
	}
	for i := 1; i <= len(a); i++ {
		row := make([]int, len(b)+1)
		row[0] = i
		for j := 1; j <= len(b); j++ {
			cost := 1
			if a[i-1] == b[j-1] {
				cost = 0
			}
			row[j] = min(previous[j]+1, row[j-1]+1, previous[j-1]+cost)
			if i > 1 && j > 1 && a[i-1] == b[j-2] && a[i-2] == b[j-1] {
				row[j] = min(row[j], previous2[j-2]+1)
			}
		}
		previous2, previous = previous, row
	}
	return previous[len(b)]
}

// LexesAs reports whether the grammar's DFA reads exactly units as one token of symbol: true for a keyword spelled
// as its terminal's name, false for a class such as Number whose name is not text it matches.
func LexesAs(g *Grammar, symbol int, units []uint16) bool {
	state := g.InitialDfaState
	for _, unit := range units {
		next := -1
		for _, edge := range g.DfaStates[state].Edges {
			if charSetContains(edge.CharacterSet, unit) {
				next = edge.TargetState
				break
			}
		}
		if next < 0 {
			return false
		}
		state = next
	}
	return g.DfaStates[state].AcceptSymbol == symbol
}

// DidYouMean returns the expected keyword closest to a misspelled word, or nil. Candidates are the expected terminals
// whose name is a word that the grammar's own DFA reads back as that terminal (so then, not Number); the found text
// must be a word of 2 to 64 units that is not itself a keyword spelled correctly. The distance must not exceed
// max(1, max(found length, candidate length) / 3); the nearest wins, the first in index order on a tie.
func DidYouMean(g *Grammar, foundSymbol int, found []uint16, expected []int) *Hint {
	if len(found) < 2 || len(found) > maxSuggestUnits || !diagWordLike(found) {
		return nil
	}
	if slices.Equal(utf16.Encode([]rune(g.Symbols[foundSymbol].Name)), found) {
		return nil // a keyword spelled correctly, just in the wrong place
	}
	bestDistance, bestName := -1, ""
	for _, symbol := range expected {
		entry := g.Symbols[symbol]
		if entry.Kind != SymbolTerminal || symbol == foundSymbol {
			continue
		}
		units := utf16.Encode([]rune(entry.Name))
		if len(units) < 2 || !diagWordLike(units) || !LexesAs(g, symbol, units) {
			continue
		}
		distance := EditDistance(found, units)
		if (distance == 0 && slices.Equal(units, found)) || distance > max(1, max(len(found), len(units))/3) {
			continue
		}
		if bestDistance < 0 || distance < bestDistance {
			bestDistance, bestName = distance, entry.Name
		}
	}
	if bestDistance < 0 {
		return nil
	}
	return &Hint{Kind: "did-you-mean", Message: "did you mean `" + bestName + "`?", Replacement: bestName}
}

// Diagnose is the data step of FormatError: the Diagnostic of a failed parse, nil when it was accepted. It needs
// no source text.
func Diagnose(g *Grammar, result ParseResult, sourceName string) *Diagnostic {
	switch result.Status {
	case ParseAccept:
		return nil
	case ParseMemoryError:
		return &Diagnostic{Severity: "error", Code: "memory-error", Message: "out of memory", Source: sourceName, Expected: []string{}, Hints: []Hint{}}
	}
	token := result.Token
	hasData := token != nil && token.HasData
	shown, found := "", "end of input"
	if hasData {
		shown = diagQuote(token.Data)
		found = shown
	}
	var message, label, code string
	expectedNames := []string{}
	hints := []Hint{}
	switch result.Status {
	case ParseSyntaxError:
		var names []string
		expected := ExpectedSymbols(g, result.LalrState)
		if len(result.LalrStack) > 0 {
			expected = ExactExpectedSymbols(g, result.LalrStack)
		}
		for _, symbol := range expected {
			names = append(names, diagSymbolName(g, symbol))
			expectedNames = append(expectedNames, g.Symbols[symbol].Name)
		}
		if hasData {
			if hint := DidYouMean(g, token.Symbol, token.Data, expected); hint != nil {
				hints = append(hints, *hint)
			}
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
		code = "syntax-error"
	case ParseLexicalError:
		message, label, code = "unexpected character "+found, "not recognised", "lexical-error"
	case ParseTokenError:
		message, label, code = "invalid token "+found, "invalid token", "tokenizer-error"
	default:
		message, label, code = "unterminated comment", "comment starts here", "comment-error"
	}
	d := &Diagnostic{Severity: "error", Code: code, Message: message, Source: sourceName, Expected: expectedNames, Hints: []Hint{}}
	if token == nil {
		return d
	}
	d.Label = &label
	d.Hints = hints
	d.Range = &Range{
		Start: Position{token.Offset, token.Line, token.Column},
		End:   Position{token.EndOffset, token.EndLine, token.EndColumn},
	}
	d.Found = &Found{Symbol: g.Symbols[token.Symbol].Name}
	if hasData {
		text := token.DataText() // a lone surrogate decodes to U+FFFD
		d.Found.Text = &text
	}
	return d
}

// DiagnoseAll returns every error of a parse: the recovered errors in input order, or the single error, or nil for
// an accepted parse.
func DiagnoseAll(g *Grammar, result ParseResult, sourceName string) []*Diagnostic {
	results := result.Errors
	if len(results) == 0 {
		results = []ParseResult{result}
	}
	var out []*Diagnostic
	for _, r := range results {
		if d := Diagnose(g, r, sourceName); d != nil {
			out = append(out, d)
		}
	}
	return out
}

// RenderText is the render step: the compiler-style message of a diagnostic; text is the parsed input.
func RenderText(d *Diagnostic, text *Utf16Text) string {
	head := d.Severity + ": " + d.Message
	if d.Range == nil {
		return head
	}
	label := ""
	if d.Label != nil {
		label = *d.Label
	}
	length := d.Range.End.Offset - d.Range.Start.Offset
	lines := append([]string{head}, diagSnippet(text, d.Range.Start.Line, d.Range.Start.Column, length, label, d.Source)...)
	pad := strings.Repeat(" ", len(strconv.Itoa(d.Range.Start.Line)))
	for _, hint := range d.Hints {
		lines = append(lines, pad+" = help: "+hint.Message)
	}
	return strings.Join(lines, "\n")
}

// FormatError returns a multi-line message for a failed parse, or "" when the parse was accepted:
// RenderText(Diagnose(...), text).
func FormatError(g *Grammar, result ParseResult, text *Utf16Text, sourceName string) string {
	d := Diagnose(g, result, sourceName)
	if d == nil {
		return ""
	}
	return RenderText(d, text)
}

// ---- JSON and LSP: one writer, so the output is byte-identical in every language ----

type diagField struct {
	key   string
	value any
}

// diagObject is an ordered JSON object; values are nil, int, string, *string, diagObject or []any.
type diagObject []diagField

func diagEscape(b *strings.Builder, text string) {
	b.WriteByte('"')
	for _, c := range text {
		switch {
		case c == '"':
			b.WriteString(`\"`)
		case c == '\\':
			b.WriteString(`\\`)
		case c == '\b':
			b.WriteString(`\b`)
		case c == '\t':
			b.WriteString(`\t`)
		case c == '\n':
			b.WriteString(`\n`)
		case c == '\f':
			b.WriteString(`\f`)
		case c == '\r':
			b.WriteString(`\r`)
		case c < 0x20:
			fmt.Fprintf(b, `\u%04x`, c)
		default:
			b.WriteRune(c)
		}
	}
	b.WriteByte('"')
}

func diagDump(b *strings.Builder, value any, pretty bool, level int) {
	var count int
	var isObject bool
	switch v := value.(type) {
	case nil:
		b.WriteString("null")
		return
	case *string:
		if v == nil {
			b.WriteString("null")
		} else {
			diagEscape(b, *v)
		}
		return
	case int:
		b.WriteString(strconv.Itoa(v))
		return
	case string:
		diagEscape(b, v)
		return
	case diagObject:
		count, isObject = len(v), true
	case []any:
		count = len(v)
	}
	open, closing := byte('['), byte(']')
	if isObject {
		open, closing = '{', '}'
	}
	b.WriteByte(open)
	if count == 0 {
		b.WriteByte(closing)
		return
	}
	for i := 0; i < count; i++ {
		if i > 0 {
			b.WriteByte(',')
		}
		if pretty {
			b.WriteByte('\n')
			b.WriteString(strings.Repeat("  ", level+1))
		}
		if isObject {
			field := value.(diagObject)[i]
			diagEscape(b, field.key)
			b.WriteByte(':')
			if pretty {
				b.WriteByte(' ')
			}
			diagDump(b, field.value, pretty, level+1)
		} else {
			diagDump(b, value.([]any)[i], pretty, level+1)
		}
	}
	if pretty {
		b.WriteByte('\n')
		b.WriteString(strings.Repeat("  ", level))
	}
	b.WriteByte(closing)
}

func diagToString(value any, pretty bool) string {
	var b strings.Builder
	diagDump(&b, value, pretty, 0)
	return b.String()
}

func diagPosition(p Position) diagObject {
	return diagObject{{"offset", p.Offset}, {"line", p.Line}, {"column", p.Column}}
}

func diagFound(f *Found) any {
	if f == nil {
		return nil
	}
	return diagObject{{"symbol", f.Symbol}, {"text", f.Text}}
}

func diagExpected(d *Diagnostic) []any {
	out := make([]any, len(d.Expected))
	for i, name := range d.Expected {
		out[i] = name
	}
	return out
}

func diagHints(d *Diagnostic) []any {
	out := make([]any, len(d.Hints))
	for i, h := range d.Hints {
		out[i] = diagObject{{"kind", h.Kind}, {"message", h.Message}, {"replacement", h.Replacement}}
	}
	return out
}

func diagJSONObject(d *Diagnostic) diagObject {
	var where any
	if d.Range != nil {
		where = diagObject{{"start", diagPosition(d.Range.Start)}, {"end", diagPosition(d.Range.End)}}
	}
	return diagObject{
		{"severity", d.Severity}, {"code", d.Code}, {"message", d.Message}, {"label", d.Label},
		{"source", d.Source}, {"range", where}, {"found", diagFound(d.Found)}, {"expected", diagExpected(d)},
		{"hints", diagHints(d)},
	}
}

func diagLSPObject(d *Diagnostic, tool string) diagObject {
	start := diagObject{{"line", 0}, {"character", 0}}
	end := diagObject{{"line", 0}, {"character", 0}}
	if d.Range != nil {
		start = diagObject{{"line", d.Range.Start.Line - 1}, {"character", d.Range.Start.Column - 1}}
		end = diagObject{{"line", d.Range.End.Line - 1}, {"character", d.Range.End.Column - 1}}
	}
	return diagObject{
		{"range", diagObject{{"start", start}, {"end", end}}}, {"severity", 1}, {"code", d.Code}, {"source", tool},
		{"message", d.Message},
		{"data", diagObject{{"file", d.Source}, {"label", d.Label}, {"found", diagFound(d.Found)}, {"expected", diagExpected(d)}, {"hints", diagHints(d)}}},
	}
}

// RenderJSON renders one diagnostic as a JSON object: severity code message label source range found expected.
func RenderJSON(d *Diagnostic, pretty bool) string { return diagToString(diagJSONObject(d), pretty) }

// RenderJSONList renders a JSON array of RenderJSON objects ("[]" for none).
func RenderJSONList(ds []*Diagnostic, pretty bool) string {
	items := make([]any, len(ds))
	for i, d := range ds {
		items[i] = diagJSONObject(d)
	}
	return diagToString(items, pretty)
}

// RenderLSP renders one diagnostic as a Language Server Protocol Diagnostic object (0-based range, severity 1 =
// Error); tool is the source, conventionally "kessels-gold".
func RenderLSP(d *Diagnostic, pretty bool, tool string) string {
	return diagToString(diagLSPObject(d, tool), pretty)
}

// RenderLSPList renders the diagnostics array of textDocument/publishDiagnostics.
func RenderLSPList(ds []*Diagnostic, pretty bool, tool string) string {
	items := make([]any, len(ds))
	for i, d := range ds {
		items[i] = diagLSPObject(d, tool)
	}
	return diagToString(items, pretty)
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
