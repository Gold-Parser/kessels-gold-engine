// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
using System.Text;
using Kessels.Gold.Engine;
using Sample;

// Runs the documented sample cases; output must equal docs/expected_output.txt.
var grammar = SumGrammar.Create();
var parser = new Parser(grammar);
var noTrim = ParserOptions.Default;
var trim = new ParserOptions(TrimReductions: true);
var stdout = Console.Out;

const string source = "1 + 2 /* block */ + 3 // trailing\n";
Run("A: string, trim=off", () => parser.ParseString(source, noTrim));
Run("B: string, trim=on", () => parser.ParseString(source, trim));
Run("C: file with CRLF, trim=on", ParseTempFile);
Run("D: syntax error", () => parser.ParseString("1 + + 2", noTrim));
Run("E: lexical error", () => parser.ParseString("1 $ 2", noTrim));
Run("F: unterminated comment", () => parser.ParseString("1 + /* never closed", noTrim));
Run("G: empty input", () => parser.ParseString("", noTrim));
Run("H: unicode whitespace", () => parser.ParseString("1\u00A0+\u30002", noTrim));
Run("I: trace, trim=on", () => parser.ParseString("1 + 2", trim with { Trace = new ConsoleTrace() }));
Run("J: syntax error at first token", () => parser.ParseString("+ 1", noTrim));
Run("K: nested comments", () => parser.ParseString("1 /* a /* b */ c */ + 2", trim));
Run("L: line comment at EOF", () => parser.ParseString("1 + 2 // no newline", trim));
Run("M: lone CR and CRLF line breaks", () => parser.ParseString("1\r+\r\n2", trim));
LexerCases();
stdout.Flush();
return 0;

void LexerCases()
{
    const string mixed = "40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4";
    stdout.Write("== N: lexer-only token list with positions ==\n");
    stdout.Write(string.Join("\n", LexWhole(mixed)) + "\n\n");

    stdout.Write("== O: chunked lexing equals whole-text lexing ==\n");
    string[] sources = [mixed, "1 $ 2", "1 + /* never closed", "7 // tail\r\n+ 8"];
    for (int index = 0; index < sources.Length; index++)
    {
        string input = sources[index];
        var whole = LexWhole(input);
        bool same = true;
        for (int size = 1; size <= input.Length; size++)
        {
            same = same && LexChunked(input, size).SequenceEqual(whole);
        }
        stdout.Write($"input {index + 1}: {whole.Count} tokens, chunk sizes 1..{input.Length} {(same ? "identical" : "DIFFER")}\n");
        foreach (var line in whole.Where(l => !l.StartsWith("Ok ")))
        {
            stdout.Write($"  problem: {line}\n");
        }
    }
    stdout.Write("\n");

    stdout.Write("== P: parse tree spans ==\n");
    var sb = new StringBuilder();
    DumpSpans(sb, parser.ParseString("1 +\n 22 + 3", trim).Token!, 0);
    stdout.Write(sb + "\n");
}

string Span(Token t) => $"{t.Line}:{t.Column}-{t.EndLine}:{t.EndColumn} @{t.Offset}..{t.EndOffset}";

string LexLine(LexStatus status, Token t) =>
    $"{status} {grammar.NameOf(t.Symbol)}{(t.Data is null ? "" : $" '{t.DataText()}'")} {Span(t)}";

bool IsEof(Lexer lexer, Token t) => lexer.Status == LexStatus.Ok && grammar.KindOf(t.Symbol) == SymbolKind.Eof;

List<string> LexWhole(string input)
{
    var lexer = new Lexer(grammar, Utf16Text.FromString(input));
    var lines = new List<string>();
    while (true)
    {
        var t = lexer.Next()!;
        lines.Add(LexLine(lexer.Status, t));
        if (IsEof(lexer, t))
        {
            return lines;
        }
    }
}

List<string> LexChunked(string input, int size)
{
    var lexer = Lexer.Streaming(grammar);
    var lines = new List<string>();
    for (int start = 0; start < input.Length; start += size)
    {
        lexer.Feed(input.Substring(start, Math.Min(size, input.Length - start)));
        Drain(lexer, lines);
    }
    lexer.Finish();
    Drain(lexer, lines);
    return lines;
}

void Drain(Lexer lexer, List<string> lines)
{
    while (true)
    {
        var t = lexer.Next();
        if (lexer.Status == LexStatus.NeedMore)
        {
            return;
        }
        lines.Add(LexLine(lexer.Status, t!));
        if (IsEof(lexer, t!))
        {
            return;
        }
    }
}

void DumpSpans(StringBuilder sb, Token t, int depth)
{
    sb.Append(' ', depth * 2).Append(grammar.NameOf(t.Symbol));
    if (!t.IsReduction)
    {
        sb.Append($" '{t.DataText()}'");
    }
    sb.Append(' ').Append(Span(t)).Append('\n');
    foreach (var child in t.Children)
    {
        DumpSpans(sb, child, depth + 1);
    }
}

ParseResult ParseTempFile()
{
    string file = Path.GetTempFileName();
    try
    {
        File.WriteAllText(file, "40 +\r\n  2\r\n", new UTF8Encoding(false));
        return parser.ParseFile(file, trim);
    }
    finally
    {
        File.Delete(file);
    }
}

void Run(string title, Func<ParseResult> parse)
{
    stdout.Write($"== {title} ==\n");
    var result = parse();
    var sb = new StringBuilder($"status: {result.Status}\n");
    if (result.Status == ParseStatus.SyntaxError)
    {
        sb.Append($"lalr state: {result.LalrState}\n");
    }
    if (result.IsAccepted)
    {
        if (result.Token is null)
        {
            sb.Append("(no tokens)\n");
        }
        else
        {
            Dump(sb, result.Token, 0);
        }
    }
    else if (result.Token is { } token)
    {
        sb.Append($"token: '{token.DataText()}' @{token.Line}:{token.Column}\n");
    }
    sb.Append('\n');
    stdout.Write(sb.ToString());
}

void Dump(StringBuilder sb, Token token, int depth)
{
    sb.Append(' ', depth * 2).Append(grammar.NameOf(token.Symbol));
    if (token.IsReduction)
    {
        sb.Append($" [rule {token.ReductionRule}: {grammar.Rules[token.ReductionRule].Description}]");
    }
    else
    {
        sb.Append($" '{token.DataText()}'");
    }
    sb.Append($" @{token.Line}:{token.Column}\n");
    foreach (var child in token.Children)
    {
        Dump(sb, child, depth + 1);
    }
}
