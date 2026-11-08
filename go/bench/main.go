//go:build ignore

// Benchmark: tokenizer-only and full parse of a large Calc input. Usage: bench FILE [rounds]
package main

import (
	"fmt"
	"os"
	"strconv"
	"time"

	g "github.com/kessels/goldengine"
)

func main() {
	rounds := 5
	if len(os.Args) > 2 {
		rounds, _ = strconv.Atoi(os.Args[2])
	}
	text, err := g.NewUtf16TextFromFile(os.Args[1])
	if err != nil {
		panic(err)
	}
	grammar := NewCalcGrammar()
	mb := float64(text.Len()) / 1e6
	parser := g.NewParser(grammar)
	tables := g.NewFlatTables(grammar)
	bestLex, bestParse, tokens := 1e9, 1e9, 0
	for r := 0; r < rounds; r++ {
		start := time.Now()
		tk := g.NewDfaTokenizer(tables, text)
		count := 0
		for {
			if t, _ := tk.NextToken(); !t.HasData {
				break
			}
			count++
		}
		tokens = count
		bestLex = min(bestLex, time.Since(start).Seconds())

		start = time.Now()
		result := parser.Parse(text, g.ParserOptions{TrimReductions: true})
		if result.Status != g.ParseAccept {
			panic("parse failed")
		}
		bestParse = min(bestParse, time.Since(start).Seconds())
	}
	fmt.Printf("input %.1f MB, %d tokens | tokenize %.3f s (%.0f MB/s) | parse %.3f s (%.0f MB/s)\n",
		mb, tokens, bestLex, mb/bestLex, bestParse, mb/bestParse)
}
