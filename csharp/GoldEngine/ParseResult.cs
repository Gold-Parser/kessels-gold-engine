// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>Result of a parse. Token is the root on success, the offending token on error (may be null).</summary>
public sealed record ParseResult(ParseStatus Status, Token? Token, int LalrState = -1)
{
    public bool IsAccepted => Status == ParseStatus.Accept;
}
