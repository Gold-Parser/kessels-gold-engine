# Kessels GOLD engine – TypeScript

Port of the Kessels engine for GOLD (c) Jeroen C. Kessels, v1.8, 2006. Strict TypeScript, ESM (`NodeNext`), no runtime dependencies.

## Build and run
```bash
npm install          # dev dependencies only: typescript, @types/node
npm run sample       # tsc + node dist/sample/sample.js
```
Output must equal `../docs/expected_output.txt` (`npm run sample | diff - ../docs/expected_output.txt`).

## Usage
```ts
import { Parser, Utf16Text, ParseStatus, ConsoleTrace } from './src/index.js';
import { createSumGrammar } from './sample/sumGrammar.js';

const parser = new Parser(createSumGrammar(), { trimReductions: true });
const fromString = parser.parseString('1 + 2 // sum');
const fromFile = parser.parseFile('input.txt');                 // BOM sniffing: UTF-8 / UTF-16LE / UTF-16BE
const traced = parser.parse(Utf16Text.fromString('1 + 2'), { trace: new ConsoleTrace() });

if (fromString.status === ParseStatus.Accept) console.log(fromString.token?.children.length);
```

## C → TypeScript mapping
| C | TypeScript |
|---|---|
| `#define SYMBOL*/ACTION*/PARSE*` | `enum SymbolKind / ActionKind / ParseStatus` (same values) |
| `SymbolStruct`, `DfaEdgeStruct`, `DfaStateStruct`, `RuleStruct`, `ActionStruct`, `LalrStateStruct` | readonly interfaces in `model.ts` |
| global `Grammar` | immutable `Grammar` class, passed to `Parser` |
| `FindChar()` | `CharSet.contains()` (linear < 11 units, else binary search) |
| `InputBuf/InputSize` | `Utf16Text` (`fromString`, `fromFile`, `fromBytes`) |
| `RetrieveToken()/ReadString()` | `DfaTokenizer.nextToken()/skipLineComment()` |
| `ParseToken()` | `LalrMachine.feed()` (iterative) |
| `Parse()` | `Parser.parse()/parseString()/parseFile()` |
| `TokenStruct` | `Token` (`isReduction`, `dataText`) |
| return code + out-param | `ParseResult { status, token, lalrState }` |
| `Debug` flag + `fprintf` | `ParseTrace` interface, `ConsoleTrace` |

## Zero-copy and UTF-16
Strings are UTF-16 natively. `Utf16Text` keeps a `Uint16Array`; `slice()` returns `Uint16Array.subarray` views and `Token.data` is such a view into the input (never a copy). `Token.dataText` / `Utf16Text.toText()` materialise a `string` on demand. Views stay valid as long as the `Utf16Text` is referenced (GC keeps it alive).

## Deviations from the C code
See the top-level README (length-delimited input, separate comment stack, `lalrState` in the result, corrupt tables → `SyntaxError`, no `DeleteTokens` thanks to GC).

## Diagnostics
Compiler-style error messages (expected tokens, source line, caret): `formatError(grammar, result, text, sourceName)` and `expectedSymbols(grammar, lalrState)` (`src/diagnostics.ts`). Format and rules: `docs/DIAGNOSTICS.md`.

## Performance
The parser compiles the grammar into flat lookup tables once (`FlatTables`); share one per grammar when using the tokenizer or LALR machine directly. See `docs/PERFORMANCE.md`.

## Lexer and streaming
Tokens carry `end_line`/`end_column` and absolute UTF-16 `offset`/`end_offset`. `Lexer` yields the significant terminals
(comments and white space skipped) without building a tree, and a streaming lexer accepts the input in chunks with a token
stream identical to whole-text lexing. The parser reads its tokens through the same class. Details, per-language names
and limits (no push parser; token views valid until the next `feed`): [`../docs/LEXER.md`](../docs/LEXER.md).

```ts
import { Lexer, LexStatus } from './src/index';
for (const token of new Lexer(grammar, Utf16Text.fromString('1 + 2'))) console.log(token.offset, token.endOffset);

const lexer = Lexer.streaming(grammar);
for (const chunk of chunks) { lexer.feed(chunk); for (const token of lexer) { /* ... */ } }
lexer.finish();
for (const token of lexer) { /* ... */ }   // lexer.status tells why it stopped (LexStatus)
```

## Exact expected lists
`format_error` lists exactly the terminals that can follow: `exactExpectedSymbols(grammar, result.lalrStack)` dry-runs every terminal on the parse stack as it was before the failing token caused any reduction (`LalrMachine` journals popped states for this). See `docs/DIAGNOSTICS.md`.

## Error recovery

Report several errors per input by skipping to a synchronizing token: `new Parser(grammar, { syncTokens: [";", "}"] })` then `result.errors`, `result.tree`, `formatErrors(grammar, result, text)`. Off unless sync tokens are given. See `../docs/RECOVERY.md`.
