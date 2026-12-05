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

The same failure is also available as **data** — a `Diagnostic` object — that editors and CI can consume, and can be
rendered as text, JSON or an LSP `Diagnostic`. The output of every renderer is **byte-identical in all 16 languages**
(the tests in `tools/diag/` enforce it).

## Data step and render step
`format_error` is two steps. `diagnose` builds a `Diagnostic` from the parse result and needs no source text;
a renderer turns it into a string. `format_error(...) = render_text(diagnose(...), text)`.

```
result = parser.parse(text)
d = diagnose(grammar, result, "input.txt")        # None/null/nil when the parse was accepted
render_text(d, text)                              # the compiler-style message above (needs the text)
render_json(d)                                    # {"severity":"error","code":"syntax-error",...}
render_lsp(d)                                     # an LSP Diagnostic object
diagnose_all(grammar, result, "input.txt")        # every error of a parse with recovery (a list)
render_json_list(all) / render_lsp_list(all)      # arrays; the LSP array is `diagnostics` of publishDiagnostics
```

### The `Diagnostic`
| field | meaning |
|---|---|
| `severity` | always `"error"` |
| `code` | `syntax-error`, `lexical-error`, `tokenizer-error`, `comment-error` or `memory-error` |
| `message` | the first line of the text form without `error: ` |
| `label` | the underline label (`unexpected token`, `expected `A` here`, …); null without a token |
| `source` | the `source_name` passed to `diagnose` |
| `range` | `start`/`end`, each `{offset, line, column}`; null without a token. `offset` is a UTF-16 unit index; `line` and `column` are 1-based; `end` is exclusive. It is the offending token's extent |
| `found` | `{symbol, text}`: the grammar symbol name and the token text (null at the end of input; lone surrogates become U+FFFD); null without a token |
| `expected` | the grammar's terminal names in index order with `"EOF"` last — raw names, not the backticked display form. Empty unless the error is a syntax error |
| `hints` | suggestions, see [Hints and "did you mean"](#hints-and-did-you-mean): a list of `{kind, message, replacement}`, usually empty |

A memory error has no range, found or label.

### JSON
Fixed key order: `severity code message label source range found expected hints` (a hint is `kind message replacement`). Compact has no spaces; pretty is the layout of
`JSON.stringify(value, null, 2)` (empty arrays are `[]`). Only `" \ \b \f \n \r \t` and the other control
characters (`\u00xx`, lowercase) are escaped; everything else is raw UTF-8. Each port has its own tiny writer, so there is
no JSON library dependency.

```json
{"severity":"error","code":"syntax-error","message":"expected `Number`, `-` or `(`, found `+`","label":"unexpected token","source":"crlf.input","range":{"start":{"offset":5,"line":2,"column":1},"end":{"offset":6,"line":2,"column":2}},"found":{"symbol":"+","text":"+"},"expected":["Number","-","("],"hints":[]}
```

### LSP
`render_lsp` produces a [`Diagnostic`](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#diagnostic):
`range` with 0-based `line`/`character` (UTF-16 units, which is what the columns are), `severity` 1 (Error), `code`,
`source` (default `"kessels-gold"`, a parameter) and `message`. What LSP has no field for goes in `data`:
`{file, label, found, expected, hints}`. A diagnostic without a range gets `0:0`–`0:0`. `render_lsp_list` is the array to put in
`textDocument/publishDiagnostics`.

```json
{"range":{"start":{"line":1,"character":0},"end":{"line":1,"character":1}},"severity":1,"code":"syntax-error","source":"kessels-gold","message":"expected `Number`, `-` or `(`, found `+`","data":{"file":"crlf.input","label":"unexpected token","found":{"symbol":"+","text":"+"},"expected":["Number","-","("],"hints":[]}}
```

## API (names follow each language's conventions)

| | |
|---|---|
| `diagnose(grammar, result, source_name)` | the data step: a `Diagnostic`, or none when the parse was accepted |
| `diagnose_all(grammar, result, source_name)` | every error of a parse with recovery, else the single error, else an empty list |
| `render_text(diagnostic, text)` | the compiler-style message |
| `render_json(diagnostic, pretty)` / `render_json_list(list, pretty)` | JSON object / array |
| `render_lsp(diagnostic, pretty, tool)` / `render_lsp_list(list, pretty, tool)` | LSP `Diagnostic` / `diagnostics` array |
| `format_error(grammar, result, text, source_name)` | `render_text(diagnose(…), text)`: message for a failed parse, `None`/null/empty when the parse was accepted |
| `exact_expected_symbols(grammar, lalr_stack)` | the terminals that can really follow, found by dry-running every terminal on the parse stack (used for `expected …`) |
| `expected_symbols(grammar, lalr_state)` | the older, cheaper list: the terminals one LALR state has actions for (kept as the fallback when `lalr_stack` is empty) |
| `LalrMachine.accepts(grammar, states, symbol)` | the dry run itself: would `symbol` be accepted from this state stack? Works on a copy |
| `ParseResult.lalr_stack` | for syntax errors: the LALR state stack (bottom to top) before the failing token caused any reduction |

`text` is the `Utf16Text` that was parsed; `source_name` is shown after `-->`.

Spelling per language: Python/Ruby `snake_case` (`render_json_list`); JavaScript/TypeScript/PHP/Java `camelCase`
(`renderJsonList`; PHP and Ruby keep them on the `Diagnostics` class/module; Java's `Diagnostics.diagnose` returns a
`Diagnostic` record with nested `Position`, `Range`, `Found`); C# `PascalCase` (`RenderJsonList`; the range type is
`SourceRange` to avoid `System.Range`); Go `Diagnose`, `RenderJSON`, `RenderJSONList`, `RenderLSP` (nil pointer = accepted);
Rust `diagnose` returns `Option<Diagnostic>`; C++ `std::optional<Diagnostic>`; Delphi
`Diagnose(grammar, result, source, out D): Boolean`, `RenderJson`, `RenderLsp`, `RenderText` (`Label` is a keyword, so the
field is `Caption`, with `HasCaption`/`HasRange`/`HasFound`).
D `camelCase` free functions (`diagnose` returns `Nullable!Diagnostic`, empty = accepted; `renderJsonList`; `label`, `range` and
`found` are `Nullable`; strings are UTF-8 `string`, a lone surrogate in the found text becomes U+FFFD).
Dart: `Diagnostics.diagnose` returns a nullable `Diagnostic`; `Diagnostics.renderJson(d, pretty: true)`. Swift: `Diagnostics.diagnose`
returns `Diagnostic?`; `renderJson(d, pretty:)`, `renderLsp`, `formatError(s)`. C: `gold_diagnose(&arena, grammar, &failure, name, &d, &err)` fills a `GoldDiagnostic`; the renderers append to a `GoldBuf` (`gold_render_json(&buf, &d, pretty)`) and every string comes from the arena (UTF-8). Zig: `diagnostics.diagnose(a, grammar, failure, name)` returns
`?Diagnostic` (`failure` is `result.failure()`); the renderers write to a `*std.Io.Writer` (`renderJson(a, w, d, pretty)`), every
string is built from the allocator `a` (use an arena) and is UTF-8.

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
The generated interpreter skeletons (`templates/`) accept `--pretty` (= `--diagnostics=text`) to use it, or
`--diagnostics=text|json|json-pretty|lsp` to choose the renderer; the JSON and LSP forms are one line (pretty: indented)
on stdout, exit status 1. Without a flag they print the original one-line messages of the C template.

## Hints and "did you mean"
A short how-to is in [`HINTS.md`](HINTS.md).

When the parser stops at a word that is *almost* a keyword the grammar expects there, the diagnostic carries a hint:

```
error: expected `then` or `+`, found `thne`
 --> input.txt:1:6
  |
1 | if x thne y = 1;
  |      ^^^^ unexpected token
  = help: did you mean `then`?
```

```json
"hints":[{"kind":"did-you-mean","message":"did you mean `then`?","replacement":"then"}]
```

`kind` is `did-you-mean`, `message` is the sentence shown to a person and `replacement` is the text that would replace the
diagnostic's `range` (a quick-fix for an editor). In JSON/LSP it is in `hints` (LSP: `data.hints`); the text renderer
prints one ` = help:` line per hint under the underline, in the gutter of the error line.

How the suggestion is chosen (`did_you_mean(grammar, found_symbol, found_units, expected)`, public in every port together
with `edit_distance` and `lexes_as`):
* Only for a **syntax error at a token with text**. The found text must be a word (ASCII letters, digits and `_`, not
  starting with a digit) of 2 to 64 UTF-16 units, and not itself a keyword spelled correctly (`print if;` is a misplaced
  keyword, not a typo).
* Candidates are the terminals in the `expected` list whose **name is a word that the grammar's own DFA reads back as that
  terminal**: `then` qualifies, the class `Number` does not (it lexes as an identifier), so class names are never
  suggested. A name that happens to match its own pattern, such as an identifier class called `Id`, is skipped when
  the found token already is that class, and is excluded by the "keyword spelled correctly" rule otherwise.
* Distance is the optimal-string-alignment (Damerau-Levenshtein) distance on UTF-16 units: insert, delete, substitute or swap
  two neighbours, each 1. ASCII letters compare case-insensitively, so `THEN` is distance 0 from `then` (and is suggested
  because it is not spelled the same).
* The distance must not exceed `max(1, max(len(found), len(candidate)) / 3)` (integer division); the nearest candidate
  wins, the first in terminal index order on a tie. At most one hint per diagnostic.

Known limits: the error is reported at the first token the parser cannot accept. A misspelled keyword that is itself a
valid identifier (`pritn 1;` at the start of a statement) parses as an identifier, so the error shows up one token later
and there is nothing to suggest (`tools/pgt/recover_expected.txt`, hint case 10). The match uses terminal *names*, so a
grammar whose keyword terminals are named differently from their text gets no suggestions for them. No hint is made for
punctuation or for a missing token.

## Tests
`tools/diag/check.sh` runs a generated interpreter over `tools/diag/cases` four times (`--pretty`, `--diagnostics=json`,
`--diagnostics=json-pretty`, `--diagnostics=lsp`) and compares with `tools/diag/expected/<case>.{out,json,jsonp,lsp}`;
every language's `templates/run_test.sh` calls it. The cases include JSON escaping (`quote`, `backslash`, `ctrl`),
non-ASCII (`unicode`) and a lone surrogate (`astral`, an emoji that the lexer reports one UTF-16 unit at a time).
The hint cases run on the keyword grammar `tools/pgt/kw_grammar.json` (`make_kw_grammar.py`: SLR(1) tables and a DFA with keywords next to an identifier class); they are the last section of every language's recovery test and of `tools/pgt/recover_expected.txt`. That oracle also contains the `json:` and `lsp:` list renderings of every
recovered error set. The expected files were recorded with the Python implementation and checked by hand.

## Limits
* The text form's underline length is `end.offset - start.offset` of the token, as before.
* The expected list is exact for the grammar's LALR tables. Before this change the list came from the state *where the error
  was detected*, which is after the parser had performed the reductions that LALR lookahead merging allows on a token that is
  really wrong; e.g. `(1 + 2` at end of input reported `+`, `-` or `)` but not `*`/`/`, and `1 2` wrongly listed `)`. The
  dry run on the pre-reduction stack fixes both (`tools/diag/cases/{paren_eof,paren_two,mult_eof,unclosed,two_numbers}`).
* Cost: one dry run per terminal, only when a message is built, with a linear action scan per step; fine for error paths,
  not meant for per-keystroke use on huge grammars.
* Hints: only "did you mean" for keywords (above); no suggestions for missing or extra punctuation.
* The comment-error and >6-expected paths are unit-tested only in the Python reference (`python/tests`); the other ports
  share the renderer line by line and are tested end to end on the Calc grammar.
