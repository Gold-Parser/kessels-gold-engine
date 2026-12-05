# How to use error recovery

By default a parse stops at the first error. With **error recovery** the parser reports *several* errors per input:
after a syntax error it skips ahead to a token you chose (a *synchronizing token*, such as `;` or `}`), repairs its
stack there and carries on. This guide shows how to turn it on, read the results and choose good tokens.
How it works inside, and the exact names in every language, are in [RECOVERY.md](RECOVERY.md).

## 1. Try it first: the Simple interpreter

    simple program.txt              # stops at the first error
    simple --recover program.txt    # reports every error, does not run the program

For this file (`display` starts every statement):

```
display 1 +
display (2
display 3 $ 4
assign = 5
display 6
```

`--recover` prints five errors, each pointing at the place where the parser noticed the problem, and ends with
`5 errors found`. Without the flag you only get the first one (`expected ( - Id ... found display` at line 2).
`main.cpp` shows the whole setup in a few lines: it names `display assign while if end else` as synchronizing tokens.

## 2. Turn it on in three steps

1. **Name the synchronizing tokens**: terminals of your grammar where a new construct can start or end safely.
   Recovery is off while the list is empty.
2. **Parse as usual.** Read `result.errors` (every error), `result.tree` (the parse tree, when the input was parsed
   to the end) and `result.truncated` (stopped at `max_errors`).
3. **Report.** `format_errors` turns all errors into compiler-style messages, ending in `N errors found`.

Python, with the test grammar of `tools/pgt/stmts_grammar.json` (statements ending in `;`, blocks in `{ }`):

```python
from gold_engine import Parser, ParserOptions, Utf16Text, format_errors, tree

grammar = create_Stmts_grammar()
parser = Parser(grammar, ParserOptions(sync_tokens=(";", "}"), max_errors=50))

text = Utf16Text.from_string("1 + ; 2 * 3; 4 4; 5;")
result = parser.parse(text)

print(len(result.errors), "error(s), truncated:", result.truncated)
for error in result.errors:                      # each one is a result of its own: error.token, error.status, ...
    print(f"  line {error.token.line}, column {error.token.column}")
print(format_errors(grammar, result, text, "input.txt"))
if result.tree is not None:
    print(tree.to_sexp(grammar, result.tree))
```

Output (this exact program was run):

