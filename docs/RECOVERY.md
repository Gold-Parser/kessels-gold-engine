# Error recovery

> Looking for a step-by-step guide? See [USING_RECOVERY.md](USING_RECOVERY.md).

By default a parse stops at the first error. With **synchronizing tokens** the parser reports several errors per
input: after a syntax error it skips ahead to a token you named (usually `;` or `}`), repairs its stack and goes on.
Recovery is off unless you name at least one token, and then everything else behaves as before. Nothing in the
tables or the templates changes; the feature lives in the parser driver and the LALR machine.

## How it works (panic mode)

1. **Syntax error** at token *t*: the error is recorded (it gets the same exact "expected" list as without recovery).
2. **Skip**: tokens are dropped until one is a synchronizing token or the end of input. The offending token itself is
   looked at first, since it may already be the synchronizing token.
3. **Unwind**: for that token the machine looks for the *deepest* stack height at which the token would be accepted
   (a dry run that follows reductions on a virtual stack, nothing is changed). The stack is cut to that height and
   the token is fed normally.
4. If **no** height accepts the token, it is dropped too and skipping continues; at the end of input the parse gives
   up without a tree (the errors found so far are kept).
5. Each recovery either shifts the synchronizing token or consumes a token, so parsing always ends.

Lexical errors and unterminated comments are recorded and the bad token is dropped, with or without a preceding
syntax error (they do not disturb the parser state). A tokenizer error (corrupt tables) still stops the parse.

Example (`Stmts` grammar of `tools/pgt/stmts_grammar.json`, sync `;` and `}`):

| Input | Result |
|---|---|
| `1 + ; 2 * 3;` | 1 error; tree has `1;` (the dangling `+` is lost) and `2 * 3;` |
| `1 2; 3 + ; 4 * ; 5;` | 3 errors, statements `1;` `3;` `4;` `5;` survive |
| `{ 1 + ; 2; } 3;` | 1 error inside the block, recovery stays inside it |
| `1 + 2; $ 3; 4 @ 5;` | 3 errors (2 lexical, 1 syntax) |
| `4; (1 + ; 5;` | 1 error, the unclosed `(` swallows the rest; tree = `4;` |
| `(1 +; 2; 3;` | 1 error, no tree (no stack entry can ever accept `;` or the end) |

The full expected output, with the rustc-style diagnostics, is `tools/pgt/recover_expected.txt`.

## API

| Concept | Meaning |
|---|---|
| `sync_tokens` | names of **terminals** (e.g. `;` `}`), empty = off. An unknown name or a nonterminal is rejected |
| `max_errors` | default 100; the parse stops after that many errors (`truncated`) |
| `errors` | every error in input order, each a result of its own, so `format_error` works on each |
| `tree` | the parse tree when the input was parsed to the end, also after recovered errors; absent otherwise |
| `truncated` | stopped because `max_errors` was reached |
| `format_errors` | all errors as rustc-style blocks, then `N errors found` |

With errors, the result's `status`, `token`, `lalr_state` and `lalr_stack` are those of the **first** error, so code
that only knows the old single-error result keeps working. Without recovery `errors` is empty and `tree` is unset.

