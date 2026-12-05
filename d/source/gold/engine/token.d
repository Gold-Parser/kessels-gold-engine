// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
module gold.engine.token;

import gold.engine.text : utf8Lossy;

/// Parser output node: a terminal (`reductionRule == -1`) or a reduction with children.
/// `line`/`column` are 1-based and mark the first unit. `offset`/`endOffset` are UTF-16 code-unit indexes from the
/// start of the input (end exclusive); `endLine`/`endColumn` is the position just after the last unit. A reduction
/// spans its first to its last child (an empty reduction sits at the lookahead).
final class Token
{
    enum terminalRule = -1;

    private int _reductionRule;
    private Token[] _children;
    private int _symbol;
    private wstring _data;
    private bool _hasData;
    private int _line, _column, _offset;
    private int _endLine, _endColumn, _endOffset;

    private this(int reductionRule, Token[] children, int symbol, bool hasData, wstring data, int line, int column,
        int offset, int endLine, int endColumn, int endOffset)
    {
        _reductionRule = reductionRule;
        _children = children;
        _symbol = symbol;
        _hasData = hasData;
        _data = data;
        _line = line;
        _column = column;
        _offset = offset;
        _endLine = endLine;
        _endColumn = endColumn;
        _endOffset = endOffset;
    }

    int reductionRule() const @property { return _reductionRule; }

    bool isReduction() const @property { return _reductionRule >= 0; }

    inout(Token)[] children() inout @property { return _children; }

    int symbol() const @property { return _symbol; }

    /// True for terminals that carry text; false for reductions and EOF.
    bool hasData() const @property { return _hasData; }

    /// Zero-copy view into the input text as UTF-16 units (empty when there is no data).
    wstring data() const @property { return _data; }

    /// 1-based line of the first unit.
    int line() const @property { return _line; }

    /// 1-based column of the first unit.
    int column() const @property { return _column; }

    /// UTF-16 code-unit index of the first unit.
    int offset() const @property { return _offset; }

    /// Line of the position just after the last unit.
    int endLine() const @property { return _endLine; }

    /// Column of the position just after the last unit.
    int endColumn() const @property { return _endColumn; }

    /// UTF-16 code-unit index just after the last unit.
    int endOffset() const @property { return _endOffset; }

    /// The data as a UTF-8 `string` (a lone surrogate becomes U+FFFD); null when there is no data.
    string dataText() const
    {
        if (!_hasData)
        {
            return null;
        }
        string text = utf8Lossy(_data);
        return text.length == 0 ? "" : text;
    }

    /// A terminal without span information (the end position equals the start).
    static Token terminal(int symbol, bool hasData, wstring data, int line, int column)
    {
        return terminal(symbol, hasData, data, line, column, 0, line, column, 0);
    }

    static Token terminal(int symbol, bool hasData, wstring data, int line, int column, int offset, int endLine,
        int endColumn, int endOffset)
    {
        return new Token(terminalRule, null, symbol, hasData, data, line, column, offset, endLine, endColumn, endOffset);
    }

    /// A reduction that initially sits at the lookahead (an empty reduction keeps that position).
    package(gold) static Token reduction(int rule, int symbol, int childCount, int line, int column, int offset)
    {
        return new Token(rule, new Token[childCount], symbol, false, null, line, column, offset, line, column, offset);
    }

    package(gold) void setSymbol(int symbol) { _symbol = symbol; }

    package(gold) void setStart(Token first)
    {
        _line = first._line;
        _column = first._column;
        _offset = first._offset;
    }

    package(gold) void setEnd(Token last)
    {
        _endLine = last._endLine;
        _endColumn = last._endColumn;
        _endOffset = last._endOffset;
    }

    package(gold) void setChild(int index, Token child) { _children[index] = child; }
}
