// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
module gold.engine.tokenizer;

import gold.engine.flat;
import gold.engine.grammar;
import gold.engine.text;
import gold.engine.token;

/// Longest-match DFA scanner (C: RetrieveToken / ReadString) that also tracks line and column.
final class DfaTokenizer
{
    private FlatTables _tables;
    private Utf16Text _text;
    private int _base;
    private int _position;
    private bool _complete;
    private int _line;
    private int _column;

    /// Compiles the flat tables itself; prefer the overload below when scanning many texts.
    this(Grammar grammar, Utf16Text text)
    {
        this(new FlatTables(grammar), text);
    }

    this(FlatTables tables, Utf16Text text)
    {
        this(tables, text, 1, 1, 0, true);
    }

    /// Continues a chunked input: `line`, `column` and `offset` give the position of the first unit of `text`. With
    /// `complete` false more input may follow, so a token touching the end of the text is not decided yet and
    /// `nextToken` returns null.
    this(FlatTables tables, Utf16Text text, int line, int column, int offset, bool complete)
    {
        _tables = tables;
        _text = text;
        _line = line;
        _column = column;
        _base = offset;
        _complete = complete;
    }

    int line() const @property { return _line; }

    int column() const @property { return _column; }

    /// Absolute index (UTF-16 units) of the next unit to read.
    int offset() const @property { return _base + _position; }

    /// True once no more input follows.
    bool isComplete() const @property { return _complete; }

    /// Declares that no more input follows (see the constructor).
    void setComplete() { _complete = true; }

    /// The units that have not been consumed yet (a zero-copy view).
    wstring remaining() @property
    {
        return _text.slice(_position, _text.length - _position);
    }

    /// Scans the next terminal. EOF has symbol 0 and no data; unknown input yields a 1-unit Error token.
    /// Returns null when a chunked input must grow before the token can be decided.
    Token nextToken()
    {
        int startLine = _line;
        int startColumn = _column;
        wstring span = _text.span;
        int length = cast(int) span.length;
        if (_position >= length)
        {
            return _complete
                ? Token.terminal(Grammar.eofSymbol, false, null, startLine, startColumn, offset, startLine, startColumn, offset)
                : null;
        }

        int dfa = _tables.initialDfaState;
        int scanned = 0;
        int acceptDfa = -1;
        int acceptLength = 0;
        while (_position + scanned < length)
        {
            if (_tables.dfaAccept(dfa) >= 0)
            {
                acceptDfa = dfa;
                acceptLength = scanned;
            }

            int next = _tables.dfaNext(dfa, span[_position + scanned]);
            if (next < 0)
            {
                break;
            }

            dfa = next;
            scanned++;
        }

        if (!_complete && _position + scanned >= length)
        {
            return null; // the match might still grow
        }

        if (_tables.dfaAccept(dfa) >= 0)
        {
            return read(_tables.dfaAccept(dfa), scanned, startLine, startColumn);
        }

        if (acceptDfa >= 0)
        {
            return read(_tables.dfaAccept(acceptDfa), acceptLength, startLine, startColumn);
        }

        return read(Grammar.errorSymbol, 1, startLine, startColumn);
    }

    /// Skips the rest of the current line including its terminator (after a line-comment symbol). Returns false when
    /// a chunked input ended before the line break (or right after a CR that might be followed by an LF); the units
    /// seen so far are consumed and the call is repeated after more input arrived.
    bool skipLineComment()
    {
        wstring span = _text.span;
        int length = cast(int) span.length;
        while (_position < length && span[_position] != '\r' && span[_position] != '\n')
        {
            _position++;
        }
        if (!_complete && (_position >= length || (span[_position] == '\r' && _position + 1 >= length)))
        {
            return false;
        }
        if (_position < length && span[_position] == '\r')
        {
            _position++;
        }
        if (_position < length && span[_position] == '\n')
        {
            _position++;
        }
        _line++;
        _column = 1;
        return true;
    }

    private Token read(int symbol, int count, int startLine, int startColumn)
    {
        wstring span = _text.span;
        int length = cast(int) span.length;
        int start = _position;
        foreach (i; 0 .. count)
        {
            wchar unit = span[_position];
            if (unit == '\r' && _position + 1 < length && span[_position + 1] != '\n')
            {
                _line++;
                _column = 0;
            }
            if (unit == '\n')
            {
                _line++;
                _column = 0;
            }
            _position++;
            _column++;
        }
        return Token.terminal(symbol, true, _text.slice(start, count), startLine, startColumn, _base + start, _line,
            _column, _base + _position);
    }
}