| Language | Options | Unknown name | Results | Message |
|---|---|---|---|---|
| Python | `ParserOptions(sync_tokens=(";", "}"), max_errors=)` | `ValueError` (constructor) | `.errors .tree .truncated` | `format_errors` |
| Ruby | `sync_tokens:, max_errors:` | `ArgumentError` | `errors tree truncated` | `format_errors` |
| PHP | `new Parser($g, syncTokens: [';','}'], maxErrors:)` | `InvalidArgumentException` | `->errors ->tree ->truncated` | `Diagnostics::formatErrors` |
| JavaScript | `{ syncTokens, maxErrors }` | `Error` (constructor) | `errors tree truncated` | `formatErrors` |
| TypeScript | `ParserOptions.syncTokens / maxErrors` | `Error` (constructor) | same, typed | `formatErrors` |
| Java | `ParserOptions.withSyncTokens(..) / withMaxErrors(..)` | `IllegalArgumentException` | `errors() tree() truncated()` | `Diagnostics.formatErrors` |
| C# | `new ParserOptions(SyncTokens: [..], MaxErrors: ..)` | `ArgumentException` (Parse) | `Errors Tree Truncated` | `Diagnostics.FormatErrors` |
| Rust | `ParseOptions::default().with_sync_tokens(&[..]).with_max_errors(n)` | `parse` panics; check first with `Parser::check_sync_tokens` | `.errors .tree .truncated` | `format_errors` |
| Go | `ParserOptions{SyncTokens: []string{..}, MaxErrors: n}` | `Parse` panics; check first with `CheckSyncTokens` | `Errors Tree Truncated` | `FormatErrors` |
| C++ | `ParserOptions::sync_tokens` (`std::u16string`), `max_errors` | `std::invalid_argument` (parse) | `errors tree truncated` (`tree` is a non-owning pointer) | `format_errors` |
| Delphi | `TParseOptions.Make(..).WithSync([';','}'], n)` | `EArgumentException` (Parse) | `Errors Tree Truncated` (owned by the result) | `FormatErrors` |
| D | `ParserOptions(false, null, [";", "}"], n)` | `ArgumentException` (parse) | `errors tree truncated` | `formatErrors` |
| Dart | `ParserOptions(syncTokens: [';', '}'], maxErrors: n)` | `ArgumentError` (parse) | `errors tree truncated` | `Diagnostics.formatErrors` |
| Swift | `ParserOptions(syncTokens: [";", "}"], maxErrors: n)` | `ParserArgumentError` (parse throws) | `errors tree truncated` | `Diagnostics.formatErrors` |
| Zig | `.{ .sync_tokens = &.{ ";", "}" }, .max_errors = n }` | `error.UnknownSyncToken` (parse returns it) | `errors tree truncated` (owned by the result arena) | `diagnostics.formatErrors` |
| C | `options.sync_tokens = sync; options.sync_token_count = n; options.max_errors = n;` | `GOLD_ERROR_UNKNOWN_SYNC_TOKEN` (parse returns it) | `errors error_count tree truncated` (owned by the result arena) | `gold_format_errors` |

## Limits (honest ones)

* **Panic mode is a heuristic.** It never invents input. The recovered tree lacks what was skipped, and a statement
  cut short is kept as far as it parsed (`1 + ;` leaves `1 ;`). Use the tree for further diagnostics or tooling,
  not as a faithful AST of the file.
* A construct that is still open when the synchronizing token arrives (an unclosed `(`) cannot be resumed at that
  token: it is skipped, and the parse usually ends at the end of input with one error. If an earlier stack height
  accepts the end of input (a statement list before it), the tree is kept, otherwise there is none.
* Which tokens synchronize well depends on the grammar: separators and block closers (`;` `}` `end`). The end of
  input always synchronizes.
* No `error` productions (GOLD grammars cannot express them) and no insertion/deletion repair of single tokens.
* Cascades are limited, not impossible: one real mistake can still cause a second report when the skipped text
  contained a half-open construct. `max_errors` bounds the output.
* Parse tracing (`trace`) does not log the recovery steps.
* The dry run costs O(stack depth) per candidate height and happens only on errors; the error-free path adds one
  boolean check per parse, no per-token work.

## Tests

`tools/pgt/make_kw_grammar.py` does the same for the keyword grammar used by the "did you mean" tests (`docs/DIAGNOSTICS.md`).

`tools/pgt/make_stmts_grammar.py` builds the test grammar `stmts_grammar.json` (an SLR(1) generator that writes the
same JSON layout as `calc_grammar.json`, because GOLD Parser Builder is not available here). Every language has a
`recover_test.*` next to its template tests that expands the normal grammar template for it, runs 12 inputs (clean,
syntax, lexical, nested block, unclosed paren, end of input, multi-line, `max_errors`, recovery off) plus the
unknown-token check, and diffs the output with `tools/pgt/recover_expected.txt` (generated by the Python version).
Python additionally has `python/tests/test_recovery.py`. `./verify.sh` runs all of it.
