"""Benchmark: tokenizer-only and full parse of a large Calc input. Usage: bench.py FILE [rounds]"""
import sys
import time

import gold_engine
from Calc_grammar import create_Calc_grammar
from gold_engine import DfaTokenizer, ParseStatus, Parser, ParserOptions, Utf16Text

rounds = int(sys.argv[2]) if len(sys.argv) > 2 else 3
text = Utf16Text.from_file(sys.argv[1])
grammar = create_Calc_grammar()
mb = len(text) / 1e6
parser = Parser(grammar, ParserOptions(trim_reductions=True))
tables = gold_engine.FlatTables(grammar) if hasattr(gold_engine, "FlatTables") else grammar
best_lex = best_parse = float("inf")
tokens = 0
for _ in range(rounds):
    start = time.perf_counter()
    tokenizer = DfaTokenizer(tables, text)
    count = 0
    while tokenizer.next_token()[0] != 0:
        count += 1
    tokens = count
    best_lex = min(best_lex, time.perf_counter() - start)

    start = time.perf_counter()
    result = parser.parse(text)
    assert result.status is ParseStatus.ACCEPT, "parse failed"
    best_parse = min(best_parse, time.perf_counter() - start)
print(f"input {mb:.1f} MB, {tokens} tokens | tokenize {best_lex:.3f} s ({mb / best_lex:.2f} MB/s) | "
      f"parse {best_parse:.3f} s ({mb / best_parse:.2f} MB/s)")
