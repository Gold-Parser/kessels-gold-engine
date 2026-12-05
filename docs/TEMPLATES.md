# GOLD Parser Builder templates

Every language folder has a `templates/` directory with the same pair of GOLD Parser Builder templates the C engine
ships with (`reference-c/templates/C - Kessels - Engine grammar.h.pgt` and `... template.c.pgt`):

| Template | Produces |
|---|---|
| `<Lang> - Kessels - Engine grammar.<ext>.pgt` | The compiled grammar tables (symbols, character sets, DFA, rules, LALR) as native source code, plus `Symbol_*` / `Rule_*` index constants. |
| `<Lang> - Kessels - Engine template.<ext>.pgt` | A runnable bare-bones interpreter skeleton: loads a file, parses it, reports lexical/syntax/comment errors, and walks the tree with one method per rule (the same output format as the C template). |

| Language | Grammar file → saved as | Interpreter → saved as |
|---|---|---|
| Python | `<Name>_grammar.py` | `<Name>.py` |
| Ruby | `<Name>_grammar.rb` | `<Name>.rb` |
| PHP | `<Name>Grammar.php` | `<Name>.php` |
| JavaScript | `<Name>Grammar.js` | `<Name>.js` |
| TypeScript | `<Name>Grammar.ts` | `<Name>.ts` |
| Java | `<Name>Grammar.java` | `<Name>.java` |
| C# | `<Name>Grammar.cs` | `<Name>.cs` |
| Rust | `<Name>_grammar.rs` | `main.rs` |
| Go | `<Name>_grammar.go` | `<Name>.go` |
| C++ | `<Name>_grammar.hpp` | `<Name>.cpp` |
| Delphi | `<Name>Grammar.pas` | `<Name>.dpr` |
| D | `<Name>_grammar.d` | `<Name>.d` |
| Dart | `<Name>_grammar.dart` | `<Name>.dart` |
| Swift | `<Name>Grammar.swift` | `main.swift` |
| Zig | `<Name>_grammar.zig` | `<Name>.zig` |
| C | `<Name>_grammar.h` | `<Name>.c` |

Extra: `javascript/templates/JSON.json.pgt` dumps the compiled grammar as a JSON document (shape of
`tools/pgt/calc_grammar.json`; layout described in the template's notes) → saved as `<Name>.json`. Language-neutral
data for tools and tests; `javascript/templates/run_test.sh` checks that the expanded output equals the source document.
GOLD fields cannot be escaped, so a symbol name or rule description containing `"` or `\` would give invalid JSON.

(Exact names are given in the `##NOTES` of each template; `<Name>` is the grammar's *Name* parameter.)

The interpreter skeletons also accept `--pretty` (`<program> --pretty file`) to print the engine's compiler-style diagnostics
(`docs/DIAGNOSTICS.md`) instead of the one-line C-template messages.

## Installing
Copy the `.pgt` files into GOLD Parser Builder's `Templates` folder (or load them via *Window > Create Skeleton Program*),
then generate the two outputs for your grammar.

## What the engines needed
The templates emit numbers (`%Kind%`, `%Action%`, `%UnicodeIndex%`) and unsorted character lists, like the C templates.
Where an engine could not consume that directly, a small method was added (listed in each `<lang>/README.md` under
"Added for GOLD templates"): `CharSet` constructors from code units (Java, C#, C++, Go), enum-from-number
conversions (Java, Rust), sorted `CharSetOf` (Delphi), `Utf16Slice#each` (Ruby). PHP, JavaScript and TypeScript needed nothing.

## How it was verified, and the limits
GOLD Parser Builder is a Windows GUI and was **not available** here. Instead `tools/pgt/pgt_expand.py` implements the
subset of the template language the templates use (see its docstring). It was validated against the two original C
templates and the unmodified C engine; its output on the Calc grammar (`tools/pgt/calc_grammar.json`) was recorded into
`tools/pgt/expected/` for seven inputs (`tools/pgt/cases/`: valid, nested, empty, lexical error, two syntax errors,
missing file). Each `<lang>/templates/run_test.sh` expands that language's templates, builds them against the engine
(warnings as errors where the toolchain allows) and requires identical output and exit codes; it then runs the `--pretty` cases of `tools/diag/` the same way. `./verify.sh` runs all of them.

Consequently: a construct the real GOLD handles differently from `pgt_expand.py` would not be caught. Known shared
limitation (also in the C template): symbol names/descriptions containing `"` or `\` are not escaped. Java: a single
character set of more than ~9000 entries exceeds the JVM 64 KB method limit.
