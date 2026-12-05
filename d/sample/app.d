// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// Runs the documented sample cases; output must equal docs/expected_output.txt.
module app;

import std.array : Appender, appender, array, join;
import std.conv : to;
import std.file : remove, tempDir, write;
import std.path : buildPath;
import std.stdio : stdout;
import std.string : startsWith;

import gold.engine;
import sum_grammar;

Grammar grammar;
Parser parser;

int main()
{
    grammar = createSumGrammar();
    parser = new Parser(grammar);
    auto noTrim = ParserOptions.init;
    auto trim = ParserOptions(true);
    enum source = "1 + 2 /* block */ + 3 // trailing\n";

    run("A: string, trim=off", () => parser.parseString(source, noTrim));
    run("B: string, trim=on", () => parser.parseString(source, trim));
    run("C: file with CRLF, trim=on", () => parseTempFile(trim));
    run("D: syntax error", () => parser.parseString("1 + + 2", noTrim));
    run("E: lexical error", () => parser.parseString("1 $ 2", noTrim));
    run("F: unterminated comment", () => parser.parseString("1 + /* never closed", noTrim));
    run("G: empty input", () => parser.parseString("", noTrim));
    run("H: unicode whitespace", () => parser.parseString("1 +　2", noTrim));
    auto traced = trim;
    traced.trace = new ConsoleTrace();
    run("I: trace, trim=on", () => parser.parseString("1 + 2", traced));
    run("J: syntax error at first token", () => parser.parseString("+ 1", noTrim));
    run("K: nested comments", () => parser.parseString("1 /* a /* b */ c */ + 2", trim));
    run("L: line comment at EOF", () => parser.parseString("1 + 2 // no newline", trim));
    run("M: lone CR and CRLF line breaks", () => parser.parseString("1\r+\r\n2", trim));
    lexerCases(trim);
    stdout.flush();
    return 0;
}

void lexerCases(ParserOptions trim)
{
    enum mixed = "40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4"w;
    stdout.write("== N: lexer-only token list with positions ==\n");
    stdout.write(lexWhole(mixed).join("\n") ~ "\n\n");

    stdout.write("== O: chunked lexing equals whole-text lexing ==\n");
    wstring[] sources = [mixed, "1 $ 2"w, "1 + /* never closed"w, "7 // tail\r\n+ 8"w];
    foreach (index, input; sources)
    {
        auto whole = lexWhole(input);
        bool same = true;
        foreach (size; 1 .. input.length + 1)
        {
            same = same && lexChunked(input, size) == whole;
        }
        stdout.write("input ", index + 1, ": ", whole.length, " tokens, chunk sizes 1..", input.length, " ",
            same ? "identical" : "DIFFER", "\n");
        foreach (line; whole)
        {
            if (!line.startsWith("Ok "))
            {
                stdout.write("  problem: ", line, "\n");
            }
        }
    }
    stdout.write("\n");

    stdout.write("== P: parse tree spans ==\n");
    auto sb = appender!string;
    dumpSpans(sb, parser.parseString("1 +\n 22 + 3", trim).token, 0);
    stdout.write(sb[] ~ "\n");

    treeCases(trim);
}

string nameOf(Token t)
{
    return symbolName(grammar, t);
}

void treeCases(ParserOptions trim)
{
    auto root = parser.parseString("1 +\n 22 + 3", trim).token;
    stdout.write("== Q: tree utilities ==\n");
    stdout.write("sexp: ", toSexp(grammar, root), "\n");
    stdout.write("pretty:\n", toSexp(grammar, root, true), "\n");
    stdout.write("text: ", textOf(root), "\n");
    string[] texts;
    foreach (t; terminals(root))
    {
        texts ~= t.dataText;
    }
    stdout.write("terminals: ", texts.join(" | "), "\n");
    string[] names;
    foreach (t; walk(root))
    {
        names ~= nameOf(t);
    }
    stdout.write("walk: ", names.join(" "), "\n");
    string[] numbers;
    foreach (t; findAll(root, (Token t) => nameOf(t) == "Number"))
    {
        numbers ~= t.dataText;
    }
    stdout.write("find_all Number: ", numbers.join(" "), "\n");
    stdout.write("find_first +: ", span(findFirst(root, (Token t) => nameOf(t) == "+")), "\n");
    stdout.write("find_first Nope: ", findFirst(root, (Token t) => nameOf(t) == "Nope") is null ? "(none)" : "found", "\n");
    stdout.write("child_named Expr: ", toSexp(grammar, childNamed(grammar, root, "Expr")), "\n");
    stdout.write("children_named +: ", childrenNamed(grammar, root, "+").length, "\n");
    stdout.write("child_named Nope: ", childNamed(grammar, root, "Nope") is null ? "(none)" : "found", "\n");
    string[] events;
    visit(root, (Token t) { events ~= ">" ~ nameOf(t); return nameOf(t) != "Expr"; }, (Token t) { events ~= "<" ~ nameOf(t); });
    stdout.write("visit (skip Expr children): ", events.join(" "), "\n");
    stdout.write("quoting: ", atom("a \"b\"\\"), " ", atom(""), " ", atom("x;y"), " ", atom("tab\there"), "\n");
    auto deepSource = appender!string;
    deepSource ~= "1";
    foreach (_; 0 .. 20_000)
    {
        deepSource ~= " + 1";
    }
    auto deep = parser.parseString(deepSource[], trim).token;
    stdout.write("deep: ", walk(deep).array.length, " tokens, ", terminals(deep).length, " terminals, sexp ",
        toSexp(grammar, deep).length, " chars, text ", textOf(deep).length, " chars\n\n");
}

