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
        var tokenizer = new DfaTokenizer(_tables, text);
        var machine = new LalrMachine(_tables, _grammar, options.TrimReductions, trace);
        var commentStarts = new List<Token>();

        while (true)
        {
            var token = tokenizer.NextToken();
            var kind = _grammar.KindOf(token.Symbol);

            if (commentStarts.Count > 0)
            {
                switch (kind)
                {
                    case SymbolKind.CommentStart:
                        commentStarts.Add(token);
                        break;
                    case SymbolKind.CommentEnd:
                        commentStarts.RemoveAt(commentStarts.Count - 1);
                        break;
                    case SymbolKind.Eof:
                        return new ParseResult(ParseStatus.CommentError, commentStarts[^1]);
                }
                continue;
            }

            switch (kind)
            {
                case SymbolKind.CommentStart:
                    trace?.Write("Parse: skipping comment.");
                    commentStarts.Add(token);
                    continue;
                case SymbolKind.CommentLine:
                    tokenizer.SkipLineComment();
                    continue;
                case SymbolKind.Error:
                    return new ParseResult(ParseStatus.LexicalError, token);
                case SymbolKind.WhiteSpace:
                    continue;
                case SymbolKind.NonTerminal:
                    trace?.Write($"Error: tokenizer returned SYMBOLNONTERMINAL '{token.Data}'.");
                    return new ParseResult(ParseStatus.TokenError, token);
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
