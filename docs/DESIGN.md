# Kessels GOLD engine – multi-language port: design contract

Source: `engine.c` / `engine.h` (Jeroen C. Kessels, v1.8, 22 March 2006) – a table driven
GOLD Parser engine: DFA tokenizer + LALR(1) state machine.

Every port MUST follow this contract so all ten implementations behave identically
and print byte-identical sample output (`docs/expected_output.txt`, produced by the
**original C code** running the same tables – see `reference-c/`).

## 1. Rules (from the request)

* UTF-16 code units are the unit of text everywhere (a "character" is one UTF-16 code unit, exactly like a 16-bit `wchar_t`).
* Clean code, SOLID, idiomatic naming/style of the target language (PascalCase in C#/Delphi, snake_case in Rust/Python/Ruby, camelCase in Java/JS/D/Dart/Swift/Go-unexported, snake_case fields and camelCase functions in Zig, `gold_` / `Gold` prefixes in C, etc.).
* Native types of the language, efficient code (no per-character allocations, no regex, no exceptions for control flow).
* OOP where the language has it. Plain structs+functions are fine for Go/Rust, with methods.
* Zero-copy slice readers where the language allows: tokens carry a *view* (slice) into the input text, never a copy.
  Provide a cheap way to materialise a native string from a view (`DataText()` style helper).
* Read from **strings** and from **files** (`FromString`, `FromFile`).
* A small, runnable sample per language that reproduces `docs/expected_output.txt` exactly.
* One folder per language, self-contained, with a `README.md` (build/run + C→port mapping).

## 2. Components (one responsibility each)

| Component | C origin | Responsibility |
|---|---|---|
| `SymbolKind`, `ActionKind`, `ParseStatus` | `#define SYMBOL*`, `ACTION*`, `PARSE*` | enums with the **same numeric values** as the C defines |
| Grammar model: `Symbol`, `DfaEdge`, `DfaState`, `Rule`, `LalrAction`, `LalrState`, `Grammar` | `*Struct` types, global `Grammar` | immutable table data. Redundant counts (`CharCount`, `EdgeCount`, `SymbolsCount`, …) are dropped – use the collection length. `Grammar` is **passed in** (no global) → Dependency Inversion, several grammars can coexist. `CaseSensitive` is kept as a bool (unused by the engine, as in C). |
| `CharSet` helper | `FindChar()` | sorted UTF-16 code-unit set; `< 11` entries → linear scan, otherwise standard binary search (proven equivalent to the original's binary search, see `reference-c/findchar_test.c`). |
| `Utf16Text` (input) | `InputBuf/InputSize` | immutable view over UTF-16 code units: `Length`, `At(i)`, `Slice(start,len)` (zero-copy). Factories `FromString`, `FromFile` (BOM sniffing: `EF BB BF` UTF-8, `FF FE` UTF-16LE, `FE FF` UTF-16BE; no BOM → UTF-8). |
| `Token` | `TokenStruct` | `ReductionRule` (-1 = terminal), `Children` (empty for terminals), `Symbol`, `Data` (view or absent), `Line`, `Column`. |
| `DfaTokenizer` | `RetrieveToken()`, `ReadString()` | longest-match DFA scan, owns cursor + line/column (§3). |
| `LalrMachine` | `ParseToken()` | LALR action table walker + parse stack (§4). |
| `Parser` | `Parse()`, `ParseCleanup()` | the driver loop: comments, whitespace, error kinds (§5). Stateless between calls, reusable. |
| `ParseResult` | `int` return + `FirstToken` out-param | `Status`, `Token` (nullable), `LalrState` (only meaningful for `SyntaxError`, else -1). |
| `ParseTrace` + `ConsoleTrace` | `Debug` flag + `fprintf` | optional sink for the debug messages of §6; `null`/`None` = tracing off (no formatting cost). |

`DeleteTokens` / `ParseCleanup` memory management has no equivalent in garbage-collected languages. C++ (RAII/`unique_ptr`), Rust (ownership) and Delphi (owning `TToken` destructor frees children) get the same effect from ownership.
`PARSEMEMORYERROR` stays in the `ParseStatus` enum for numeric parity; ports may map an out-of-memory condition to it where cheap (C++ `std::bad_alloc`), otherwise it is never produced.

## 3. DfaTokenizer (exact semantics of `RetrieveToken`/`ReadString`)

State: `pos = 0`, `line = 1`, `column = 1`.

```
NextToken() -> (symbol, data|none):
  if pos >= length: return (0, none)                 # EOF, symbol index 0, NO data
  dfa = InitialDfaState; len = 0; acceptDfa = -1; acceptLen = 0
  while pos + len < length:
      if DfaStates[dfa].AcceptSymbol >= 0: acceptDfa = dfa; acceptLen = len
      edge = FIRST edge of DfaStates[dfa] whose CharSet contains text[pos+len]
      if none: break
      dfa = edge.TargetState; len += 1
  if DfaStates[dfa].AcceptSymbol >= 0: return (AcceptSymbol, Read(len))
  if acceptDfa >= 0:                    return (DfaStates[acceptDfa].AcceptSymbol, Read(acceptLen))
  return (1, Read(1))                                # symbol index 1 = Error, one code unit

Read(n):   # consumes n code units, returns the view of them
  for each code unit c at pos (n times):
      if c == '\r' and pos+1 < length and text[pos+1] != '\n': line += 1; column = 0
      if c == '\n':                                              line += 1; column = 0
      pos += 1; column += 1

SkipLineComment():       # used by the parser after a CommentLine symbol
  while pos < length and text[pos] not in ('\r','\n'): pos += 1
  if pos < length and text[pos] == '\r': pos += 1
  if pos < length and text[pos] == '\n': pos += 1
  line += 1; column = 1
```
Symbol index 0 = EOF and 1 = Error is the GOLD convention the C code hard-codes; keep as named constants.
(The C code's extra `InputBuf[0]==0` NUL-terminator check is dropped: inputs are length-delimited. `Parse` on a zero-length input returns `Accept` with no token.)

## 4. LalrMachine (exact semantics of `ParseToken`, made iterative)

State: `state = InitialLalrState`; stack of `(token, stateBeforeShift)` pairs.
`Feed(input)` returns `Shift | Goto | Accept | SyntaxError` and loops (instead of recursing):

```
loop:
  action = FIRST action in LalrStates[state] with Entry == input.Symbol     # linear scan, like C
  if none: trace "LALR Syntax error: symbol {input.Symbol} not found in LALR table {state}."; return SyntaxError
  Accept: trace "LALR Accept: Target={action.Target}"; return Accept
  Shift : prev = state; state = Target; trace "LALR Shift: Lalr={state}";  push(input, prev); return Shift
  Goto  : prev = state; state = Target; trace "LALR Goto: Lalr={state}";   push(input, prev); return Goto
  Reduce:
     rule = Rules[Target]
     trace "LALR Reduce: Lalr={state} TargetRule={Name(rule.Head)}[{rule.Head}] ==> {rule.Description}"
     if trimReductions and len(rule.Symbols) == 1 and Kind(rule.Symbols[0]) == NonTerminal:
         trace "LALR TrimReduction."
         (top, topState) = pop(); state = topState
         top.Symbol = rule.Head                 # token keeps its ReductionRule + Children
         StepNonTerminal(top)                   # = lookup action for top.Symbol in `state`, must be Goto/Shift:
                                                #   state = Target, trace "LALR Goto/Shift: Lalr=..", push(top, topState)
         continue loop (same `input`)
     else:
         red = Token(ReductionRule=ruleIndex, Symbol=rule.Head, Data=none, Line=input.Line, Column=input.Column,
                     Children = n slots)
         for i = n down to 1:
             (t, s) = pop()
             trace pop line (§6)
             red.Children[i-1] = t; state = s; red.Line = t.Line; red.Column = t.Column
         trace "Calling Lalr 1: Lalr={state} Symbol={Name(rule.Head)}[{rule.Head}]"
         StepNonTerminal(red)                   # pushed with stateBeforeShift = state before the goto
         trace "Calling Lalr 2: Lalr={state} Symbol={Name(input.Symbol)}[{input.Symbol}]"
         continue loop (same `input`)
```
Notes
* `Line/Column` of a reduction = those of its FIRST child; for an empty rule (n = 0) they come from the lookahead token, state is not rewound.
* Corrupt tables (missing goto, stack underflow) → return `SyntaxError` instead of undefined behaviour (the C code ignores/crashes).
* The pushed `stateBeforeShift` of the input token is the machine state at the moment of the shift (after any reductions) – this is what the C code achieves by writing `InputToken->LalrState`.

## 5. Parser driver (exact semantics of `Parse`)

```
Parse(text, trimReductions, trace) -> ParseResult
  if text.Length == 0: return (Accept, token=none, lalrState=-1)
  tokenizer, machine; commentStarts = []        # separate stack (the C code reuses the parse stack)
  loop:
    line, col = tokenizer.Line, tokenizer.Column          # taken BEFORE scanning
    (symbol, data) = tokenizer.NextToken()
    token = Token(ReductionRule=-1, Children=empty, Symbol=symbol, Data=data, Line=line, Column=col)
    kind = Symbols[symbol].Kind
    if commentStarts not empty:                           # inside a (nested) block comment
        CommentStart → push token; continue
        CommentEnd   → pop; continue
        Eof          → return (CommentError, token = commentStarts.last)   # innermost unclosed "/*"
        otherwise    → continue                                          # discard
    CommentStart → trace "Parse: skipping comment."; push token; continue
    CommentLine  → tokenizer.SkipLineComment(); continue
    Error        → return (LexicalError, token)
    WhiteSpace   → continue
    NonTerminal  → trace "Error: tokenizer returned SYMBOLNONTERMINAL '{data}'."; return (TokenError, token)
    trace "Token Read: Lalr={machine.State} Symbol={Name(symbol)}[{symbol}] Value='{data or (null)}'"
    r = machine.Feed(token)
    SyntaxError → return (SyntaxError, token, lalrState = machine.State)   # token = the offending token
    Accept      → return (Accept, token = top of the machine stack or none)
    Shift/Goto  → continue
```
(`SymbolKind.CommentEnd` seen outside a comment is passed to the machine like any terminal, as in C.)

## 6. Trace messages (byte-exact; every line ends with `\n`)

```
Token Read: Lalr=%d Symbol=%s[%d] Value='%s'          # Value is (null) when the token has no data (EOF)
LALR Syntax error: symbol %d not found in LALR table %d.
LALR Accept: Target=%d
LALR Shift: Lalr=%d
LALR Goto: Lalr=%d
LALR Reduce: Lalr=%d TargetRule=%s[%d] ==> %s
LALR TrimReduction.
  + Symbol=%s[%d] RuleSymbol=%s[%d] Value='%s' Lalr=%d  # popped token WITH data   (Lalr = popped stateBeforeShift)
  + Symbol=%s[%d] RuleSymbol=%s[%d] Lalr=%d             # popped token WITHOUT data
Calling Lalr 1: Lalr=%d Symbol=%s[%d]
Calling Lalr 2: Lalr=%d Symbol=%s[%d]
Parse: skipping comment.
Error: tokenizer returned SYMBOLNONTERMINAL '%s'.
```
The trace sink receives one finished line (without the `\n`) per call; `ConsoleTrace` writes it + `\n` to stdout.

## 7. Public API shape (adapt names/casing to the language)

```
Grammar(...)                                  # immutable tables
Utf16Text.FromString(s) / FromFile(path)
Parser(grammar)                               # optional options: TrimReductions (default false), Trace (default none)
parser.Parse(text, options) -> ParseResult
parser.ParseString(s, options) / parser.ParseFile(path, options)     # convenience (where lifetimes allow, see Rust)
ParseResult { Status, Token?, LalrState }  + IsAccepted
Token { ReductionRule, Children, Symbol, Data(view)?, Line, Column } + IsReduction, DataText()
```
Zero-copy views stay valid as long as the `Utf16Text` lives (Rust enforces this with lifetimes; elsewhere document it,
and where cheap let the result keep the text alive).

## 8. The sample grammar ("Sum") – identical tables in every port

`Expr ::= Expr '+' Number | Number`, `Program ::= Expr`, whitespace, `//` line comments, nestable `/* … */` comments.
`InitialSymbol=9, InitialDfaState=0, InitialLalrState=0, CaseSensitive=true`.

Symbols (index: kind, name)
```
0 EOF(3) "EOF"            1 Error(7) "Error"        2 WhiteSpace(2) "Whitespace"
3 CommentLine(6) "//"     4 CommentStart(4) "/*"    5 CommentEnd(5) "*/"
6 Terminal(1) "Number"    7 Terminal(1) "+"
8 NonTerminal(0) "Expr"   9 NonTerminal(0) "Program"
```
Character sets (sorted UTF-16 code units)
```
DIGITS = '0'..'9'  (10 units)         PLUS = '+'     SLASH = '/'     STAR = '*'
WS = 0x0009 0x000A 0x000B 0x000C 0x000D 0x0020 0x00A0 0x2028 0x2029 0x202F 0x205F 0x3000   (12 units → binary-search path)
```
DFA states (`AcceptSymbol` ; edges `charset→target`)
```
D0: -1 ; DIGITS→1, PLUS→2, WS→3, SLASH→4, STAR→7
D1:  6 ; DIGITS→1                D2: 7 ;                 D3: 2 ; WS→3
D4: -1 ; SLASH→5, STAR→6         D5: 3 ;                 D6: 4 ;
D7: -1 ; SLASH→8                 D8: 5 ;
```
Rules (head ; symbols ; description)
```
R0: 9 ; [8]       ; "<Program> ::= <Expr>"
R1: 8 ; [8, 7, 6] ; "<Expr> ::= <Expr> + Number"
R2: 8 ; [6]       ; "<Expr> ::= Number"
```
LALR states (entry symbol : action → target)
```
L0: 6:Shift→1   8:Goto→2    9:Goto→3
L1: 0:Reduce→2  7:Reduce→2
L2: 0:Reduce→0  7:Shift→4
L3: 0:Accept→0
L4: 6:Shift→5
L5: 0:Reduce→1  7:Reduce→1
```

## 9. The sample program (identical output in every language)

Build the grammar, create one `Parser`, run the cases below in order. After each case print a blank line.
Output format – see `docs/expected_output.txt` (generated by the original C engine):

```
== <title> ==
[trace lines, only case I]
status: <Accept|LexicalError|TokenError|SyntaxError|CommentError|MemoryError>
lalr state: <n>                      # only for SyntaxError
Accept + token : the tree, 2 spaces per depth, children in order, or "(no tokens)" when the token is absent
                   reduction: <SymbolName> [rule <i>: <Description>] @<line>:<column>
                   terminal : <SymbolName> '<Data>' @<line>:<column>
other errors    : token: '<Data>' @<line>:<column>        (when a token is returned)
```
Cases (title ; input ; trim) – inputs given with escapes, `\u` = UTF-16 code unit:
```
A "string, trim=off"            "1 + 2 /* block */ + 3 // trailing\n"   off
B "string, trim=on"             same input                              on
C "file with CRLF, trim=on"     "40 +\r\n  2\r\n"  → written to a temp file (UTF-8), parsed with ParseFile, file deleted   on
D "syntax error"                "1 + + 2"                               off
E "lexical error"               "1 $ 2"                                 off
F "unterminated comment"        "1 + /* never closed"                   off
G "empty input"                 ""                                      off
H "unicode whitespace"          "1 +　2"                       off
I "trace, trim=on"              "1 + 2"                                 on   (+ ConsoleTrace, trace lines appear right after the title)
J "syntax error at first token" "+ 1"                                   off
K "nested comments"             "1 /* a /* b */ c */ + 2"               on
L "line comment at EOF"         "1 + 2 // no newline"                   on
M "lone CR and CRLF line breaks" "1\r+\r\n2"                            on
```
The sample must exit 0 and print nothing else. Verification: `diff <(sample) docs/expected_output.txt`.
(Use `\n` line endings in the output even on Windows – write bytes/`print` accordingly.)

## C11 port (`c/`)
A full port in plain C11 (not the original engine of `reference-c/`). Deviations from the object-oriented ports, none visible
in the shared oracles: every result is arena-owned (`GoldParseResult` frees its tokens, errors and input copy in one call);
errors are `GoldError` return codes; callbacks are function pointers with a `void *context` (trace, tree visitor, predicates);
the typed-AST visitor is a table of function pointers indexed by kind (`AstVisitor.visit[]`), and returns `int64_t`; the generated
grammar header holds static arrays with a dummy last element where a table can be empty (C forbids empty initializers), and two
generated grammar headers cannot share a translation unit. See `c/README.md`.
