# Error diagnostics (all engines)

Every engine has a small `diagnostics` module that turns a failed `ParseResult` into a compiler-style message:

```
error: expected `Number`, `-` or `(`, found `+`
 --> input.txt:3:5
  |
2 |   2 *
3 |     + 3
  |     ^ unexpected token
```

The output is **byte-identical in all 11 languages** (the tests in `tools/diag/` enforce it).

## API (names follow each language's conventions)

| | |
|---|---|
| `format_error(grammar, result, text, source_name)` | message for a failed parse, `None`/null/empty when the parse was accepted |
| `exact_expected_symbols(grammar, lalr_stack)` | the terminals that can really follow, found by dry-running every terminal on the parse stack (used for `expected …`) |
| `expected_symbols(grammar, lalr_state)` | the older, cheaper list: the terminals one LALR state has actions for (kept as the fallback when `lalr_stack` is empty) |
| `LalrMachine.accepts(grammar, states, symbol)` | the dry run itself: would `symbol` be accepted from this state stack? Works on a copy |
| `ParseResult.lalr_stack` | for syntax errors: the LALR state stack (bottom to top) before the failing token caused any reduction |

`text` is the `Utf16Text` that was parsed; `source_name` is shown after `-->`.

## How the information is obtained
* **Expected tokens**: while one token is fed, `LalrMachine` journals the state of every stack entry it pops below the
  height the stack had when `feed` started. On a syntax error `error_stack()` rebuilds the stack *as it was before that
  token caused any reduction* (surviving entries + journal in reverse + the starting state) and `ParseResult.lalr_stack`
  carries it. `exact_expected_symbols` then dry-runs every terminal (and EOF) on a copy of those states: follow reduce
  actions (pop *n* states, take the goto) until a shift or accept is reached (expected) or no action exists (not expected).
  Whitespace, comment and error symbols are skipped; symbols are listed in index order with *end of input* last. Only
  states are copied, never tokens, so the dry run costs nothing on a successful parse beyond one small push per pop.
* **Position and extent**: the offending token's `line`, `column` (1-based UTF-16 units) and data length.
* **Source line**: lines are re-found in the text with the engine's own rules (LF, CRLF and a lone CR end a line).

## Layout
* `error: <message>`, then ` --> name:line:column`, a gutter as wide as the largest line number, the previous line (if any),
  the error line and a `^` underline under the token followed by a label.
* Tabs are shown as 4 spaces, other control characters as `?`; a UTF-16 low surrogate after a high surrogate has width 0,
  so one code point is one column. A token running past the end of the line is underlined to the end of the line.
  Shown token text escapes non-printable units as `[000A]` (as the C templates do) and is cut after 40 units with `...`.

| Status | message | label |
|---|---|---|
| syntax error, expected tokens known | `expected A, B or C, found X` (`found end of input` at EOF) | `unexpected token` (`unexpected end of input`); with exactly one expected token: `expected A here` |
| syntax error, nothing expected | `unexpected X` | as above |
| lexical error | `unexpected character X` | `not recognised` |
| tokenizer error | `invalid token X` | `invalid token` |
| comment error | `unterminated comment` | `comment starts here` |
| memory error | `out of memory` (no location) | |

Expected lists: 1 → `A`; 2 → `A or B`; 3..6 → `A, B or C`; more → `one of A, B, C, D, E, F or N more`.
Names are shown in backticks, EOF as `end of input`.

## Using it
```
result = parser.parse(text)
if not accepted: print(format_error(grammar, result, text, file_name))
```
The generated interpreter skeletons (`templates/`) accept `--pretty` to use it; without the flag they print the
original one-line messages of the C template.

## Limits
* The expected list is exact for the grammar's LALR tables. Before this change the list came from the state *where the error
  was detected*, which is after the parser had performed the reductions that LALR lookahead merging allows on a token that is
  really wrong; e.g. `(1 + 2` at end of input reported `+`, `-` or `)` but not `*`/`/`, and `1 2` wrongly listed `)`. The
  dry run on the pre-reduction stack fixes both (`tools/diag/cases/{paren_eof,paren_two,mult_eof,unclosed,two_numbers}`).
* Cost: one dry run per terminal, only when a message is built, with a linear action scan per step; fine for error paths,
  not meant for per-keystroke use on huge grammars.
* No "did you mean" suggestions and no fix-it hints beyond the single-expected-token label.
* The comment-error and >6-expected paths are unit-tested only in the Python reference (`python/tests`); the other ports
  share the renderer line by line and are tested end to end on the Calc grammar.
