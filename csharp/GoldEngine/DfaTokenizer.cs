// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>Longest-match DFA scanner (C: RetrieveToken / ReadString) that also tracks line and column.</summary>
public sealed class DfaTokenizer
{
    private readonly FlatTables _tables;
    private readonly Utf16Text _text;
    private readonly int _base;
    private int _position;
    private bool _complete;

    /// <summary>Compiles the flat tables itself; prefer the overload below when scanning many texts.</summary>
    public DfaTokenizer(Grammar grammar, Utf16Text text)
        : this(new FlatTables(grammar), text)
    {
    }

    public DfaTokenizer(FlatTables tables, Utf16Text text)
        : this(tables, text, 1, 1, 0, true)
    {
    }

    /// <summary>
    /// Continues a chunked input: <paramref name="line"/>, <paramref name="column"/> and <paramref name="offset"/>
    /// give the position of the first unit of <paramref name="text"/>. With <paramref name="complete"/> false more input
    /// may follow, so a token touching the end of the text is not decided yet and <see cref="NextToken"/> returns null.
    /// </summary>
    public DfaTokenizer(FlatTables tables, Utf16Text text, int line, int column, int offset, bool complete)
    {
        _tables = tables;
        _text = text;
        Line = line;
        Column = column;
        _base = offset;
        _complete = complete;
    }

    public int Line { get; private set; }

    public int Column { get; private set; }

    /// <summary>Absolute index (UTF-16 units) of the next unit to read.</summary>
    public int Offset => _base + _position;

    /// <summary>True once no more input follows.</summary>
    public bool IsComplete => _complete;

    /// <summary>Declares that no more input follows (see the constructor).</summary>
    public void SetComplete() => _complete = true;

    /// <summary>The units that have not been consumed yet (a zero-copy view).</summary>
    public ReadOnlyMemory<char> Remaining => _text.Slice(_position, _text.Length - _position);

    /// <summary>
    /// Scans the next terminal. EOF has symbol 0 and no data; unknown input yields a 1-unit Error token.
    /// Returns null when a chunked input must grow before the token can be decided.
    /// </summary>
    public Token? NextToken()
    {
        int startLine = Line;
        int startColumn = Column;
        ReadOnlySpan<char> span = _text.Span;
        if (_position >= span.Length)
        {
            return _complete
                ? Token.Terminal(Grammar.EofSymbol, null, startLine, startColumn, Offset, startLine, startColumn, Offset)
                : null;
        }

        int dfa = _tables.InitialDfaState;
        int scanned = 0;
        int acceptDfa = -1;
        int acceptLength = 0;
        while (_position + scanned < span.Length)
        {
            if (_tables.DfaAccept(dfa) >= 0)
            {
                acceptDfa = dfa;
                acceptLength = scanned;
            }

            int next = _tables.DfaNext(dfa, span[_position + scanned]);
            if (next < 0)
            {
                break;
            }

            dfa = next;
            scanned++;
        }

        if (!_complete && _position + scanned >= span.Length)
        {
            return null; // the match might still grow
        }

        if (_tables.DfaAccept(dfa) >= 0)
        {
            return Read(_tables.DfaAccept(dfa), scanned, startLine, startColumn);
        }

        if (acceptDfa >= 0)
        {
            return Read(_tables.DfaAccept(acceptDfa), acceptLength, startLine, startColumn);
        }

        return Read(Grammar.ErrorSymbol, 1, startLine, startColumn);
    }

    /// <summary>
    /// Skips the rest of the current line including its terminator (after a line-comment symbol). Returns false
    /// when a chunked input ended before the line break (or right after a CR that might be followed by an LF);
    /// the units seen so far are consumed and the call is repeated after more input arrived.
    /// </summary>
    public bool SkipLineComment()
    {
        ReadOnlySpan<char> span = _text.Span;
        while (_position < span.Length && span[_position] != '\r' && span[_position] != '\n')
        {
            _position++;
        }
        if (!_complete && (_position >= span.Length || (span[_position] == '\r' && _position + 1 >= span.Length)))
        {
            return false;
        }
        if (_position < span.Length && span[_position] == '\r')
        {
            _position++;
        }
        if (_position < span.Length && span[_position] == '\n')
        {
            _position++;
        }
        Line++;
        Column = 1;
        return true;
    }

    private Token Read(int symbol, int count, int startLine, int startColumn)
    {
        ReadOnlySpan<char> span = _text.Span;
        int start = _position;
        for (int i = 0; i < count; i++)
        {
            char unit = span[_position];
            if (unit == '\r' && _position + 1 < span.Length && span[_position + 1] != '\n')
            {
                Line++;
                Column = 0;
            }
            if (unit == '\n')
            {
                Line++;
                Column = 0;
            }
            _position++;
            Column++;
        }
        return Token.Terminal(symbol, _text.Slice(start, count), startLine, startColumn, _base + start, Line, Column,
            _base + _position);
    }
}
