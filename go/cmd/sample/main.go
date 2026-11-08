// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

// Command sample runs the cases of docs/DESIGN.md and prints the canonical output.
package main

import (
	"fmt"
	"os"
	"slices"
	"strings"
	"unicode/utf16"

	gold "github.com/kessels/goldengine"
	"github.com/kessels/goldengine/tree"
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

	lexerCases(g, parser, on)
}

func span(t *gold.Token) string {
	return fmt.Sprintf("%d:%d-%d:%d @%d..%d", t.Line, t.Column, t.EndLine, t.EndColumn, t.Offset, t.EndOffset)
}

func lexLine(g *gold.Grammar, status gold.LexStatus, t *gold.Token) string {
	text := ""
	if t.HasData {
		text = " '" + t.DataText() + "'"
	}
	return fmt.Sprintf("%s %s%s %s", status, g.Symbols[t.Symbol].Name, text, span(t))
}

func isEOF(g *gold.Grammar, l *gold.Lexer, t *gold.Token) bool {
	return l.Status() == gold.LexOK && g.Symbols[t.Symbol].Kind == gold.SymbolEOF
}

func lexWhole(g *gold.Grammar, tables *gold.FlatTables, source string) []string {
	lexer := gold.NewLexer(tables, gold.NewUtf16TextFromString(source), nil)
	var lines []string
	for {
		t := lexer.Next()
		lines = append(lines, lexLine(g, lexer.Status(), t))
		if isEOF(g, lexer, t) {
			return lines
		}
	}
}

func drain(g *gold.Grammar, lexer *gold.Lexer, lines []string) []string {
	for {
		t := lexer.Next()
		if lexer.Status() == gold.LexNeedMore {
			return lines
		}
		lines = append(lines, lexLine(g, lexer.Status(), t))
		if isEOF(g, lexer, t) {
			return lines
		}
	}
}

func lexChunked(g *gold.Grammar, tables *gold.FlatTables, source string, size int) []string {
	units := utf16.Encode([]rune(source))
	lexer := gold.NewStreamLexer(tables, nil)
	var lines []string
	for start := 0; start < len(units); start += size {
		_ = lexer.FeedUnits(units[start:min(len(units), start+size)])
		lines = drain(g, lexer, lines)
	}
	lexer.Finish()
	return drain(g, lexer, lines)
}

func dumpSpans(g *gold.Grammar, t *gold.Token, depth int, sb *strings.Builder) {
	sb.WriteString(strings.Repeat("  ", depth) + g.Symbols[t.Symbol].Name)
	if !t.IsReduction() {
		sb.WriteString(" '" + t.DataText() + "'")
	}
	sb.WriteString(" " + span(t) + "\n")
	for _, c := range t.Children {
		dumpSpans(g, c, depth+1, sb)
	}
}

func lexerCases(g *gold.Grammar, parser *gold.Parser, trim gold.ParserOptions) {
	tables := gold.NewFlatTables(g)
	mixed := "40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4"
	fmt.Print("== N: lexer-only token list with positions ==\n")
	fmt.Print(strings.Join(lexWhole(g, tables, mixed), "\n") + "\n\n")

	fmt.Print("== O: chunked lexing equals whole-text lexing ==\n")
	sources := []string{mixed, "1 $ 2", "1 + /* never closed", "7 // tail\r\n+ 8"}
	for i, source := range sources {
		whole := lexWhole(g, tables, source)
		n := len(utf16.Encode([]rune(source)))
		same := true
		for size := 1; size <= n; size++ {
			same = same && slices.Equal(lexChunked(g, tables, source, size), whole)
		}
		verdict := "identical"
		if !same {
			verdict = "DIFFER"
		}
		fmt.Printf("input %d: %d tokens, chunk sizes 1..%d %s\n", i+1, len(whole), n, verdict)
		for _, line := range whole {
			if !strings.HasPrefix(line, "Ok ") {
				fmt.Printf("  problem: %s\n", line)
			}
		}
	}
	fmt.Print("\n")

	fmt.Print("== P: parse tree spans ==\n")
	var sb strings.Builder
	dumpSpans(g, parser.ParseString("1 +\n 22 + 3", trim).Token, 0, &sb)
	fmt.Print(sb.String() + "\n")

	treeCases(g, parser, trim)
}

func treeCases(g *gold.Grammar, parser *gold.Parser, trim gold.ParserOptions) {
	root := parser.ParseString("1 +\n 22 + 3", trim).Token
	name := func(t *gold.Token) string { return tree.SymbolName(g, t) }
	texts := func(tokens []*gold.Token) []string {
		out := []string{}
		for _, t := range tokens {
			out = append(out, t.DataText())
		}
		return out
	}
	fmt.Print("== Q: tree utilities ==\n")
	fmt.Printf("sexp: %s\n", tree.ToSexp(g, root, false))
	fmt.Printf("pretty:\n%s\n", tree.ToSexp(g, root, true))
	fmt.Printf("text: %s\n", tree.Text(root))
	var terms []*gold.Token
	for t := range tree.Terminals(root) {
		terms = append(terms, t)
	}
	fmt.Printf("terminals: %s\n", strings.Join(texts(terms), " | "))
	var names []string
	tokens := 0
	for t := range tree.Walk(root) {
		names = append(names, name(t))
		tokens++
	}
	fmt.Printf("walk: %s\n", strings.Join(names, " "))
	fmt.Printf("find_all Number: %s\n", strings.Join(texts(tree.FindAll(root, func(t *gold.Token) bool { return name(t) == "Number" })), " "))
	fmt.Printf("find_first +: %s\n", span(tree.FindFirst(root, func(t *gold.Token) bool { return name(t) == "+" })))
	none := "(none)"
	if tree.FindFirst(root, func(t *gold.Token) bool { return name(t) == "Nope" }) != nil {
		none = "found"
	}
	fmt.Printf("find_first Nope: %s\n", none)
	fmt.Printf("child_named Expr: %s\n", tree.ToSexp(g, tree.ChildNamed(g, root, "Expr"), false))
	fmt.Printf("children_named +: %d\n", len(tree.ChildrenNamed(g, root, "+")))
	none = "(none)"
	if tree.ChildNamed(g, root, "Nope") != nil {
		none = "found"
	}
	fmt.Printf("child_named Nope: %s\n", none)
	var events []string
	tree.Visit(root, func(t *gold.Token) bool {
		events = append(events, ">"+name(t))
		return name(t) != "Expr"
	}, func(t *gold.Token) { events = append(events, "<"+name(t)) })
	fmt.Printf("visit (skip Expr children): %s\n", strings.Join(events, " "))
	fmt.Printf("quoting: %s %s %s %s\n", tree.Atom("a \"b\"\\"), tree.Atom(""), tree.Atom("x;y"), tree.Atom("tab\there"))
	deep := parser.ParseString("1"+strings.Repeat(" + 1", 20000), trim).Token
	deepTokens, deepTerminals := 0, 0
	for range tree.Walk(deep) {
		deepTokens++
	}
	for range tree.Terminals(deep) {
		deepTerminals++
	}
	fmt.Printf("deep: %d tokens, %d terminals, sexp %d chars, text %d chars\n\n", deepTokens, deepTerminals,
		len(tree.ToSexp(g, deep, false)), len(tree.Text(deep)))
}
