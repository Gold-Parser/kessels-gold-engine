# Token positions, lexer-only and streaming API

Two additions on top of the Kessels engine, identical in all 16 ports. The parser is unchanged in behaviour: every
sample case A–M still reproduces `docs/expected_output.txt` byte for byte, and the new cases N, O, P (below) are part
of that file.

## 1. Richer token positions

Every `Token` now carries a full span:

| Field | Meaning |
|---|---|
| `line`, `column` | 1-based position of the first code unit (as before) |
| `end_line`, `end_column` | position just **after** the last code unit |
| `offset` | absolute index of the first unit, counted in **UTF-16 code units** from the start of the input |
| `end_offset` | absolute index just after the last unit (end exclusive, so `end_offset - offset` is the token length) |

Naming follows each language (`endLine`, `EndLine`, `end_line` …). Rules:

* **Terminals**: the span of the matched text. A match that contains line breaks ends on a later line, e.g.
  `/* a\n b */` is not a terminal but a `+` after it still gets the right line/column.
* **EOF**: an empty span at the end of the input (`4:4-4:4 @33..33`).
* **Reductions**: from the start of the first child to the end of the last child. An empty reduction (no children)
  sits at the lookahead token. A trimmed reduction (`trim_reductions`) keeps the span of the child it replaces.
* Line breaks are the engine's existing ones: CR LF, lone CR and lone LF each count once; the column is counted in
  code units, so an astral character (surrogate pair) advances the column by 2.
* Offsets are code units, not bytes and not code points. For a file read as UTF-8 they index the *decoded* text;
  a BOM is not counted. Slicing the original text with `[offset, end_offset)` gives `Token.data` for terminals.

Tokens made without span information (hand-built terminals via the old constructors) get `offset = end_offset = 0`
and an end equal to the start.

## 2. Lexer-only API

`Lexer` runs the DFA tokenizer plus the comment/white-space handling of the parser and yields the significant
terminals. There is no tree and no LALR machine. **The parser itself reads its tokens through `Lexer`**, so a lexer
and a parser always agree on what a token is.

* White space, nested block comments and line comments are skipped exactly as in the parser (including the
  `Parse: skipping comment.` trace line when a trace is set).
* The result of the last call is in `status`: `Ok`, `NeedMore`, `LexicalError`, `TokenError`, `CommentError`.
  The token returned with an error status is the offending token (for `CommentError` the innermost `/*`).
* Unlike the parser the lexer does **not** stop at an error: a lexical error token is returned and the next call
  continues behind the character; after a comment error the comment stack is cleared and the next call returns EOF.
* After EOF the EOF token is returned again on every call.
* Iteration (`for token in lexer` and equivalents) yields terminals up to, not including, EOF or the first error;
  afterwards `status` tells which of the two ended it, and iterating again continues.

| Language | Whole text | Pull API |
|---|---|---|
| Python | `Lexer(grammar_or_tables, text)` | `next()`, `for t in lexer` |
| Ruby | `Lexer.new(tables, text)` | `next`, `each`; status as symbols (`:ok`, `:need_more`, …) |
| PHP | `new Lexer($tablesOrGrammar, $text)` | `next()`, `foreach`; `LexStatus` enum |
| JavaScript / TypeScript | `new Lexer(tables, text)` | `next()`, `for…of`; `LexStatus` constants |
| Java | `new Lexer(grammar, text)` | `next()`, `for (Token t : lexer)`; `LexStatus` enum |
| C# | `new Lexer(grammar, text)` | `Next()`, `foreach`; `LexStatus` enum |
| Rust | `Lexer::new(&tables, &text)` | `next_token()`, `Iterator`; `LexStatus` |
| Go | `NewLexer(tables, text, trace)` | `Next()`, `Each(func)`; `LexStatus` |
| C++ | `Lexer(grammar, text)` | `next()` → `optional<ScannedToken>`, range-for |
| Delphi | `TLexer.Create(Tables, Text)` | `Next(out Token)`, `for Token in Lexer` |
| D | `new Lexer(grammar, text)` | `next()`, `foreach` (`opApply`); `LexStatus` enum |
| Dart | `Lexer(grammar, text)` | `next()`, `for (final t in lexer.tokens)` (a `sync*` iterable); `LexStatus` enum |
| Swift | `Lexer(grammar, text)` | `next()`, `for t in lexer.tokens` (a `Sequence`); `LexStatus` enum |
| Zig | `Lexer.init(arena, &tables, units, null)` | `try next()` → `?*Token` (null = need more), `tokens()` iterator; `LexStatus` enum; the allocator should be an arena |
| C | `gold_lexer_init(&lexer, &tables, units, length, NULL)` | `gold_lexer_next` → `GoldToken *`, then check `lexer.status` (`GOLD_LEX_NEED_MORE` = need more); `GoldLexStatus` enum; `gold_lexer_free` |

