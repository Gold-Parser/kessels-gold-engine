// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>
/// Result of a parse. Token is the root on success, the offending token on error (may be null).
/// LalrStack (SyntaxError only) is the LALR state stack, bottom to top, before the failing token caused any
/// reduction; see <see cref="Diagnostics.ExactExpectedSymbols"/>.
/// </summary>
public sealed record ParseResult(ParseStatus Status, Token? Token, int LalrState = -1, IReadOnlyList<int>? LalrStack = null)
{
    /// <summary>Never null; empty unless Status is SyntaxError.</summary>
    public IReadOnlyList<int> LalrStack { get; init; } = LalrStack ?? [];

    public bool IsAccepted => Status == ParseStatus.Accept;
}
