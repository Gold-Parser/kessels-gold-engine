// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>
/// Result of a parse. Token is the root on success, the offending token on error (may be null).
/// LalrStack (SyntaxError only) is the LALR state stack, bottom to top, before the failing token caused any
/// reduction; see <see cref="Diagnostics.ExactExpectedSymbols"/>.
/// With error recovery (<see cref="ParserOptions.SyncTokens"/>) Errors lists every error found, in input order, each
/// as a ParseResult of its own (so <see cref="Diagnostics.FormatError"/> works on it); Status/Token/LalrState/LalrStack
/// then describe the first error. Tree is the parse tree when the input was parsed to the end (also after recovered
/// errors), otherwise null; Truncated is true when parsing stopped because MaxErrors was reached.
/// </summary>
public sealed record ParseResult(ParseStatus Status, Token? Token, int LalrState = -1, IReadOnlyList<int>? LalrStack = null)
{
    /// <summary>Never null; empty unless Status is SyntaxError.</summary>
    public IReadOnlyList<int> LalrStack { get; init; } = LalrStack ?? [];

    /// <summary>Every error found with error recovery; empty without recovery.</summary>
    public IReadOnlyList<ParseResult> Errors { get; init; } = [];

    /// <summary>The parse tree, also after recovered errors; null when the parse could not run to the end (or without recovery).</summary>
    public Token? Tree { get; init; }

    /// <summary>Parsing stopped because MaxErrors was reached.</summary>
    public bool Truncated { get; init; }

    public bool IsAccepted => Status == ParseStatus.Accept;
}
