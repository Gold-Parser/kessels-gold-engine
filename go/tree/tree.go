// Package tree holds tree utilities: walking, visiting, searching, text extraction and S-expressions.
//
// An add-on: nothing in the engine core uses it (import "github.com/kessels/goldengine/tree"). Every function is
// iterative, so very deep trees (long left-recursive chains) are safe. Identical in design in every language
// port; see docs/TREE.md.
package tree

import (
	"iter"
	"strings"

	gold "github.com/kessels/goldengine"
)

// Walk yields every token of the tree, parents before children, children in order (pre-order).
func Walk(root *gold.Token) iter.Seq[*gold.Token] {
	return func(yield func(*gold.Token) bool) {
		stack := []*gold.Token{root}
		for len(stack) > 0 {
			token := stack[len(stack)-1]
			stack = stack[:len(stack)-1]
			if !yield(token) {
				return
			}
			for i := len(token.Children) - 1; i >= 0; i-- {
				stack = append(stack, token.Children[i])
			}
		}
	}
}

// Visit does a depth-first visit with callbacks. enter runs before the children; returning false skips them
// (leave still runs). leave runs after the children. Either may be nil.
func Visit(root *gold.Token, enter func(*gold.Token) bool, leave func(*gold.Token)) {
	type frame struct {
		token   *gold.Token
		leaving bool
	}
	stack := []frame{{root, false}}
	for len(stack) > 0 {
		f := stack[len(stack)-1]
		stack = stack[:len(stack)-1]
		if f.leaving {
			if leave != nil {
				leave(f.token)
			}
			continue
		}
		descend := enter == nil || enter(f.token)
		stack = append(stack, frame{f.token, true})
		if descend {
			for i := len(f.token.Children) - 1; i >= 0; i-- {
				stack = append(stack, frame{f.token.Children[i], false})
			}
		}
	}
}

// Terminals yields the terminals of the tree in source order.
func Terminals(root *gold.Token) iter.Seq[*gold.Token] {
	return func(yield func(*gold.Token) bool) {
		for token := range Walk(root) {
			if !token.IsReduction() && !yield(token) {
				return
			}
		}
	}
}

// Text returns the texts of all terminals concatenated (no separators).
func Text(root *gold.Token) string {
	var sb strings.Builder
	for token := range Terminals(root) {
		sb.WriteString(token.DataText())
	}
	return sb.String()
}

// SymbolName is the name of the token's symbol (for a reduction: the rule's nonterminal).
func SymbolName(grammar *gold.Grammar, token *gold.Token) string {
	return grammar.Symbols[token.Symbol].Name
}

// FindAll returns all tokens (pre-order) for which the predicate is true.
func FindAll(root *gold.Token, predicate func(*gold.Token) bool) []*gold.Token {
	var found []*gold.Token
	for token := range Walk(root) {
		if predicate(token) {
			found = append(found, token)
		}
	}
	return found
}

// FindFirst returns the first token (pre-order) for which the predicate is true, else nil.
func FindFirst(root *gold.Token, predicate func(*gold.Token) bool) *gold.Token {
	for token := range Walk(root) {
		if predicate(token) {
			return token
		}
	}
	return nil
}

// ChildrenNamed returns the direct children whose symbol is called name.
func ChildrenNamed(grammar *gold.Grammar, token *gold.Token, name string) []*gold.Token {
	var found []*gold.Token
	for _, child := range token.Children {
		if SymbolName(grammar, child) == name {
			found = append(found, child)
		}
	}
	return found
}

// ChildNamed returns the first direct child whose symbol is called name, else nil.
func ChildNamed(grammar *gold.Grammar, token *gold.Token, name string) *gold.Token {
	for _, child := range token.Children {
		if SymbolName(grammar, child) == name {
			return child
		}
	}
	return nil
}

// sexpFrame is an open reduction: next child index, indent, and whether its children go on their own lines.
type sexpFrame struct {
	token  *gold.Token
	next   int
	indent int
	block  bool
}

// ToSexp writes the tree as an S-expression. A reduction is (Name child ...) with spaces in the name written as
// _; a terminal is its text. Text is written bare when it is non-empty and made of the characters !..~ except
// ( ) " ; \ ; otherwise it is double-quoted with \", \\, \n, \r and \t escapes.
//
// pretty puts every child of a reduction that has a reduction child on its own line, indented two spaces per
// level; a reduction whose children are all terminals stays on one line.
func ToSexp(grammar *gold.Grammar, root *gold.Token, pretty bool) string {
	var out strings.Builder
	var stack []*sexpFrame
	open := func(token *gold.Token, indent int, newline bool) {
		block := false
		if pretty {
			for _, child := range token.Children {
				if child.IsReduction() {
					block = true
					break
				}
			}
		}
		if newline {
			out.WriteString("\n" + strings.Repeat("  ", indent))
		}
		out.WriteString("(" + Atom(strings.ReplaceAll(SymbolName(grammar, token), " ", "_")))
		stack = append(stack, &sexpFrame{token: token, indent: indent, block: block})
	}
	if root.IsReduction() {
		open(root, 0, false)
	} else {
		out.WriteString(Atom(root.DataText()))
	}
	for len(stack) > 0 {
		frame := stack[len(stack)-1]
		if frame.next >= len(frame.token.Children) {
			out.WriteString(")")
			stack = stack[:len(stack)-1]
			continue
		}
		child := frame.token.Children[frame.next]
		frame.next++
		switch {
		case child.IsReduction():
			if !frame.block {
				out.WriteString(" ")
			}
			open(child, frame.indent+1, frame.block)
		case frame.block:
			out.WriteString("\n" + strings.Repeat("  ", frame.indent+1) + Atom(child.DataText()))
		default:
			out.WriteString(" " + Atom(child.DataText()))
		}
	}
	return out.String()
}

// Atom returns value as an S-expression atom: bare when safe, otherwise quoted and escaped (see ToSexp).
func Atom(value string) string {
	bare := value != ""
	for _, c := range value {
		if c < '!' || c > '~' || strings.ContainsRune(`()";\`, c) {
			bare = false
			break
		}
	}
	if bare {
		return value
	}
	replacer := strings.NewReplacer(`\`, `\\`, `"`, `\"`, "\n", `\n`, "\r", `\r`, "\t", `\t`)
	return `"` + replacer.Replace(value) + `"`
}
