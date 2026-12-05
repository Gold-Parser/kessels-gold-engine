// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
module gold.engine.diagnostic;

import std.typecons : Nullable;

/// A position: `offset` is a UTF-16 code-unit index; `line` and `column` are 1-based.
struct Position
{
    int offset;
    int line;
    int column;
}

/// Half-open range of the offending token.
struct SourceRange
{
    Position start;
    Position end;
}

/// The token that was found; `text` is null at the end of input.
struct Found
{
    string symbol;
    Nullable!string text;
}

/// A suggestion: `kind` is "did-you-mean"; `replacement` would replace the diagnostic's range.
struct Hint
{
    string kind;
    string message;
    string replacement;
}

/// Structured error (see docs/DIAGNOSTICS.md): the data step of `formatError`. `range`, `found` and `label` are null
/// without a token; `expected` holds terminal names (EOF is "EOF") and is empty unless the error is a syntax error.
/// `hints` are suggestions such as "did you mean". `code` is syntax-error, lexical-error, tokenizer-error,
/// comment-error or memory-error. Render it with `renderText`, `renderJson` or `renderLsp`.
struct Diagnostic
{
    string severity;
    string code;
    string message;
    Nullable!string label;
    string source;
    Nullable!SourceRange range;
    Nullable!Found found;
    string[] expected;
    Hint[] hints;
}
