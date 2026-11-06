// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

// Package goldengine is a table driven GOLD parser engine (DFA tokenizer + LALR machine).
package goldengine

// SymbolKind classifies grammar symbols (values match the C SYMBOL* defines).
type SymbolKind int

// Symbol kinds.
const (
	SymbolNonTerminal SymbolKind = iota
	SymbolTerminal
	SymbolWhiteSpace
	SymbolEOF
	SymbolCommentStart
	SymbolCommentEnd
	SymbolCommentLine
	SymbolError
)

// ActionKind is an LALR action type (values match the C ACTION* defines).
type ActionKind int

// Action kinds.
const (
	ActionShift ActionKind = iota + 1
	ActionReduce
	ActionGoto
	ActionAccept
)

// ParseStatus is the outcome of Parse (values match the C PARSE* defines).
type ParseStatus int

// Parse statuses.
const (
	ParseAccept ParseStatus = iota
	ParseLexicalError
	ParseTokenError
	ParseSyntaxError
	ParseCommentError
	ParseMemoryError
)

// String returns the status name.
func (s ParseStatus) String() string {
	names := [...]string{"Accept", "LexicalError", "TokenError", "SyntaxError", "CommentError", "MemoryError"}
	if int(s) < len(names) {
		return names[s]
	}
	return "Unknown"
}

// GOLD convention: symbol 0 is EOF, symbol 1 is Error.
const (
	eofSymbol   = 0
	errorSymbol = 1
)
