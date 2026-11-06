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
stdout.Flush();
return 0;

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
