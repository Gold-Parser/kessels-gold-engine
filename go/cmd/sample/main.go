// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

// Command sample runs the cases of docs/DESIGN.md and prints the canonical output.
package main

import (
	"fmt"
	"os"
	"strings"

	gold "github.com/kessels/goldengine"
)

func dump(g *gold.Grammar, t *gold.Token, depth int, sb *strings.Builder) {
	sb.WriteString(strings.Repeat("  ", depth))
	name := g.Symbols[t.Symbol].Name
	if t.IsReduction() {
		fmt.Fprintf(sb, "%s [rule %d: %s] @%d:%d\n", name, t.ReductionRule, g.Rules[t.ReductionRule].Description, t.Line, t.Column)
		for _, c := range t.Children {
			dump(g, c, depth+1, sb)
		}
		return
	}
	fmt.Fprintf(sb, "%s '%s' @%d:%d\n", name, t.DataText(), t.Line, t.Column)
}

func report(g *gold.Grammar, r gold.ParseResult) {
	var sb strings.Builder
	fmt.Fprintf(&sb, "status: %s\n", r.Status)
	if r.Status == gold.ParseSyntaxError {
		fmt.Fprintf(&sb, "lalr state: %d\n", r.LalrState)
	}
	switch {
	case r.IsAccepted() && r.Token == nil:
		sb.WriteString("(no tokens)\n")
	case r.IsAccepted():
		dump(g, r.Token, 0, &sb)
	case r.Token != nil:
		fmt.Fprintf(&sb, "token: '%s' @%d:%d\n", r.Token.DataText(), r.Token.Line, r.Token.Column)
	}
	sb.WriteString("\n")
	fmt.Print(sb.String())
}

func main() {
	g := sumGrammar()
	parser := gold.NewParser(g)
	off, on := gold.ParserOptions{}, gold.ParserOptions{TrimReductions: true}
	run := func(title, input string, opt gold.ParserOptions) {
		fmt.Printf("== %s ==\n", title)
		report(g, parser.ParseString(input, opt))
	}

	run("A: string, trim=off", "1 + 2 /* block */ + 3 // trailing\n", off)
	run("B: string, trim=on", "1 + 2 /* block */ + 3 // trailing\n", on)

	fmt.Println("== C: file with CRLF, trim=on ==")
	f, err := os.CreateTemp("", "gold-sample-*.txt")
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	defer os.Remove(f.Name())
	_, _ = f.WriteString("40 +\r\n  2\r\n")
	_ = f.Close()
	res, err := parser.ParseFile(f.Name(), on)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	report(g, res)

	run("D: syntax error", "1 + + 2", off)
	run("E: lexical error", "1 $ 2", off)
	run("F: unterminated comment", "1 + /* never closed", off)
	run("G: empty input", "", off)
	run("H: unicode whitespace", "1 +　2", off)

	fmt.Println("== I: trace, trim=on ==")
	report(g, parser.ParseString("1 + 2", gold.ParserOptions{TrimReductions: true, Trace: gold.ConsoleTrace{}}))

	run("J: syntax error at first token", "+ 1", off)
	run("K: nested comments", "1 /* a /* b */ c */ + 2", on)
	run("L: line comment at EOF", "1 + 2 // no newline", on)
	run("M: lone CR and CRLF line breaks", "1\r+\r\n2", on)
}