```
2 error(s), truncated: False
  line 1, column 5
  line 1, column 16
error: expected `Number` or `(`, found `;`
 --> input.txt:1:5
  |
1 | 1 + ; 2 * 3; 4 4; 5;
  |     ^ unexpected token

error: expected `+`, `-`, `*` or `;`, found `4`
 --> input.txt:1:16
  |
1 | 1 + ; 2 * 3; 4 4; 5;
  |                ^ unexpected token

2 errors found
(Stmts (Stmts (Stmts (Stmts (Stmt (Expr (Term (Factor 1))) ";")) (Stmt (Expr (Term (Term (Factor 2)) * (Factor 3))) ";")) (Stmt (Expr (Term (Factor 4))) ";")) (Stmt (Expr (Term (Factor 5))) ";"))
```

Both mistakes are found, and the statements around them survive in the tree. The half statement `1 +` is lost, and
only `4` of `4 4;` is kept: the tree holds what parsed, not what was skipped.

## 3. The same in every language

Each line below enables recovery with `;` and `}` and reads the results (all of them are exercised by the
`recover_test.*` file of the language, see section 7).

| Language | Enable | Read |
|---|---|---|
| Python | `Parser(g, ParserOptions(sync_tokens=(";", "}"), max_errors=50))` | `result.errors`, `result.tree`, `format_errors(g, result, text, name)` |
| Ruby | `Parser.new(g, sync_tokens: [';', '}'], max_errors: 50)` | `result.errors`, `result.tree`, `Diagnostics.format_errors(g, result, text, name)` |
| PHP | `new Parser($g, false, null, [';', '}'], 50)` | `$result->errors`, `$result->tree`, `Diagnostics::formatErrors($g, $result, $text, $name)` |
| JavaScript / TypeScript | `new Parser(g, { syncTokens: [';', '}'], maxErrors: 50 })` | `result.errors`, `result.tree`, `formatErrors(g, result, text, name)` |
| Java | `new Parser(g).parse(text, ParserOptions.defaults().withSyncTokens(";", "}").withMaxErrors(50))` | `result.errors()`, `result.tree()`, `Diagnostics.formatErrors(g, result, text, name)` |
| C# | `parser.Parse(text, new ParserOptions(false, null, new[] { ";", "}" }, 50))` | `result.Errors`, `result.Tree`, `Diagnostics.FormatErrors(g, result, text, name)` |
| Rust | `parser.parse(&text, ParseOptions::default().with_sync_tokens(&[";", "}"]).with_max_errors(50))` | `result.errors`, `result.tree`, `format_errors(&g, &result, &text, name)` |
| Go | `parser.Parse(text, gold.ParserOptions{SyncTokens: []string{";", "}"}, MaxErrors: 50})` | `result.Errors`, `result.Tree`, `gold.FormatErrors(grammar, result, text, name)` |
| C++ | `options.sync_tokens = {u";", u"}"}; options.max_errors = 50; parser.parse(text, options)` | `result.errors`, `result.tree` (a pointer), `format_errors(g, result, *text, name)` |
| Delphi | `Parser.Parse(Text, TParseOptions.Make(False).WithSync([';', '}'], 50))` | `Result.Errors`, `Result.Tree`, `FormatErrors(G, Result, Text, Name)` |
| D | `parser.parse(text, ParserOptions(false, null, [";", "}"], 50))` | `result.errors`, `result.tree`, `formatErrors(g, result, text, name)` |
| Dart | `parser.parse(text, ParserOptions(syncTokens: [';', '}'], maxErrors: 50))` | `result.errors`, `result.tree`, `Diagnostics.formatErrors(g, result, text, name)` |
| Swift | `try parser.parse(text, options: ParserOptions(syncTokens: [";", "}"], maxErrors: 50))` | `result.errors`, `result.tree`, `Diagnostics.formatErrors(g, result, text, name)` |
| Zig | `try parser.parse(text, .{ .sync_tokens = &.{ ";", "}" }, .max_errors = 50 })` | `result.errors`, `result.tree`, `diagnostics.formatErrors(a, g, &result, text, name)`; free with `result.deinit()` |
| C | `options.sync_tokens = sync; options.sync_token_count = 2; options.max_errors = 50; gold_parser_parse_utf8(&p, src, len, &options, &result)` | `result.errors`, `result.tree`, `gold_format_errors(&buf, &arena, g, &result, units, length, name)`; free with `gold_parse_result_free(&result)` |

Things that differ between languages:

* **Unknown token names** are rejected: a name that is not a terminal of the grammar (a typo, a nonterminal) is an
  error, not silently ignored. Python, Ruby, PHP, JS/TS and Java raise it when the parser is created; C#, C++ and
  Delphi when parsing; Rust and Go **panic in `parse`**, so check first with `Parser::check_sync_tokens(&[..])` /
  `parser.CheckSyncTokens([]string{..})` if the names come from a user.
* **Ownership**: in C++ `result.tree` does not own the tree (the result does); in Delphi the result frees it.
* **`format_errors` returns nothing for a clean parse** (null/None/empty), so `if message:` works as a check.
* Terminal names are the ones in the grammar's symbol table, e.g. `;`, `}`, `end`, `Id`; keywords of a
  case-insensitive grammar use the case written in the grammar (`display`, not `DISPLAY`).

## 4. Reading the result

| Field | Meaning |
|---|---|
| `errors` | every error in input order; each is a result like the single-error one, so `format_error` works on one of them |
| `tree` | the parse tree when the parser reached the end of the input, also after recovered errors; absent when it gave up |
| `truncated` | `max_errors` was reached and the parse stopped |
| `status`, `token`, ... | those of the **first** error, exactly as without recovery |

Typical decisions:

```
if no errors                     -> use the tree
elif tree is present             -> report the errors; the tree is good enough for an outline, completion, ...
else (tree absent or truncated)  -> report the errors only
```

**Do not execute or compile a recovered tree.** It lacks the skipped input. The Simple interpreter, for example,
refuses to run a program when `--recover` found errors.

## 5. Choosing synchronizing tokens

A good synchronizing token is one that **starts or ends a construct** and is **acceptable at some point of the
stack**: the parser can only resume at a token that some earlier state would accept. The end of the input always
works, so there is always a way out.

| Grammar | Suggested tokens | Why |
|---|---|---|
| C-like (statements end with `;`, blocks `{ }`) | `;` `}` | end of a statement, end of a block |
| Pascal / Delphi / Ada-like | `;` `end` (`else`, `until`) | the same idea with keywords |
| Line oriented, statements start with a keyword (Simple) | every statement keyword, plus `end` `else` | a new statement can start there |
| JSON-like | `,` `}` `]` | next member, end of an object or array |

(The first row and the Simple row were tested; the others are suggestions for you to try on your grammar.)

Rules of thumb:

* **Prefer tokens that end things over tokens that open them.** `;` is usually better than `(`.
* **Do not list tokens that appear in the middle of constructs** (`,` in an argument list, `+`): recovery would
  resume inside an expression and often create a second, bogus error.
* **Test with typical mistakes**: a missing operand, a missing closing bracket, a stray character. Look at the
  number of errors and at the tree.
* A token that no part of the stack can accept is simply skipped, so a bad choice costs recovery quality, not
  correctness.

## 6. Limits you should know

* **Cascades.** One real mistake can produce a second report when the skipped text contained half a construct.
  In Simple, `while x > do ... end` gives one error at `do`, and the `end` is then reported as unexpected because the
  half-built `while` was dropped.
* **Unclosed brackets** swallow the rest of the input: one error, and no tree unless an earlier state accepts the
  end of the input.
* **No repair.** Nothing is inserted or deleted to "fix" a token; the parser only skips.
* `max_errors` (default 100) bounds the output; the result then has `truncated` set.
* Tracing (`trace`) does not log the recovery steps.

## 7. Testing your own grammar

1. Expand your grammar template and write a small driver like the snippets above.
2. Feed it ten or twenty broken files and keep the output as a golden file; that is exactly what the repository does
   for its `Stmts` grammar: `tools/pgt/recover_expected.txt` is the expected output, produced by
   `python/templates/recover_test.py` and reproduced by the `recover_test.*` of all sixteen languages.
3. Run `./verify.sh` (or `ONLY=<language> ./verify.sh`) to run those tests.

## 8. Quick troubleshooting

| Symptom | Likely cause |
|---|---|
| Still only one error | the sync token list is empty, or no later token of the list occurs after the first error |
| Exception or panic about an unknown sync token | misspelled name, or a nonterminal (names must be terminals of the grammar) |
| Many errors for one mistake | a sync token that appears inside constructs, or a half-open block (section 6) |
| No `tree` although errors were recovered | the parser reached the end of the input in a state that cannot finish (typically an unclosed bracket) |
| `truncated` is set | more than `max_errors` errors; raise the limit or fix the first ones |
