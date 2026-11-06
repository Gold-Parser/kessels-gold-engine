// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

package main

import gold "github.com/kessels/goldengine"

// sumGrammar builds the tables of the sample "Sum" grammar (see docs/DESIGN.md).
func sumGrammar() *gold.Grammar {
	digits := gold.CharSetFromString("0123456789")
	ws := []uint16{0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000}
	plus, slash, star := gold.CharSetFromString("+"), gold.CharSetFromString("/"), gold.CharSetFromString("*")
	return &gold.Grammar{
		CaseSensitive: true, InitialSymbol: 9,
		Symbols: []gold.Symbol{
			{Kind: gold.SymbolEOF, Name: "EOF"}, {Kind: gold.SymbolError, Name: "Error"},
			{Kind: gold.SymbolWhiteSpace, Name: "Whitespace"}, {Kind: gold.SymbolCommentLine, Name: "//"},
			{Kind: gold.SymbolCommentStart, Name: "/*"}, {Kind: gold.SymbolCommentEnd, Name: "*/"},
			{Kind: gold.SymbolTerminal, Name: "Number"}, {Kind: gold.SymbolTerminal, Name: "+"},
			{Kind: gold.SymbolNonTerminal, Name: "Expr"}, {Kind: gold.SymbolNonTerminal, Name: "Program"},
		},
		DfaStates: []gold.DfaState{
			{AcceptSymbol: -1, Edges: []gold.DfaEdge{edge(1, digits), edge(2, plus), edge(3, ws), edge(4, slash), edge(7, star)}},
			{AcceptSymbol: 6, Edges: []gold.DfaEdge{edge(1, digits)}},
			{AcceptSymbol: 7},
			{AcceptSymbol: 2, Edges: []gold.DfaEdge{edge(3, ws)}},
			{AcceptSymbol: -1, Edges: []gold.DfaEdge{edge(5, slash), edge(6, star)}},
			{AcceptSymbol: 3},
			{AcceptSymbol: 4},
			{AcceptSymbol: -1, Edges: []gold.DfaEdge{edge(8, slash)}},
			{AcceptSymbol: 5},
		},
		Rules: []gold.Rule{
			{Head: 9, Symbols: []int{8}, Description: "<Program> ::= <Expr>"},
			{Head: 8, Symbols: []int{8, 7, 6}, Description: "<Expr> ::= <Expr> + Number"},
			{Head: 8, Symbols: []int{6}, Description: "<Expr> ::= Number"},
		},
		LalrStates: []gold.LalrState{
			{Actions: []gold.LalrAction{act(6, gold.ActionShift, 1), act(8, gold.ActionGoto, 2), act(9, gold.ActionGoto, 3)}},
			{Actions: []gold.LalrAction{act(0, gold.ActionReduce, 2), act(7, gold.ActionReduce, 2)}},
			{Actions: []gold.LalrAction{act(0, gold.ActionReduce, 0), act(7, gold.ActionShift, 4)}},
			{Actions: []gold.LalrAction{act(0, gold.ActionAccept, 0)}},
			{Actions: []gold.LalrAction{act(6, gold.ActionShift, 5)}},
			{Actions: []gold.LalrAction{act(0, gold.ActionReduce, 1), act(7, gold.ActionReduce, 1)}},
		},
	}
}

func edge(target int, set []uint16) gold.DfaEdge {
	return gold.DfaEdge{TargetState: target, CharacterSet: set}
}

func act(entry int, kind gold.ActionKind, target int) gold.LalrAction {
	return gold.LalrAction{Entry: entry, Kind: kind, Target: target}
}
