# Kessels GOLD engine – C11 port

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
This is a full port with the same features as the other languages (tokenizer, LALR machine, error recovery, diagnostics,
tree utilities, streaming lexer, typed AST template), written in plain C11 with the C library only. It is *not* the original
engine, which is kept in `../reference-c/`. Tested with gcc (`-std=c11 -Wall -Wextra -Wpedantic -Werror`); no other
compiler has been tried.

## Build and run the sample

```sh
cc -std=c11 -O2 -Iinclude -Isample src/*.c sample/sample.c -o sample_c && ./sample_c
```
Output must equal `../docs/expected_output.txt`. `make` does the same, and `make sample` / `make lib` (a static `libgold.a`).
In your own program: `#include "gold.h"` (the only public header) and compile `src/*.c`.

## Usage

```c
#include "Calc_grammar.h"   /* made by templates/C11 - Kessels - Engine grammar.h.pgt; include in ONE translation unit */

int main(void) {
    GoldParser parser;
    GoldParseResult result;
    gold_parser_init(&parser, Calc_grammar_create());          /* builds the flat tables once */
    GoldParserOptions options = gold_parser_options();
    options.trim_reductions = true;
    if (gold_parser_parse_utf8(&parser, "1 + 2", 5, &options, &result) == GOLD_OK && result.status == GOLD_PARSE_ACCEPT) {
        GoldBuf text;
        gold_buf_init(&text);
        gold_tree_text(result.token, &text);                    /* "1+2" */
        gold_buf_free(&text);
    }
    gold_parse_result_free(&result);                            /* frees every token of the tree */
    gold_parser_free(&parser);
}
```
`gold_parser_parse_file(parser, path, options, &result)` reads a file (BOM sniffing, default UTF-8); `gold_parser_parse`
takes UTF-16 units without copying them.

## Memory

* A `GoldParseResult` owns a `GoldArena` that holds the tokens, the errors and (for `parse_utf8` / `parse_file`) a UTF-16
  copy of the input. Call `gold_parse_result_free` once; tokens and `token->data` are valid until then. `gold_parser_parse`
  does not copy the text, so `units` must outlive the result.
* A `GoldLexer` allocates from the arena it was given (`gold_lexer_init_in`) or from its own (`gold_lexer_init`); call
  `gold_lexer_free`. A lexer must not be copied.
* Diagnostics (`gold_diagnose`, `gold_diagnose_all`) allocate from an arena you pass; renderers append to a `GoldBuf`
  (`gold_buf_free` when done). Functions that fill a `GoldTokenList` need `gold_token_list_free`.
* Running out of memory is reported as `GOLD_ERROR_NO_MEMORY` (or `GOLD_PARSE_MEMORY_ERROR`, as in the C original), never
  by aborting. The other errors are `GOLD_ERROR_IO`, `GOLD_ERROR_UNKNOWN_SYNC_TOKEN`, `GOLD_ERROR_NOT_STREAMING`,
  `GOLD_ERROR_FEED_AFTER_FINISH`.

## Mapping

| C original | This port |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | enums `GoldSymbolKind`, `GoldActionKind`, `GoldParseStatus` (same numbers) |
| `SymbolStruct`…`GrammarStruct` | structs `GoldSymbol`, `GoldDfaEdge`, `GoldDfaState`, `GoldRule`, `GoldLalrAction`, `GoldLalrState`, `GoldGrammar`, `GoldCharSet`: static data made by the generated grammar header |
| `FindChar()` | `gold_charset_contains` (linear < 11 units, else binary search); `gold_grammar_prepare` sorts the sets in place |
| `InputBuf/InputSize` | `GoldText` (`gold_text_from_utf8/bytes/file`) |
| `TokenStruct` | `GoldToken` (allocated from the arena of the result) |
| `RetrieveToken`, `ReadString` | `GoldTokenizer` |
| `ParseToken` | `GoldLalrMachine` (iterative) |
| `Parse`, `ParseCleanup` | `GoldParser`, `GoldParseResult`, `GoldFailure` |
| `Debug` + `fprintf` | `GoldTrace` (`gold_trace_to_file`), `GoldParserOptions` |
| `DeleteTokens` | `gold_parse_result_free` |

## Notes

* `token->data` is a `const uint16_t *` view into the input (zero copy) with `data_length`; `NULL` for reductions and EOF.
  Offsets, lines and columns are UTF-16 code units like every other port. `token->rule` is the rule index of a reduction and -1
  for a terminal (`gold_token_is_reduction`).
* The generated grammar header is plain static data: no allocation, no start-up cost. The character sets are writable arrays
  because `<Name>_grammar_create()` sorts them in place. Symbol names and rule descriptions are written as C string literals,
  so a name containing `"` or `\` has to be escaped by hand (the template language cannot do that). Two generated grammar
  headers define the same static names, so include each in its own translation unit (see `templates/run_test.sh`).
* Strings are UTF-8 (`char *`) at the API: `GoldDiagnostic.message`, `found.text`, `gold_tree_text`. A lone surrogate becomes U+FFFD.
* Tree walking: `GoldWalker` (`gold_walker_next` until `NULL`; iterative, so a 4M-token tree is fine), `gold_tree_visit(root,
  enter, leave, context)` (`enter` returns false to skip the children), `gold_tree_find_all/find_first` with a predicate and a context.
* The typed-AST visitor is a table: `AstVisitor.visit[Ast_<Head>_<Symbol>_...]`, `.fallback`, `.context`; `ast_accept(&v, node)` calls
  the slot of the node's kind, else the fallback, else visits the children and returns 0 (see `templates/ast_test.c`).
* Streaming lexer: `gold_lexer_init_streaming`, `gold_lexer_feed_utf8` / `feed_units`, `gold_lexer_finish`, `gold_lexer_next`
  returns the token and sets `lexer.status == GOLD_LEX_NEED_MORE` when it needs more text.
* Error recovery: `options.sync_tokens` / `sync_token_count` / `max_errors`; `result.errors`, `error_count`, `tree`, `truncated`;
  `gold_format_errors`, `gold_diagnose_all`.

## Performance

`bench/run.sh [megabytes] [rounds]` (`-O2`, 6 MB Calc input, 3,988,363 tokens): tokenizer about 66 MB/s, full parse about
32 MB/s on the test machine (see `../docs/PERFORMANCE.md`).

Docs: `../docs/DIAGNOSTICS.md`, `HINTS.md`, `LEXER.md`, `TREE.md`, `RECOVERY.md`. Templates: `templates/run_test.sh`.
