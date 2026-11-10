// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>
/// Per-parse options. Trace may be null (tracing off). SyncTokens are names of terminals to resynchronize on after a
/// syntax error (error recovery, e.g. ";" and "}"); null or empty = stop at the first error. MaxErrors stops a
/// recovering parse after that many errors. An unknown name (or a nonterminal) makes Parse throw ArgumentException.
/// </summary>
public sealed record ParserOptions(bool TrimReductions = false, IParseTrace? Trace = null,
    IReadOnlyList<string>? SyncTokens = null, int MaxErrors = 100)
{
    public static ParserOptions Default { get; } = new();
}
