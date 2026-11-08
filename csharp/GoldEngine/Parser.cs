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
        var lexer = new Lexer(_tables, text, trace);
        var machine = new LalrMachine(_tables, _grammar, options.TrimReductions, trace);

        while (true)
        {
            var token = lexer.Next()!;
            switch (lexer.Status)
            {
                case LexStatus.LexicalError:
                    return new ParseResult(ParseStatus.LexicalError, token);
                case LexStatus.TokenError:
                    return new ParseResult(ParseStatus.TokenError, token);
                case LexStatus.CommentError:
                    return new ParseResult(ParseStatus.CommentError, token);
            }

            trace?.Write($"Token Read: Lalr={machine.State} Symbol={_grammar.NameOf(token.Symbol)}[{token.Symbol}] Value='{(token.Data is { } d ? d.ToString() : "(null)")}'");
            switch (machine.Feed(token))
            {
                case LalrStep.SyntaxError:
                    return new ParseResult(ParseStatus.SyntaxError, token, machine.State, machine.ErrorStack());
                case LalrStep.Accept:
                    return new ParseResult(ParseStatus.Accept, machine.Top);
            }
        }
    }
}
