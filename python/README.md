# GOLD engine – Python port

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
Behaviour contract: [`../docs/DESIGN.md`](../docs/DESIGN.md). Requires Python 3.10+ (tested 3.13), no dependencies.

## Run the sample

```sh
cd python
python3 -B sample/run_sample.py > /tmp/py.txt
diff /tmp/py.txt ../docs/expected_output.txt      # identical
```
Use it from your own code with `PYTHONPATH=python` (or `pip install ./python`).

```python
from gold_engine import Parser, ParserOptions, Utf16Text
parser = Parser(my_grammar, ParserOptions(trim_reductions=True))
result = parser.parse_string("1 + 2")          # or parser.parse_file("in.txt") / parser.parse(Utf16Text...)
if result.is_accepted and result.token: print(result.token.children[0].data_text)
```

## C → Python mapping

| C | Python |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | `SymbolKind`, `ActionKind`, `ParseStatus` (`IntEnum`, same values) |
| `SymbolStruct` … `GrammarStruct`, global `Grammar` | frozen slotted dataclasses `Symbol`, `DfaEdge`, `DfaState`, `Rule`, `LalrAction`, `LalrState`, `Grammar` (passed in, no global) |
| `FindChar` | `CharSet.contains` (linear < 11 units, else `bisect`) |
| `InputBuf/InputSize` | `Utf16Text` (`from_string`, `from_file`, `slice`) |
| `TokenStruct` | `Token` (`data` memoryview, `data_text`) |
| `RetrieveToken`, `ReadString` | `DfaTokenizer` |
| `ParseToken` | `LalrMachine` (iterative) |
| `Parse`, `ParseCleanup` | `Parser`, `ParseResult` (GC replaces `DeleteTokens`) |
| `Debug` flag | `ParseTrace` protocol, `ConsoleTrace` |

## Notes
* **UTF-16 / zero-copy:** text is encoded once to native-endian UTF-16 and viewed with `memoryview(...).cast('H')`; `Token.data` is a sub-view of that buffer (no copy). `data_text` decodes on demand. `ParseResult.text` keeps the buffer alive.
* Deviations from the C code (per the contract): no NUL-terminator check; syntax-error LALR state is in `ParseResult.lalr_state` (not overwritten into `Token.symbol`); comment starts live on their own stack; corrupt tables yield `SYNTAX_ERROR`; `MEMORY_ERROR` is never produced.

## Diagnostics
Compiler-style error messages (expected tokens, source line, caret): `gold_engine.format_error(grammar, result, text, source_name)` and `expected_symbols(grammar, lalr_state)` (module `gold_engine/diagnostics.py`; unit tests: `python3 -m unittest tests.test_diagnostics` in `python/`). Format and rules: `docs/DIAGNOSTICS.md`.

## Performance
The parser compiles the grammar into flat lookup tables once (`FlatTables`); share one per grammar when using the tokenizer or LALR machine directly. See `docs/PERFORMANCE.md` and run `python/bench/run.sh`.

## Lexer and streaming
Tokens carry `end_line`/`end_column` and absolute UTF-16 `offset`/`end_offset`. `Lexer` yields the significant terminals
(comments and white space skipped) without building a tree, and a streaming lexer accepts the input in chunks with a token
stream identical to whole-text lexing. The parser reads its tokens through the same class. Details, per-language names
and limits (no push parser; token views valid until the next `feed`): [`../docs/LEXER.md`](../docs/LEXER.md).

```python
from gold_engine import Lexer, LexStatus
for token in Lexer(grammar, Utf16Text.from_string("1 + 2")):      # no tree; tokens carry line/column/end_*/offset
    print(token.data_text, token.offset, token.end_offset)

lexer = Lexer.streaming(grammar)
for chunk in chunks:
    lexer.feed(chunk)
    for token in lexer: ...                                       # stops at the end of the fed input
lexer.finish()
for token in lexer: ...                                           # the rest; lexer.status tells why it stopped
```

## Exact expected lists
`format_error` lists exactly the terminals that can follow: `exact_expected_symbols(grammar, result.lalr_stack)` dry-runs every terminal on the parse stack as it was before the failing token caused any reduction (`LalrMachine` journals popped states for this). See `docs/DIAGNOSTICS.md`.

## Error recovery

Report several errors per input by skipping to a synchronizing token: `Parser(grammar, ParserOptions(sync_tokens=(";", "}")))` then `result.errors`, `result.tree`, `format_errors(grammar, result, text)`. Off unless sync tokens are given. See `../docs/RECOVERY.md`.
