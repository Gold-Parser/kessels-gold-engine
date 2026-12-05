// Benchmark: tokenizer-only and full parse of a large Calc input. Usage: bench FILE [rounds]
module bench;

import std.conv : to;
import std.datetime.stopwatch : StopWatch, AutoStart;
import std.stdio : writefln, writeln;

import gold.engine;
import Calc_grammar;

int main(string[] args)
{
    int rounds = args.length > 2 ? args[2].to!int : 5;
    auto text = Utf16Text.fromFile(args[1]);
    auto grammar = CalcGrammar.create();
    double mb = text.length / 1e6;
    auto parser = new Parser(grammar);
    double bestLex = 1e9, bestParse = 1e9;
    long tokens = 0;
    foreach (r; 0 .. rounds)
    {
        auto watch = StopWatch(AutoStart.yes);
        auto tokenizer = new DfaTokenizer(TOKENIZER_ARG, text);
        long count = 0;
        while (tokenizer.nextToken().symbol != 0)
        {
            count++;
        }

        tokens = count;
        double lex = watch.peek.total!"usecs" / 1e6;
        if (lex < bestLex)
        {
            bestLex = lex;
        }

        watch.reset();
        auto result = parser.parse(text, ParserOptions(true));
        if (result.status != ParseStatus.accept)
        {
            throw new Exception("parse failed");
        }

        double parse = watch.peek.total!"usecs" / 1e6;
        if (parse < bestParse)
        {
            bestParse = parse;
        }
    }

    writefln("input %.1f MB, %d tokens | tokenize %.3f s (%.0f MB/s) | parse %.3f s (%.0f MB/s)", mb, tokens, bestLex,
        mb / bestLex, bestParse, mb / bestParse);
    return 0;
}
