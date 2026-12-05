# Kessels GOLD engine – Zig port

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
Plain Zig, standard library only. Tested with Zig 0.17.1 (the standard library changes a lot between releases, in
particular `std.Io`, `std.process.Init` and `std.ArrayList`; other versions will probably need small changes).

## Build and run the sample

There is no `build.zig`: the engine is a module that is handed to the compiler on the command line.

```sh
zig build-exe --dep gold -Mroot=sample/sample.zig -Mgold=src/gold.zig -femit-bin=sample_zig && ./sample_zig
```
Output must equal `../docs/expected_output.txt`. In your own program, `const gold = @import("gold");`.

## Usage

```zig
const std = @import("std");
const gold = @import("gold");
const calc = @import("Calc_grammar.zig");          // made by templates/Zig - Kessels - Engine grammar.zig.pgt

pub fn main(init: std.process.Init) !void {
    var parser = try gold.Parser.init(init.gpa, calc.create());   // builds the flat tables once
    defer parser.deinit();
    var result = try parser.parseString("1 + 2", .{ .trim_reductions = true });
    defer result.deinit();                                        // frees every token of the tree
    if (result.isAccepted()) {
        const text = try gold.tree.text(init.gpa, result.token.?);
        defer init.gpa.free(text);
    }
}
```
`parseFile(io, path, options)` reads a file (BOM sniffing, default UTF-8); `parse(text, options)` takes a `Utf16Text`.

## Memory

* A `ParseResult` owns an arena that holds the tokens, the errors and (for `parseString`/`parse`) a UTF-16 copy of the
  input. Call `result.deinit()` once; tokens and `token.data` slices are valid until then. `parseBorrowed` does not copy the
  text, so `text.units` must outlive the result.
* `Lexer` and `DfaTokenizer` allocate from an allocator you pass (use an arena). Diagnostics build their strings from the
  allocator you pass too, and never free them one by one: use an arena.
* Functions in `gold.tree` that return a slice or string allocate it from the `gpa` you pass; you free it.
* The only error the engine itself returns is `error.UnknownSyncToken` (and `error.OutOfMemory`). `memory_error` is never
  produced: running out of memory is an `OutOfMemory` error value.

## Mapping (module `gold`)

| C | Zig |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | enums `SymbolKind` (`.@"error"`), `ActionKind`, `ParseStatus` (same numbers) |
| `SymbolStruct`…`GrammarStruct` | structs `Symbol`, `DfaEdge`, `DfaState`, `Rule`, `LalrAction`, `LalrState`, `Grammar`, `CharSet`: constant data, built at compile time by the generated grammar file |
| `FindChar()` | `CharSet.contains` (linear < 11 units, else binary search); `CharSet.fromUnits` sorts at compile time |
| `InputBuf/InputSize` | `Utf16Text` (`fromUtf8`, `fromFile`, `fromBytes`, `fromUnits`) |
| `TokenStruct` | `Token` (allocated from a `TokenPool`) |
| `RetrieveToken`, `ReadString` | `DfaTokenizer` |
| `ParseToken` | `LalrMachine` (iterative) |
| `Parse`, `ParseCleanup` | `Parser`, `ParseResult`, `Failure` |
| `Debug` + `fprintf` | `Trace` (`Trace.toWriter(&writer)`), `ParserOptions` |
| `DeleteTokens` | `ParseResult.deinit` |

## Notes

* `Token.data` is a `?[]const u16` view into the input (zero copy); `null` for reductions and EOF. Offsets, lines and columns
  are UTF-16 code units like every other port. `Token.rule` is the rule index of a reduction and -1 for a terminal.
* Grammar tables are compile-time constants (`pub const grammar` in the generated file); no allocation, no start-up cost.
  Names and rule descriptions are written as multiline string literals, so any character is allowed in them. Big character
  sets make the compiler work (they are sorted at compile time); `@setEvalBranchQuota` is set high for that.
* Strings are UTF-8 (`[]const u8`) at the API: `Diagnostic.message`, `Found.text`, `tree.text`. A lone surrogate becomes U+FFFD.
* Rendering takes a `*std.Io.Writer`: `diagnostics.renderText(w, d, text)`, `renderJson(a, w, d, pretty)`,
  `renderLsp(a, w, d, pretty, tool)`; `textAlloc` and `formatError(s)` return strings.
* Tree walking: `tree.walk(gpa, root)` gives a `Walker` (`while (try walker.next()) |t|`); `tree.visit(gpa, root, &visitor)` calls
  the visitor's `pub fn enter(*Visitor, *const Token) bool` and `leave(...)` (both optional); `findAll`/`findFirst` take a context
  and a predicate function.
* The typed-AST visitor is duck typed: `ast.accept(R, node, &visitor)` calls `visitor.visit_<Kind>(node)` when the visitor type
  declares it as `pub`, else `visitDefault`, else visits the children and returns zero (see `templates/ast_test.zig`).
* Streaming lexer: `Lexer.initStreaming(allocator, &tables, null)`, `feed(utf8)` / `feedUnits(units)`, `finish()`, `next()`
  returns null with `status == .need_more` when it needs more text.
* `std.Io` (Zig 0.17): programs get `std.process.Init` (`init.gpa`, `init.io`, `init.minimal.args`); `parseFile` and
  `Utf16Text.fromFile` take the `io`.

## Performance

`bench/run.sh [megabytes] [rounds]` (ReleaseFast, 6 MB Calc input, 3,988,363 tokens): tokenizer about 16 MB/s, full parse
about 4 MB/s on the test machine. That is slower than the other compiled ports (see `../docs/PERFORMANCE.md`); a token is 64
bytes and the run is dominated by writing and page-faulting 250 MB of tokens. It was not tuned further.

Docs: `../docs/DIAGNOSTICS.md`, `HINTS.md`, `LEXER.md`, `TREE.md`, `RECOVERY.md`. Templates: `templates/run_test.sh`.
