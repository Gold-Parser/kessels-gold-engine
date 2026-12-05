// Lexer-only and chunked access to the tokenizer (comments and white space handled).
// Added on top of the Kessels engine port; the layout is identical in every language port.
// The parser itself reads its tokens through this class, so both always agree.
module gold.engine.lexer;

import std.format : format;

import gold.engine.enums;
import gold.engine.flat;
import gold.engine.grammar;
import gold.engine.result;
import gold.engine.text;
import gold.engine.token;
import gold.engine.tokenizer;

/// Yields the significant terminals of an input: no tree, no LALR machine.
/// White space and comments (nested block comments and line comments) are skipped exactly like the parser
/// does. Tokens are zero-copy views of the text. After EOF the EOF token is returned again on every call. A
/// lexical error does not stop the lexer; it continues behind the character.
final class Lexer
{
    private FlatTables _tables;
    private IParseTrace _trace;
    private bool _streaming;
    private Token[] _comments;
    private DfaTokenizer _tokenizer;
    private bool _skippingLine;
    private LexStatus _status = LexStatus.ok;
    private Token _errorToken;

    this(Grammar grammar, Utf16Text text)
    {
        this(new FlatTables(grammar), text, null);
    }

    this(FlatTables tables, Utf16Text text, IParseTrace trace = null)
    {
        this(tables, new DfaTokenizer(tables, text), trace, false);
    }

    private this(FlatTables tables, DfaTokenizer tokenizer, IParseTrace trace, bool streaming)
    {
        _tables = tables;
        _tokenizer = tokenizer;
        _trace = trace;
        _streaming = streaming;
    }

    /// A lexer that receives its input in pieces: `feed` chunks, then `finish`. A token is only returned when it is
    /// certain that more input cannot change it, so the token stream (symbols, text, line, column, offsets) is
    /// identical for every way of cutting the input. In D the tokens stay valid after later feeds (the GC keeps the
    /// buffers they view alive).
    static Lexer streaming(FlatTables tables, IParseTrace trace = null)
    {
        return new Lexer(tables, new DfaTokenizer(tables, Utf16Text.fromUnits(""w), 1, 1, 0, false), trace, true);
    }

    static Lexer streaming(Grammar grammar)
    {
        return streaming(new FlatTables(grammar));
    }

    /// Appends input (streaming lexers only). Chunks may split tokens, surrogate pairs and CR LF.
    void feed(wstring chunk)
    {
        if (!_streaming)
        {
            throw new Exception("feed() needs a lexer created with Lexer.streaming()");
        }
        auto old = _tokenizer;
        if (old.isComplete)
        {
            throw new Exception("feed() after finish()");
        }
        wstring joined = old.remaining ~ chunk;
        _tokenizer = new DfaTokenizer(_tables, Utf16Text.fromUnits(joined), old.line, old.column, old.offset, false);
    }

    /// Same as `feed(wstring)` for a UTF-8 chunk (it must not split a multi-byte character).
    void feed(string chunk)
    {
        import std.utf : toUTF16;

        feed(chunk.toUTF16);
    }

    /// Declares the input complete (streaming lexers only).
    void finish()
    {
        if (_streaming)
        {
            _tokenizer.setComplete();
        }
    }

    /// Outcome of the last `next`.
    LexStatus status() const @property { return _status; }

    /// The token of the last error status, otherwise null.
    Token errorToken() @property { return _errorToken; }

    int line() const @property { return _tokenizer.line; }

    int column() const @property { return _tokenizer.column; }

    int offset() const @property { return _tokenizer.offset; }

    /// The next significant token, or null when the status is `LexStatus.needMore`.
    Token next()
    {
        auto grammar = _tables.grammar;
        while (true)
        {
            if (_skippingLine)
            {
                if (!_tokenizer.skipLineComment())
                {
                    _status = LexStatus.needMore;
                    return null;
                }
                _skippingLine = false;
            }

            auto token = _tokenizer.nextToken();
            if (token is null)
            {
                _status = LexStatus.needMore;
                return null;
            }
            auto kind = grammar.kindOf(token.symbol);

            if (_comments.length > 0)
            {
                switch (kind)
                {
                    case SymbolKind.commentStart:
                        _comments ~= token;
                        break;
                    case SymbolKind.commentEnd:
                        _comments.length = _comments.length - 1;
                        break;
                    case SymbolKind.eof:
                        auto start = _comments[$ - 1];
                        _comments.length = 0;
                        return fail(LexStatus.commentError, start);
                    default:
                        break;
                }
                continue;
            }

            switch (kind)
            {
                case SymbolKind.commentStart:
                    if (_trace !is null)
                    {
                        _trace.write("Parse: skipping comment.");
                    }
                    _comments ~= token;
                    break;
                case SymbolKind.commentLine:
                    _skippingLine = true;
                    break;
                case SymbolKind.error:
                    return fail(LexStatus.lexicalError, token);
                case SymbolKind.whiteSpace:
                    break;
                case SymbolKind.nonTerminal:
                    if (_trace !is null)
                    {
                        _trace.write(format("Error: tokenizer returned SYMBOLNONTERMINAL '%s'.", token.dataText));
                    }
                    return fail(LexStatus.tokenError, token);
                default:
                    _status = LexStatus.ok;
                    return token;
            }
        }
    }

    /// `foreach (token; lexer)`: terminals until EOF (not yielded), an error or, when streaming, the end of the fed
    /// input. Afterwards `status` tells which of those happened; iterating again continues.
    int opApply(scope int delegate(Token) dg)
    {
        auto grammar = _tables.grammar;
        while (true)
        {
            auto token = next();
            if (token is null || _status != LexStatus.ok || grammar.kindOf(token.symbol) == SymbolKind.eof)
            {
                return 0;
            }
            if (int result = dg(token))
            {
                return result;
            }
        }
    }

    private Token fail(LexStatus status, Token token)
    {
        _status = status;
        _errorToken = token;
        return token;
    }
}
