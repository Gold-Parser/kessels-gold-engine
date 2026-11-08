// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>
/// Parser output node: a terminal (ReductionRule == -1) or a reduction with children.
/// <see cref="Line"/>/<see cref="Column"/> are 1-based and mark the first unit. <see cref="Offset"/>/<see cref="EndOffset"/>
/// are UTF-16 code-unit indexes from the start of the input (end exclusive); <see cref="EndLine"/>/<see cref="EndColumn"/>
/// is the position just after the last unit. A reduction spans its first to its last child (an empty reduction sits
/// at the lookahead).
/// </summary>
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

    /// <summary>UTF-16 code-unit index of the first unit.</summary>
    public int Offset { get; internal set; }

    /// <summary>Line of the position just after the last unit.</summary>
    public int EndLine { get; internal set; }

    /// <summary>Column of the position just after the last unit.</summary>
    public int EndColumn { get; internal set; }

    /// <summary>UTF-16 code-unit index just after the last unit.</summary>
    public int EndOffset { get; internal set; }

    /// <summary>Materialises <see cref="Data"/> as a string (null when there is no data).</summary>
    public string? DataText() => Data?.ToString();

    /// <summary>A terminal without span information (the end position equals the start).</summary>
    public static Token Terminal(int symbol, ReadOnlyMemory<char>? data, int line, int column) =>
        Terminal(symbol, data, line, column, 0, line, column, 0);

    public static Token Terminal(int symbol, ReadOnlyMemory<char>? data, int line, int column, int offset,
        int endLine, int endColumn, int endOffset) =>
        new(TerminalRule, NoChildren, symbol, data, line, column)
        {
            Offset = offset, EndLine = endLine, EndColumn = endColumn, EndOffset = endOffset,
        };

    /// <summary>A reduction that initially sits at the lookahead (an empty reduction keeps that position).</summary>
    internal static Token Reduction(int rule, int symbol, int childCount, int line, int column, int offset) =>
        new(rule, new Token[childCount], symbol, null, line, column)
        {
            Offset = offset, EndLine = line, EndColumn = column, EndOffset = offset,
        };

    internal void SetStart(Token first)
    {
        Line = first.Line;
        Column = first.Column;
        Offset = first.Offset;
    }

    internal void SetEnd(Token last)
    {
        EndLine = last.EndLine;
        EndColumn = last.EndColumn;
        EndOffset = last.EndOffset;
    }

    internal void SetChild(int index, Token child) => _children[index] = child;
}
