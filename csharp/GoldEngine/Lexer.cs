// Lexer-only and chunked access to the tokenizer (comments and white space handled).
// Added on top of the Kessels engine port; the layout is identical in every language port.
// The parser itself reads its tokens through this class, so both always agree.
using System.Collections;

namespace Kessels.Gold.Engine;

/// <summary>
/// Yields the significant terminals of an input: no tree, no LALR machine.
/// White space and comments (nested block comments and line comments) are skipped exactly like the parser
/// does. Tokens are zero-copy views of the text. After EOF the EOF token is returned again on every call. A
/// lexical error does not stop the lexer; it continues behind the character.
/// </summary>
public sealed class Lexer : IEnumerable<Token>
{
    private readonly FlatTables _tables;
    private readonly IParseTrace? _trace;
    private readonly bool _streaming;
    private readonly List<Token> _comments = [];
    private DfaTokenizer _tokenizer;
    private bool _skippingLine;

    public Lexer(Grammar grammar, Utf16Text text)
        : this(new FlatTables(grammar), text, null)
    {
    }

    public Lexer(FlatTables tables, Utf16Text text, IParseTrace? trace = null)
        : this(tables, new DfaTokenizer(tables, text), trace, false)
    {
    }

    private Lexer(FlatTables tables, DfaTokenizer tokenizer, IParseTrace? trace, bool streaming)
    {
        _tables = tables;
        _tokenizer = tokenizer;
        _trace = trace;
        _streaming = streaming;
    }

    /// <summary>
    /// A lexer that receives its input in pieces: <see cref="Feed"/> chunks, then <see cref="Finish"/>.
    /// A token is only returned when it is certain that more input cannot change it, so the token stream
    /// (symbols, text, line, column, offsets) is identical for every way of cutting the input. Tokens are views
    /// into the current buffer and stay valid until the next Feed.
    /// </summary>
    public static Lexer Streaming(FlatTables tables, IParseTrace? trace = null) =>
        new(tables, new DfaTokenizer(tables, Utf16Text.FromString(""), 1, 1, 0, false), trace, true);

    public static Lexer Streaming(Grammar grammar) => Streaming(new FlatTables(grammar));

    /// <summary>Appends input (streaming lexers only). Chunks may split tokens, surrogate pairs and CR LF.</summary>
    public void Feed(string chunk)
    {
        if (!_streaming)
        {
            throw new InvalidOperationException("Feed() needs a lexer created with Lexer.Streaming()");
        }
        var old = _tokenizer;
        if (old.IsComplete)
        {
            throw new InvalidOperationException("Feed() after Finish()");
        }
        string joined = string.Concat(old.Remaining.Span, chunk);
        _tokenizer = new DfaTokenizer(_tables, Utf16Text.FromString(joined), old.Line, old.Column, old.Offset, false);
    }

    /// <summary>Declares the input complete (streaming lexers only).</summary>
    public void Finish()
    {
        if (_streaming)
        {
            _tokenizer.SetComplete();
        }
    }

    /// <summary>Outcome of the last <see cref="Next"/>.</summary>
    public LexStatus Status { get; private set; } = LexStatus.Ok;

    /// <summary>The token of the last error status, otherwise null.</summary>
    public Token? ErrorToken { get; private set; }

    public int Line => _tokenizer.Line;

    public int Column => _tokenizer.Column;

    public int Offset => _tokenizer.Offset;

    /// <summary>The next significant token, or null when the status is <see cref="LexStatus.NeedMore"/>.</summary>
    public Token? Next()
    {
        var grammar = _tables.Grammar;
        while (true)
        {
            if (_skippingLine)
            {
                if (!_tokenizer.SkipLineComment())
                {
                    Status = LexStatus.NeedMore;
                    return null;
                }
                _skippingLine = false;
            }

            var token = _tokenizer.NextToken();
            if (token is null)
            {
                Status = LexStatus.NeedMore;
                return null;
            }
            var kind = grammar.KindOf(token.Symbol);

            if (_comments.Count > 0)
            {
                switch (kind)
                {
                    case SymbolKind.CommentStart:
                        _comments.Add(token);
                        break;
                    case SymbolKind.CommentEnd:
                        _comments.RemoveAt(_comments.Count - 1);
                        break;
                    case SymbolKind.Eof:
                        var start = _comments[^1];
                        _comments.Clear();
                        return Fail(LexStatus.CommentError, start);
                }
                continue;
            }

            switch (kind)
            {
                case SymbolKind.CommentStart:
                    _trace?.Write("Parse: skipping comment.");
                    _comments.Add(token);
                    break;
                case SymbolKind.CommentLine:
                    _skippingLine = true;
                    break;
                case SymbolKind.Error:
                    return Fail(LexStatus.LexicalError, token);
                case SymbolKind.WhiteSpace:
                    break;
                case SymbolKind.NonTerminal:
                    _trace?.Write($"Error: tokenizer returned SYMBOLNONTERMINAL '{token.Data}'.");
                    return Fail(LexStatus.TokenError, token);
                default:
                    Status = LexStatus.Ok;
                    return token;
            }
        }
    }

    /// <summary>
    /// Terminals until EOF (not yielded), an error or, when streaming, the end of the fed input. Afterwards
    /// <see cref="Status"/> tells which of those happened; enumerating again continues.
    /// </summary>
    public IEnumerator<Token> GetEnumerator()
    {
        var grammar = _tables.Grammar;
        while (true)
        {
            var token = Next();
            if (token is null || Status != LexStatus.Ok || grammar.KindOf(token.Symbol) == SymbolKind.Eof)
            {
                yield break;
            }
            yield return token;
        }
    }

    IEnumerator IEnumerable.GetEnumerator() => GetEnumerator();

    private Token Fail(LexStatus status, Token token)
    {
        Status = status;
        ErrorToken = token;
        return token;
    }
}
