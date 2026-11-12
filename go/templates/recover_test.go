// Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (run by run_test.sh).
// The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
package main

import (
	"fmt"
	"strings"

	g "github.com/kessels/goldengine"
	"github.com/kessels/goldengine/tree"
)

func main() {
	grammar := NewStmtsGrammar()
	parser := g.NewParser(grammar)
	sync := []string{";", "}"}
	cases := []struct {
		source string
		sync   []string
		limit  int
	}{
		{"1 + 2; 3 * 4;", sync, 100},
		{"1 + ; 2 * 3;", sync, 100},
		{"1 2; 3 + ; 4 * ; 5;", sync, 100},
		{"{ 1 + ; 2; } 3;", sync, 100},
		{"1 + 2; $ 3; 4 @ 5;", sync, 100},
		{"(1 +; 2; 3;", sync, 100},
		{"4; (1 + ; 5;", sync, 100},
		{"1 + 2", sync, 100},
		{"1; 2 + 3", sync, 100},
		{"1 +\n;\n2 * ;\n3;", sync, 100},
		{"1 2; 3 + ; 4 * ; 5;", sync, 2},
		{"1 + ; 2;", nil, 100},
	}
	for i, c := range cases {
		text := g.NewUtf16TextFromString(c.source)
		result := parser.Parse(text, g.ParserOptions{TrimReductions: true, SyncTokens: c.sync, MaxErrors: c.limit})
		label := "sync ; }"
		if c.limit != 100 {
			label = "max_errors=2"
		} else if len(c.sync) == 0 {
			label = "no recovery"
		}
		fmt.Printf("== %d: %s  [%s] ==\n", i+1, strings.ReplaceAll(c.source, "\n", "\\n"), label)
		fmt.Printf("status: %s\n", result.Status)
		fmt.Printf("errors: %d\n", len(result.Errors))
		fmt.Printf("truncated: %t\n", result.Truncated)
		if result.Tree != nil {
			fmt.Printf("tree: %s\n", tree.ToSexp(grammar, result.Tree, false))
		} else {
			fmt.Println("tree: (none)")
		}
		if message := g.FormatErrors(grammar, result, text, "input.txt"); message != "" {
			fmt.Println("diagnostics:")
			fmt.Println(message)
			errors := g.DiagnoseAll(grammar, result, "input.txt")
			fmt.Println("json:")
			fmt.Println(g.RenderJSONList(errors, false))
			fmt.Println("lsp:")
			fmt.Println(g.RenderLSPList(errors, false, "kessels-gold"))
		}
		fmt.Println()
	}
	if parser.CheckSyncTokens([]string{"nope"}) != nil {
		fmt.Println("unknown sync token: rejected")
	} else {
		fmt.Println("unknown sync token: accepted (wrong)")
	}
}
