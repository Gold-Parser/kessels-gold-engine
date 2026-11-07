# Performance notes

## Flat tables (all engines)
Every engine compiles its public `Grammar` into primitive lookup tables once, when a `Parser` is constructed:
* **DFA**: one row of 256 entries per state for code units < 256 (the first matching edge wins, so answers are identical to
  scanning the edges); other units still scan the edges. A separate `dfa_accept` array replaces the per-state record read.
* **LALR**: a dense `state x symbol` grid of packed `(target << 3) | kind` cells (0 = no action), used up to 4,000,000 cells;
  larger grammars scan the action lists as before (first action wins in both paths).

The public `Grammar` types and the generated grammar templates are unchanged. `DfaTokenizer` / `LalrMachine` accept either
the compiled tables (share one per grammar, `FlatTables` / `flat_tables`) or a plain `Grammar` (compiled on the spot).

Each engine has a `bench/run.sh [megabytes] [rounds]` script that expands the Calc grammar template, generates input with
`tools/bench/gen_calc_input.py` and prints tokenizer-only and full-parse throughput. The compiled engines were measured
on 6 MB (3,988,363 tokens), the scripting engines on 0.5 MB (332,352 tokens); best of N rounds, one machine, so compare
before/after within a row, not across rows.

| Engine | tokenizer before -> after | full parse before -> after |
|---|---|---|
| C++ (g++ -O2) | 45 -> 187 MB/s | 16 -> 17 MB/s |
| Rust | 50 -> 156 MB/s | 20 -> 29 MB/s |
| Go | 41 -> 119 MB/s | 3 -> ~8 MB/s |
| Java | 31 -> 41 MB/s | 5 -> 9 MB/s |
| C# | 13 -> 16 MB/s | 1 -> 6 MB/s |
| JavaScript | 10 -> 27 MB/s | 2 -> 4 MB/s |
| Delphi (fpc -O3) | 20 -> 56 MB/s | 2.4 -> 3.5 MB/s |
| PHP | 1.17 -> 1.99 MB/s | 0.45 -> 0.61 MB/s |
| Python | 1.13 -> 1.77 MB/s | 0.38 -> 0.48 MB/s |
| Ruby | 1.19 -> 2.15 MB/s | 0.27 -> 0.40 MB/s |
| TypeScript | shares the JavaScript design; not benchmarked separately | |

Reading the numbers:
* Compiled languages gain 3-4x in the tokenizer. The full parse gains less because it is dominated by allocating one
  `Token` (plus a children array for reductions) per node.
* Scripting languages gain 1.5-2x in the tokenizer; the interpreter overhead of each loop iteration limits the rest.
* Calc is a tiny grammar; grammars with larger character sets and more edges per state gain more in the tokenizer.

## Side fixes found while benchmarking
* **Eager trace strings.** Go, Java, C#, Ruby, PHP and Delphi built trace messages even when tracing was off; they are now
  guarded by a trace-enabled check.
* **Deep trees.** Calc's left-recursive expression chain produces a very deep tree. Freeing it recursively overflowed the
  stack in Rust (`Token`) and Delphi (`TToken`); both now free iteratively.

## Next bottleneck: token allocation
A node pool or arena (C++/Rust/Go/Delphi), or avoiding a separate children array, is the next step for full-parse speed.
