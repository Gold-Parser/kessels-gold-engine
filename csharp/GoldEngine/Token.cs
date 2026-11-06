// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>Parser output node: a terminal (ReductionRule == -1) or a reduction with children.</summary>
public sealed class Token
{
    public const int TerminalRule = -1;

    private static readonly Token[] NoChildren = [];

    private readonly Token[] _children;

    private Token(int reductionRule, Token[] children, int symbol, ReadOnlyMemory<char>? data, int line, int column)
    {
        ReductionRule = reductionRule;
        _children = children;
        Symbol = symbol;
        Data = data;
        Line = line;
        Column = column;
    }

    public int ReductionRule { get; }

    public bool IsReduction => ReductionRule >= 0;

    public IReadOnlyList<Token> Children => _children;

    public int Symbol { get; internal set; }

    /// <summary>Zero-copy view into the input text; null for reductions and EOF.</summary>
    public ReadOnlyMemory<char>? Data { get; }

    public int Line { get; internal set; }

    public int Column { get; internal set; }

    /// <summary>Materialises <see cref="Data"/> as a string (null when there is no data).</summary>
    public string? DataText() => Data?.ToString();

    public static Token Terminal(int symbol, ReadOnlyMemory<char>? data, int line, int column) =>
        new(TerminalRule, NoChildren, symbol, data, line, column);

    internal static Token Reduction(int rule, int symbol, int childCount, int line, int column) =>
        new(rule, new Token[childCount], symbol, null, line, column);

    internal void SetChild(int index, Token child) => _children[index] = child;
}
