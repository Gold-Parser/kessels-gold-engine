# GOLD engine – Ruby port

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
Behaviour contract: [`../docs/DESIGN.md`](../docs/DESIGN.md). Requires Ruby 3.2+ (uses `Data.define`; tested 3.3), no gems.

## Run the sample

```sh
cd ruby
ruby sample/sample.rb > /tmp/rb.txt
diff /tmp/rb.txt ../docs/expected_output.txt      # identical
```

```ruby
require 'gold_engine'            # with -Ilib
parser = GoldEngine::Parser.new(my_grammar, trim_reductions: true)
result = parser.parse_string('1 + 2')   # or parser.parse_file('in.txt') / parser.parse(Utf16Text...)
puts result.token.children.first.data_text if result.accepted?
```

## C → Ruby mapping

| C | Ruby |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | modules `SymbolKind`, `ActionKind`, `ParseStatus` (same integer values) |
| `SymbolStruct` … `GrammarStruct`, global `Grammar` | `Data.define` value objects `GrammarSymbol`, `DfaEdge`, `DfaState`, `Rule`, `LalrAction`, `LalrState`, `Grammar` (passed in) |
| `FindChar` | `CharSet#contain?` (`include?` < 11 units, else `bsearch`) |
| `InputBuf/InputSize` | `Utf16Text` (`from_string`, `from_file`, `slice`) |
| `TokenStruct` | `Token` (`data` is a `Utf16Slice`, `data_text`) |
| `RetrieveToken`, `ReadString` | `DfaTokenizer` |
| `ParseToken` | `LalrMachine` (iterative) |
| `Parse`, `ParseCleanup` | `Parser`, `ParseResult` (GC replaces `DeleteTokens`) |
| `Debug` flag | any object with `#write(line)`; `ConsoleTrace` |

## Notes
* **UTF-16 / zero-copy:** `Utf16Text` stores an `Array` of UTF-16 code units (`String#encode('UTF-16LE').unpack('v*')`, one copy at load). Ruby has no native slice type, so `Utf16Slice` (text, offset, length) is a view that never copies; `to_s` materialises a UTF-8 string.
* `Symbol` is called `GrammarSymbol` so it does not shadow `::Symbol`.
* Deviations (per the contract): no NUL check; syntax-error state is in `ParseResult#lalr_state`; comment starts use their own stack; corrupt tables yield `:syntax_error`; `MEMORY_ERROR` is never produced.

## Added for GOLD templates
* `Utf16Slice` includes `Enumerable` and has `each` (yields code units), so generated interpreters can iterate token data.

## Diagnostics
Compiler-style error messages (expected tokens, source line, caret): `GoldEngine::Diagnostics.format_error(grammar, result, text, source_name)` and `.expected_symbols(grammar, lalr_state)` (`lib/gold_engine/diagnostics.rb`). Format and rules: `docs/DIAGNOSTICS.md`.

## Performance
The parser compiles the grammar into flat lookup tables once (`FlatTables`); share one per grammar when using the tokenizer or LALR machine directly. See `docs/PERFORMANCE.md` and run `ruby/bench/run.sh`.

## Lexer and streaming
Tokens carry `end_line`/`end_column` and absolute UTF-16 `offset`/`end_offset`. `Lexer` yields the significant terminals
(comments and white space skipped) without building a tree, and a streaming lexer accepts the input in chunks with a token
stream identical to whole-text lexing. The parser reads its tokens through the same class. Details, per-language names
and limits (no push parser; token views valid until the next `feed`): [`../docs/LEXER.md`](../docs/LEXER.md).

```ruby
lexer = GoldEngine::Lexer.new(grammar, GoldEngine::Utf16Text.from_string("1 + 2"))
lexer.each { |token| puts "#{token.data_text} #{token.offset}..#{token.end_offset}" }

lexer = GoldEngine::Lexer.streaming(grammar)
chunks.each { |chunk| lexer.feed(chunk); lexer.each { |token| ... } }
lexer.finish
lexer.each { |token| ... }          # lexer.status => :ok, :need_more, :lexical_error, ...
```

## Exact expected lists
`format_error` lists exactly the terminals that can follow: `Diagnostics.exact_expected_symbols(grammar, result.lalr_stack)` dry-runs every terminal on the parse stack as it was before the failing token caused any reduction (`LalrMachine` journals popped states for this). See `docs/DIAGNOSTICS.md`.

## Error recovery

Report several errors per input by skipping to a synchronizing token: `Parser.new(grammar, sync_tokens: [";", "}"])` then `result.errors`, `result.tree`, `GoldEngine.format_errors(...)`. Off unless sync tokens are given. See `../docs/RECOVERY.md`.
