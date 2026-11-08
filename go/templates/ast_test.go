// Evaluates a Calc expression through the generated typed AST (run by run_test.sh).

package main

import (
	"fmt"
	"strconv"
	"strings"

	g "github.com/kessels/goldengine"
	"github.com/kessels/goldengine/tree"
)

func child(v *Visitor, n Node, i int) int { return v.Visit(n.Children()[i]).(int) }

func main() {
	grammar := NewCalcGrammar()
	evaluator := &Visitor{
		Ast_AddExp_AddExp_Plus_MultExp:       func(v *Visitor, n *Ast_AddExp_AddExp_Plus_MultExp) any { return child(v, n, 0) + child(v, n, 2) },
		Ast_AddExp_AddExp_Minus_MultExp:      func(v *Visitor, n *Ast_AddExp_AddExp_Minus_MultExp) any { return child(v, n, 0) - child(v, n, 2) },
		Ast_AddExp_MultExp:                   func(v *Visitor, n *Ast_AddExp_MultExp) any { return child(v, n, 0) },
		Ast_MultExp_MultExp_Times_NegateExp:  func(v *Visitor, n *Ast_MultExp_MultExp_Times_NegateExp) any { return child(v, n, 0) * child(v, n, 2) },
		Ast_MultExp_MultExp_Div_NegateExp:    func(v *Visitor, n *Ast_MultExp_MultExp_Div_NegateExp) any { return child(v, n, 0) / child(v, n, 2) },
		Ast_MultExp_NegateExp:                func(v *Visitor, n *Ast_MultExp_NegateExp) any { return child(v, n, 0) },
		Ast_NegateExp_Minus_Value:            func(v *Visitor, n *Ast_NegateExp_Minus_Value) any { return -child(v, n, 1) },
		Ast_NegateExp_Value:                  func(v *Visitor, n *Ast_NegateExp_Value) any { return child(v, n, 0) },
		Ast_Value_Number:                     func(v *Visitor, n *Ast_Value_Number) any { number, _ := strconv.Atoi(n.Children()[0].Text()); return number },
		Ast_Value_Lparen_AddExp_Rparen:       func(v *Visitor, n *Ast_Value_Lparen_AddExp_Rparen) any { return child(v, n, 1) },
	}
	nodes := 0
	counter := &Visitor{Default: func(v *Visitor, n Node) any { nodes++; return v.VisitChildren(n) }}

	text := g.NewUtf16TextFromString("10 / 2 + 1 * (3 - 4) - -5")
	parsed := g.NewParser(grammar).Parse(text, g.ParserOptions{TrimReductions: false})
	root := BuildAst(parsed.Token)
	counter.Visit(root)
	fmt.Printf("value: %v\n", evaluator.Visit(root))
	fmt.Printf("root: %s rule %d head %d\n", root.Name(), root.Rule(), root.Head())
	fmt.Printf("nodes: %d text: %s\n", nodes, root.Text())

	// tree utilities on the generic parse tree
	top := parsed.Token
	var terminals, numbers []string
	for t := range tree.Terminals(top) {
		terminals = append(terminals, t.DataText())
	}
	fmt.Printf("terminals: %s\n", strings.Join(terminals, " "))
	for _, t := range tree.FindAll(top, func(t *g.Token) bool { return tree.SymbolName(grammar, t) == "Number" }) {
		numbers = append(numbers, t.DataText())
	}
	fmt.Printf("numbers: %s\n", strings.Join(numbers, ","))
	fmt.Printf("named: %d %s\n", len(tree.ChildrenNamed(grammar, top, "Add Exp")), tree.Text(tree.ChildNamed(grammar, top, "Mult Exp")))
	depth, maxDepth := 0, 0
	tree.Visit(top, func(*g.Token) bool {
		depth++
		maxDepth = max(maxDepth, depth)
		return true
	}, func(*g.Token) { depth-- })
	fmt.Printf("depth: %d\n", maxDepth)
	entered := 0
	tree.Visit(top, func(t *g.Token) bool { entered++; return tree.SymbolName(grammar, t) != "Value" }, nil)
	fmt.Printf("skip-value: %d\n", entered)
	fmt.Printf("sexp: %s\n", tree.ToSexp(grammar, top, false))
	small := g.NewParser(grammar).Parse(g.NewUtf16TextFromString("(1 + 2) * 3"), g.ParserOptions{TrimReductions: true})
	fmt.Println("pretty:")
	fmt.Println(tree.ToSexp(grammar, small.Token, true))
}
