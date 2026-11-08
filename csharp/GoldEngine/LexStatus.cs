// Lexer-only and chunked access to the tokenizer; added on top of the Kessels engine port.
namespace Kessels.Gold.Engine;

/// <summary>Outcome of the last <see cref="Lexer.Next"/> call.</summary>
public enum LexStatus
{
    /// <summary>A terminal, or the EOF token once the input is complete.</summary>
    Ok,
    /// <summary>Chunked input: call Feed() or Finish(), then Next() again.</summary>
    NeedMore,
    /// <summary>The token is the unrecognised character.</summary>
    LexicalError,
    /// <summary>The tables produced a non-terminal (corrupt grammar).</summary>
    TokenError,
    /// <summary>End of input inside a block comment; the token is the innermost comment start.</summary>
    CommentError,
}