(C++ and Delphi return a lightweight `ScannedToken` / `TScannedToken` record — symbol, text view and span — instead
of a heap `Token`; Go's `DfaTokenizer.NextToken` returns a `Token` by value.)

## 3. Streaming (chunked input)

A streaming lexer gets its input in pieces: `Lexer.streaming(...)` (Rust `StreamLexer`, Go `NewStreamLexer`, Delphi
`TLexer.CreateStreaming`, Zig `Lexer.initStreaming`), then `feed(chunk)` any number of times, then `finish()`.

```
lexer = Lexer.streaming(tables)
for chunk in source:
    lexer.feed(chunk)
    while (token = lexer.next()) is not None:   # None / status NeedMore: feed more
        handle(token)
lexer.finish()
while (token = lexer.next()) is not None:       # remaining tokens and EOF
    handle(token)
```

**Guarantee:** the token stream (symbol, text, line, column, end position, offsets, status) is identical for every
way of cutting the input into chunks, including one unit per chunk. The sample proves it for chunk sizes
1…length on four inputs (case O).

How it is achieved: a token is only returned when the scan stopped on a *dead transition* (so one unit of
lookahead exists and more input cannot extend the match) or the input is final. Hence a token touching the end of the
buffer waits. The same rule makes the CR lookahead consistent (a CR at the end of a chunk waits for the next unit),
and line comments are skipped progressively: the skipper consumes what it has and reports "need more" until it sees
the line break (or, after a CR at the buffer end, one more unit). The tokenizer works on code units, so a surrogate pair split between two chunks behaves exactly like the unsplit pair.
Entry points that take a native string can only express such a split where the language's strings are UTF-16 (Java, C#,
JavaScript/TypeScript, Delphi, Swift, Dart); Rust (`feed_units`), Go (`FeedUnits`), Swift (`feed(units:)`), Zig (`feedUnits`), C++ (`u16string_view`) and the `Utf16Text`
overloads of Python, Ruby and PHP take code units directly. (The sample grammar has no astral characters, so this is
by construction rather than by a test.)

Open block comments are kept in the lexer (with their own copy of the text), so a comment may span any number of
chunks.

### Lifetime of token views

Tokens are zero-copy views into the lexer's buffer. **They are valid until the next `feed()`**: `feed` drops the
consumed part of the buffer. Copy `data_text` (or the span) if you need it later. Notes per language:

* Rust: enforced by the borrow checker — `StreamLexer::next_token` returns `(LexStatus, Token<'_>)` borrowing the
  lexer, so `feed` cannot be called while a token is alive.
* Go: `feed` allocates a fresh buffer and slices are never reused, so old tokens stay valid (garbage collected).
* C++: views are `u16string_view`s; a `CommentError` token points to the lexer's own copy and lives until the next
  `next()`.
* Scripting languages and Java/C#: tokens keep a view/reference of the old buffer object, which stays alive as long as
  the token does; relying on that is an implementation detail, copy what you need.

### Limits

* **No push parser.** `Parser` still takes a complete text. Streaming covers the lexer only; to parse incrementally,
  collect the tokens yourself and drive `LalrMachine.feed` (public in every port) with them. A chunked parser that
  yields a tree at `finish()` was not built.
* Each `feed` copies the unconsumed tail plus the new chunk into a new buffer: cost is O(unconsumed + chunk) per
  call. Feeding single units of a very long unfinished token (an endless comment) is therefore quadratic.
* `feed` after `finish()` is an error (exception / `Err`/panic per language).
* Files are not streamed: `parse_file` / `from_file` still read the whole file. To lex a large file in chunks, read
  and decode it yourself (keep multi-byte UTF-8 sequences together) and `feed` the pieces.

## 4. Sample cases N, O, P

* **N** — lexer-only token list with positions for `40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4` (CRLF, lone CR, block
  and line comments).
* **O** — chunked lexing equals whole-text lexing for chunk sizes 1…length on four inputs, including a lexical error,
  an unterminated comment and a line comment ending in CRLF.
* **P** — parse tree with spans for `1 +\n 22 + 3` (trim on).

## 5. Cost

Spans add four integers per token and some bookkeeping in the reduction loop; the parser reads tokens through the
`Lexer` layer. Measured effect: see `docs/PERFORMANCE.md` ("Positions and Lexer"). Scripting engines lose 10–25 % of
parse throughput; compiled engines are within noise except where noted there.
