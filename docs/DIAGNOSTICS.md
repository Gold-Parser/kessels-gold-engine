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
| `expected_symbols(grammar, lalr_state)` | the terminals that would have been accepted in an LALR state (used for `expected …`) |

`text` is the `Utf16Text` that was parsed; `source_name` is shown after `-->`.

## How the information is obtained
* **Expected tokens**: `ParseResult.LalrState` (set for syntax errors) indexes the LALR table; every action of that state whose
  symbol is a terminal (or EOF) is something the parser could have accepted. Duplicates are removed, whitespace, comment and
  error symbols are skipped, symbols are listed in index order with *end of input* last.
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
* The expected list is what the LALR state *where the error was detected* accepts. LALR merges states with equal cores, so
  the parser may perform a few reductions on a token that is really wrong before noticing, and the list can then differ from
  the exact set at the original position (e.g. `(1 + 2` at end of input reports `+`, `-` or `)` but not `*`/`/`). This is
  inherent to LALR tables (bison has the same behaviour); the position and the offending token are always exact.
* No "did you mean" suggestions and no fix-it hints beyond the single-expected-token label.
* The comment-error and >6-expected paths are unit-tested only in the Python reference (`python/tests`); the other ports
  share the renderer line by line and are tested end to end on the Calc grammar.
