// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>Per-parse options. Trace may be null (tracing off).</summary>
public sealed record ParserOptions(bool TrimReductions = false, IParseTrace? Trace = null)
{
    public static ParserOptions Default { get; } = new();
}