string span(Token t)
{
    return t.line.to!string ~ ":" ~ t.column.to!string ~ "-" ~ t.endLine.to!string ~ ":" ~ t.endColumn.to!string ~ " @"
        ~ t.offset.to!string ~ ".." ~ t.endOffset.to!string;
}

string lexLine(LexStatus status, Token t)
{
    return pascalName(status) ~ " " ~ grammar.nameOf(t.symbol) ~ (t.hasData ? " '" ~ t.dataText ~ "'" : "") ~ " " ~ span(t);
}

bool isEof(Lexer lexer, Token t)
{
    return lexer.status == LexStatus.ok && grammar.kindOf(t.symbol) == SymbolKind.eof;
}

string[] lexWhole(wstring input)
{
    auto lexer = new Lexer(grammar, Utf16Text.fromUnits(input));
    string[] lines;
    while (true)
    {
        auto t = lexer.next();
        lines ~= lexLine(lexer.status, t);
        if (isEof(lexer, t))
        {
            return lines;
        }
    }
}

string[] lexChunked(wstring input, size_t size)
{
    auto lexer = Lexer.streaming(grammar);
    string[] lines;
    for (size_t start = 0; start < input.length; start += size)
    {
        size_t end = start + size < input.length ? start + size : input.length;
        lexer.feed(input[start .. end]);
        drain(lexer, lines);
    }
    lexer.finish();
    drain(lexer, lines);
    return lines;
}

void drain(Lexer lexer, ref string[] lines)
{
    while (true)
    {
        auto t = lexer.next();
        if (lexer.status == LexStatus.needMore)
        {
            return;
        }
        lines ~= lexLine(lexer.status, t);
        if (isEof(lexer, t))
        {
            return;
        }
    }
}

void dumpSpans(ref Appender!string sb, Token t, int depth)
{
    foreach (_; 0 .. depth * 2)
    {
        sb ~= ' ';
    }
    sb ~= grammar.nameOf(t.symbol);
    if (!t.isReduction)
    {
        sb ~= " '" ~ t.dataText ~ "'";
    }
    sb ~= " " ~ span(t) ~ "\n";
    foreach (child; t.children)
    {
        dumpSpans(sb, child, depth + 1);
    }
}

ParseResult parseTempFile(ParserOptions trim)
{
    string file = buildPath(tempDir, "kessels_gold_d_sample.txt");
    write(file, "40 +\r\n  2\r\n");
    scope (exit) remove(file);
    return parser.parseFile(file, trim);
}

void run(string title, ParseResult delegate() parse)
{
    stdout.write("== ", title, " ==\n");
    auto result = parse();
    auto sb = appender!string;
    sb ~= "status: " ~ pascalName(result.status) ~ "\n";
    if (result.status == ParseStatus.syntaxError)
    {
        sb ~= "lalr state: " ~ result.lalrState.to!string ~ "\n";
    }
    if (result.isAccepted)
    {
        if (result.token is null)
        {
            sb ~= "(no tokens)\n";
        }
        else
        {
            dump(sb, result.token, 0);
        }
    }
    else if (result.token !is null)
    {
        sb ~= "token: '" ~ result.token.dataText ~ "' @" ~ result.token.line.to!string ~ ":" ~ result.token.column.to!string ~ "\n";
    }
    sb ~= "\n";
    stdout.write(sb[]);
}

void dump(ref Appender!string sb, Token token, int depth)
{
    foreach (_; 0 .. depth * 2)
    {
        sb ~= ' ';
    }
    sb ~= grammar.nameOf(token.symbol);
    if (token.isReduction)
    {
        sb ~= " [rule " ~ token.reductionRule.to!string ~ ": " ~ grammar.rules[token.reductionRule].description ~ "]";
    }
    else
    {
        sb ~= " '" ~ token.dataText ~ "'";
    }
    sb ~= " @" ~ token.line.to!string ~ ":" ~ token.column.to!string ~ "\n";
    foreach (child; token.children)
    {
        dump(sb, child, depth + 1);
    }
}
