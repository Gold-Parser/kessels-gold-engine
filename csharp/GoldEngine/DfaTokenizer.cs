// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>Longest-match DFA scanner (C: RetrieveToken / ReadString) that also tracks line and column.</summary>
public sealed class DfaTokenizer
{
    private readonly FlatTables _tables;
    private readonly Utf16Text _text;
    private int _position;

    /// <summary>Compiles the flat tables itself; prefer the overload below when scanning many texts.</summary>
    public DfaTokenizer(Grammar grammar, Utf16Text text)
        : this(new FlatTables(grammar), text)
    {
    }

    public DfaTokenizer(FlatTables tables, Utf16Text text)
    {
        _tables = tables;
        _text = text;
    }

    public int Line { get; private set; } = 1;

    public int Column { get; private set; } = 1;

    /// <summary>Scans the next terminal. EOF has symbol 0 and no data; unknown input yields a 1-unit Error token.</summary>
    public Token NextToken()
    {
        int startLine = Line;
        int startColumn = Column;
        ReadOnlySpan<char> span = _text.Span;
        if (_position >= span.Length)
        {
            return Token.Terminal(Grammar.EofSymbol, null, startLine, startColumn);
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

    /// <summary>Skips the rest of the current line including its terminator (after a line-comment symbol).</summary>
    public void SkipLineComment()
    {
        ReadOnlySpan<char> span = _text.Span;
        while (_position < span.Length && span[_position] != '\r' && span[_position] != '\n')
        {
            _position++;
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
        return Token.Terminal(symbol, _text.Slice(start, count), startLine, startColumn);
    }
}
