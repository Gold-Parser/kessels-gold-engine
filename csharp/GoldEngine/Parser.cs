// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>Parser driver (C: Parse). Stateless between calls, so one instance can be reused.</summary>
public sealed class Parser
{
    private readonly Grammar _grammar;
    private readonly FlatTables _tables;

    public Parser(Grammar grammar)
    {
        _grammar = grammar;
        _tables = new FlatTables(grammar);
    }

    public ParseResult ParseString(string text, ParserOptions? options = null) =>
        Parse(Utf16Text.FromString(text), options);

    public ParseResult ParseFile(string path, ParserOptions? options = null) =>
        Parse(Utf16Text.FromFile(path), options);

    public ParseResult Parse(Utf16Text text, ParserOptions? options = null)
    {
        options ??= ParserOptions.Default;
        if (text.Length == 0)
        {
            return new ParseResult(ParseStatus.Accept, null);
        }

        var trace = options.Trace;
        bool[]? sync = ResolveSyncTokens(options);
        bool recover = sync is not null;
        int maxErrors = options.MaxErrors;
        var lexer = new Lexer(_tables, text, trace);
        var machine = new LalrMachine(_tables, _grammar, options.TrimReductions, trace);
        var errors = new List<ParseResult>();

        ParseResult Finish(Token? tree, bool truncated = false)
        {
            var first = errors[0];
            return first with { Errors = errors, Tree = tree, Truncated = truncated };
        }

        // Cuts the stack at the deepest entry that accepts `symbol`; false if no entry does.
        bool Resync(int symbol)
        {
            int height = machine.Height;
            while (height >= 0 && !machine.AcceptsAt(height, symbol))
            {
                height--;
            }
            if (height < 0)
            {
                return false;
            }
            machine.Truncate(height);
            return true;
        }

        bool skipping = false; // after a syntax error: dropping tokens until a synchronizing token
        Token? token = null;
        while (true)
        {
            if (token is null)
            {
                token = lexer.Next()!;
                if (lexer.Status != LexStatus.Ok)
                {
                    var failure = new ParseResult(lexer.Status switch
                    {
                        LexStatus.LexicalError => ParseStatus.LexicalError,
                        LexStatus.TokenError => ParseStatus.TokenError,
                        _ => ParseStatus.CommentError,
                    }, token);
                    bool broken = lexer.Status == LexStatus.TokenError;
                    token = null;
                    if (!recover || broken)
                    {
                        if (errors.Count > 0)
                        {
                            errors.Add(failure);
                            return Finish(null);
                        }
                        return failure;
                    }
                    errors.Add(failure); // lexical and comment errors: report, drop the token, go on
                    if (errors.Count >= maxErrors)
                    {
                        return Finish(null, true);
                    }
                    continue;
                }
            }
            int symbol = token.Symbol;
            bool atEnd = _grammar.KindOf(symbol) == SymbolKind.Eof;

            if (skipping)
            {
                // Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts.
                if ((!sync![symbol] && !atEnd) || !Resync(symbol))
                {
                    if (atEnd)
                    {
                        return Finish(null);
                    }
                    token = null;
                    continue;
                }
                skipping = false;
            }

            trace?.Write($"Token Read: Lalr={machine.State} Symbol={_grammar.NameOf(symbol)}[{symbol}] Value='{(token.Data is { } d ? d.ToString() : "(null)")}'");
            var step = machine.Feed(token);
            if (step == LalrStep.SyntaxError)
            {
                var failure = new ParseResult(ParseStatus.SyntaxError, token, machine.State, machine.ErrorStack());
                if (!recover)
                {
                    return failure;
                }
                errors.Add(failure);
                if (errors.Count >= maxErrors)
                {
                    return Finish(null, true);
                }
                skipping = true; // the offending token is looked at again: it may be the synchronizing token
                continue;
            }
            token = null;
            if (step == LalrStep.Accept)
            {
                var root = machine.Top;
                if (errors.Count > 0)
                {
                    return Finish(root);
                }
                return new ParseResult(ParseStatus.Accept, root) { Tree = recover ? root : null };
            }
        }
    }

    /// <summary>Flags of the synchronizing terminals, or null when recovery is off. Unknown names throw.</summary>
    private bool[]? ResolveSyncTokens(ParserOptions options)
    {
        if (options.SyncTokens is not { Count: > 0 } names)
        {
            return null;
        }
        var flags = new bool[_grammar.Symbols.Count];
        foreach (var name in names)
        {
            int index = -1;
            for (int i = 0; i < _grammar.Symbols.Count; i++)
            {
                if (_grammar.KindOf(i) == SymbolKind.Terminal && _grammar.NameOf(i) == name)
                {
                    index = i;
                    break;
                }
            }
            if (index < 0)
            {
                throw new ArgumentException($"unknown synchronizing token: {name}", nameof(options));
            }
            flags[index] = true;
        }
        return flags;
    }
}
