// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
module gold.engine.enums;

import std.conv : to;

/// Kind of a grammar symbol (values match the C SYMBOL* defines).
enum SymbolKind
{
    nonTerminal = 0, terminal = 1, whiteSpace = 2, eof = 3,
    commentStart = 4, commentEnd = 5, commentLine = 6, error = 7,
}

/// Kind of an LALR action (values match the C ACTION* defines). `goto` is a D keyword, hence the underscore.
enum ActionKind { shift = 1, reduce = 2, goto_ = 3, accept = 4 }

/// Outcome of a parse (values match the C PARSE* defines).
enum ParseStatus
{
    accept = 0, lexicalError = 1, tokenError = 2, syntaxError = 3, commentError = 4, memoryError = 5,
}

/// Outcome of the last `Lexer.next` call.
enum LexStatus
{
    /// A terminal, or the EOF token once the input is complete.
    ok,
    /// Chunked input: call `feed` or `finish`, then `next` again.
    needMore,
    /// The token is the unrecognised character.
    lexicalError,
    /// The tables produced a non-terminal (corrupt grammar).
    tokenError,
    /// End of input inside a block comment; the token is the innermost comment start.
    commentError,
}

/// Name of an enum member with a capital first letter ("syntaxError" becomes "SyntaxError"),
/// the spelling every other language port prints.
string pascalName(E)(E value) if (is(E == enum))
{
    string name = value.to!string;
    if (name.length > 0 && name[0] >= 'a' && name[0] <= 'z')
    {
        name = cast(char)(name[0] - 32) ~ name[1 .. $];
    }
    return name;
}
