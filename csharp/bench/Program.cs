// Benchmark: tokenizer-only and full parse of a large Calc input. Usage: Bench FILE [rounds]
using System.Diagnostics;
using Kessels.Gold.Engine;

int rounds = args.Length > 1 ? int.Parse(args[1]) : 5;
Utf16Text text = Utf16Text.FromFile(args[0]);
Grammar grammar = CalcGrammar.Create();
double mb = text.Length / 1e6;
var parser = new Parser(grammar);
double bestLex = 1e9, bestParse = 1e9;
long tokens = 0;
for (int r = 0; r < rounds; r++)
{
    var watch = Stopwatch.StartNew();
    var tokenizer = new DfaTokenizer(TOKENIZER_ARG, text);
    long count = 0;
    while (tokenizer.NextToken().Symbol != 0)
    {
        count++;
    }

    tokens = count;
    bestLex = Math.Min(bestLex, watch.Elapsed.TotalSeconds);

    watch.Restart();
    ParseResult result = parser.Parse(text, new ParserOptions(true));
    if (result.Status != ParseStatus.Accept)
    {
        throw new InvalidOperationException("parse failed");
    }

    bestParse = Math.Min(bestParse, watch.Elapsed.TotalSeconds);
}

Console.WriteLine($"input {mb:F1} MB, {tokens} tokens | tokenize {bestLex:F3} s ({mb / bestLex:F0} MB/s) | parse {bestParse:F3} s ({mb / bestParse:F0} MB/s)");
