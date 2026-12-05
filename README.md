# Kessels GOLD engine – ports to 16 languages

Faithful ports of Jeroen C. Kessels' GOLD Parser engine (`engine.c`/`engine.h`, v1.8, 2006):
a table-driven **DFA tokenizer + LALR(1) machine**, with comments, trim-reductions and debug trace.

| Folder | Language | Run the sample |
|---|---|---|
| `typescript/` | TypeScript (strict, ESM, Node 18+) | `npm install && npm run sample` |
| `php/` | PHP 8.1+ | `php sample/sample.php` |
| `javascript/` | JavaScript (ESM, Node 18+) | `node sample/sample.js` |
| `java/` | Java 17+ | see README (javac) |
| `csharp/` | C# / .NET 8 | `dotnet run --project Sample` |
| `rust/` | Rust 2021, no deps | `cargo run --example sample` |
| `go/` | Go 1.21+, stdlib only | `go run ./cmd/sample` |
| `python/` | Python 3.10+ | `PYTHONPATH=. python3 sample/run_sample.py` |
| `cpp/` | C++20 | see README (g++/CMake) |
| `ruby/` | Ruby 3.x | `ruby -I lib sample/sample.rb` |
| `delphi/` | Delphi 10.4+ (compile-tested with Free Pascal, Delphi mode) | see README |
| `d/` | D (tested with LDC 1.36; no dependencies beyond Phobos) | see README (`ldc2`) |
| `dart/` | Dart 3 (tested with 3.14.2; no packages) | `dart compile exe sample/sample.dart` (see README) |
| `swift/` | Swift 5.9+ (tested with 6.0.3 on Linux; no packages) | see README (`swiftc`) |
| `zig/` | Zig (tested with 0.17.1; std only, arena-owned results) | see README (`zig build-exe`) |
| `c/` | C11 (tested with gcc; C library only, arena-owned results; a full port, not the original in `reference-c/`) | `cc -Ic/include -Ic/sample c/src/*.c c/sample/sample.c` (see README) |

Common design (details in `docs/DESIGN.md`): UTF-16 code units everywhere; immutable `Grammar` passed in (no global);
`Utf16Text` (from string / file, BOM sniffing, zero-copy slices) → `DfaTokenizer` → `LalrMachine` → `Parser` → `ParseResult`;
optional `ParseTrace` sink replacing the `Debug` flag; same numeric enum values as the C `#define`s.

## Error diagnostics
Every engine can render a failed parse as a compiler-style message (expected tokens, the source line, a caret under the
offending token); output is identical in all languages. The same failure is a `Diagnostic` object (position, expected
list, message) that renders as text, JSON or an LSP `Diagnostic` (`diagnose` + `render_text` / `render_json` /
`render_lsp`; misspelled keywords get a "did you mean" hint; templates take `--diagnostics=text|json|json-pretty|lsp`). See `docs/DIAGNOSTICS.md`.

## Token spans, lexer-only and streaming API
Tokens carry `end_line`/`end_column` and absolute UTF-16 `offset`/`end_offset`. A `Lexer` yields the significant terminals
without building a tree and can be fed in chunks (`Lexer.streaming`, `feed`, `finish`) with a token stream identical to
whole-text lexing. The parser itself is built on it. See `docs/LEXER.md` (semantics, per-language names, limits: no push
parser, views valid until the next `feed`).

**Tree utilities and typed AST.** An add-on module per language (nothing in the core) offers walk, visit, search, text and S-expressions for the parse tree, and one extra `.pgt` per language generates a class per rule plus a visitor (`build_ast`). See `docs/TREE.md` (names per language, S-expression format, limits).

**Error recovery.** Name some synchronizing tokens (`;`, `}`) in the parser options and a parse reports several errors per input instead of stopping at the first: `errors`, `tree`, `format_errors`. Off by default, nothing in the tables changes. See `docs/USING_RECOVERY.md` (how to use it) and `docs/RECOVERY.md` (algorithm, API per language, limits).

## GOLD templates
Each language folder has `templates/` with a grammar-table generator and an interpreter skeleton for GOLD Parser Builder
(`*.pgt`), the counterparts of the C templates. See `docs/TEMPLATES.md` (installation, naming, engine additions, limits).

## Verification
`reference-c/` contains the original, unmodified C engine plus hand-built tables and a driver. Its output
(`docs/expected_output.txt`, 16 cases A–P: trim on/off, nested/line comments, CRLF/CR line counting, Unicode whitespace,
all error kinds, full debug trace) is what every port's sample reproduces byte-for-byte. Run `./verify.sh`.

## Deviations from the C code (intentional)
* Input is length-delimited; the NUL-terminator check is dropped. Parse stack and comment stack are separate.
* Syntax errors report the LALR state in `ParseResult.LalrState` instead of overwriting `Token->Symbol`.
* Corrupt tables yield `SyntaxError` instead of undefined behaviour; recursion became a loop.
* Memory management (`DeleteTokens`) is replaced by GC / RAII / ownership.
* Loading compiled GOLD grammar files (.cgt/.egt) is not part of the original and not included: grammars are built from tables.
