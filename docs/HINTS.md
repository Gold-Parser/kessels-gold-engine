# Using hints ("did you mean")

A failed parse can come back with **hints**: suggestions attached to the diagnostic. Today there is one kind,
`did-you-mean`: the parser stopped at a word that is almost a keyword the grammar expects there.

```
error: expected `then` or `+`, found `thne`
 --> input.txt:1:6
  |
1 | if x thne y = 1;
  |      ^^^^ unexpected token
  = help: did you mean `then`?
```

Hints live on the `Diagnostic` (see `DIAGNOSTICS.md`), so you get them from `diagnose`, never from a printed string.

## Get a hint

```python
from gold_engine import Parser, ParserOptions, Utf16Text, diagnose, render_text

text = Utf16Text.from_string("if x thne y = 1;")
result = Parser(grammar, ParserOptions()).parse(text)
d = diagnose(grammar, result, "input.txt")      # None when the parse was accepted

for hint in d.hints:                             # empty list when there is nothing to suggest
    print(hint.kind)          # did-you-mean
    print(hint.message)       # did you mean `then`?
    print(hint.replacement)   # then
print(render_text(d, text))                      # includes the "= help:" line
```

A `Hint` has three fields:

| field | meaning |
|---|---|
| `kind` | `did-you-mean` |
| `message` | the sentence for a person; `render_text` prints it as ` = help: <message>` |
| `replacement` | the text that would replace the diagnostic's `range` |

There is at most one hint per diagnostic. `diagnose_all` gives every error of a recovered parse, each with its own hints.

## Use it in a tool

**Quick-fix in an editor.** The hint applies to `d.range`: replace `range.start.offset .. range.end.offset` (UTF-16
units) with `replacement`. In LSP output the hints are in `data.hints`, next to `data.expected`:

```json
{"range":{"start":{"line":0,"character":5},"end":{"line":0,"character":9}},"severity":1,"code":"syntax-error",
 "source":"kessels-gold","message":"expected `then` or `+`, found `thne`",
 "data":{"file":"input.txt","label":"unexpected token","found":{"symbol":"Id","text":"thne"},
         "expected":["then","+"],
         "hints":[{"kind":"did-you-mean","message":"did you mean `then`?","replacement":"then"}]}}
```

**CI.** `render_json(d)` has `"hints":[...]` as its last key; the generated interpreters print it with
`--diagnostics=json` (or `json-pretty`, `lsp`). Without hints it is `"hints":[]`, so the key is always present.

**Auto-fix.** Re-parse after applying `replacement`; if the next error is a different one, stop. One hint fixes one
token, not a whole file.

## The same call in every language

| language | get hints | type |
|---|---|---|
| Python | `diagnose(...).hints` | `Hint` dataclass |
| Ruby | `Diagnostics.diagnose(...).hints` | `Struct` (`kind`, `message`, `replacement`) |
| PHP | `Diagnostics::diagnose(...)->hints` | `Hint` |
| JavaScript / TypeScript | `diagnose(...).hints` | `{kind, message, replacement}` / `Hint` |
| Java | `Diagnostics.diagnose(...).hints()` | `Diagnostic.Hint` record |
| C# | `Diagnostics.Diagnose(...)!.Hints` | `Hint` record |
| Rust | `diagnose(...)?.hints` | `Hint` |
| Go | `g.Diagnose(...).Hints` | `Hint` |
| C++ | `diagnose(...)->hints` | `Hint` |
| Delphi | `Diagnose(G, R, 'f', D)` then `D.Hints[I]` | `THint` |
| D | `diagnose(...).get.hints` | `Hint` struct |
| Dart | `Diagnostics.diagnose(g, r, name)!.hints` | `Hint` class |
| Swift | `Diagnostics.diagnose(g, r, name)?.hints` | `Hint` struct |
| Zig | `diagnostics.diagnose(a, g, failure, name)` → `.?.hints` | `Hint` struct (strings from the allocator `a`) |
| C | `gold_diagnose(&arena, g, &failure, name, &d, &err)` → `d.hints`, `d.hint_count` | `GoldHint` struct (strings from the arena) |

The matcher itself is public if you want to suggest from your own list of candidates: `did_you_mean(grammar,
found_symbol, found_units, expected_symbols)`, plus `edit_distance(a, b)` and `lexes_as(grammar, symbol, units)`
(`DidYouMean`, `EditDistance`, `LexesAs` in the PascalCase languages, `didYouMean` etc. in camelCase ones).

## When you get a hint, and when you don't

A hint appears only when all of these hold:

* the error is a **syntax error** at a token that has text;
* the found text is a **word** (ASCII letters, digits, `_`; not starting with a digit) of 2 to 64 UTF-16 units, and is not
  itself a correctly spelled keyword (`print if;` is a misplaced keyword, not a typo);
* an expected terminal has a **name that the grammar's own DFA reads back as that terminal** (`then` does; a class such
  as `Number` does not, so class names are never suggested);
* the edit distance is at most `max(1, max(len(found), len(candidate)) / 3)`. The distance counts insert, delete,
  substitute and swap of neighbours; ASCII case is ignored, so `THEN` suggests `then`. The nearest candidate wins, the first
  in terminal order on a tie.

Things that give **no** hint:

* `if x qqqq y` (too far), `while x d y` (one unit is too short), `if x then;` (punctuation), end of input;
* a misspelled keyword that is also a valid identifier where it appears: in `pritn 1;` the word parses as an identifier
  and the error is reported at `1`, one token later;
* keywords whose terminal name differs from their text.

## Try it

`tools/pgt/kw_grammar.json` is a small grammar with keywords next to an identifier class. Its twelve cases are the last
section of `tools/pgt/recover_expected.txt`, and every language's `templates/run_test.sh` reproduces them. Reading that
file is the quickest way to see all outputs (text, JSON, LSP) for hits and misses.
