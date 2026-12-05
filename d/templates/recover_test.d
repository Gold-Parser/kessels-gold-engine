// Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (run by run_test.sh).
// The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
module recover_test;

import std.conv : to;
import std.array : replace;
import std.stdio : stdout;

import gold.engine;
import Kw_grammar;
import Stmts_grammar;

struct Case
{
    string source;
    string[] sync;
    int limit;
}

int main()
{
    Grammar grammar = StmtsGrammar.create();
    string[] sync = [";", "}"];
    Case[] cases = [
        Case("1 + 2; 3 * 4;", sync, 100),
        Case("1 + ; 2 * 3;", sync, 100),
        Case("1 2; 3 + ; 4 * ; 5;", sync, 100),
        Case("{ 1 + ; 2; } 3;", sync, 100),
        Case("1 + 2; $ 3; 4 @ 5;", sync, 100),
        Case("(1 +; 2; 3;", sync, 100),
        Case("4; (1 + ; 5;", sync, 100),
        Case("1 + 2", sync, 100),
        Case("1; 2 + 3", sync, 100),
        Case("1 +\n;\n2 * ;\n3;", sync, 100),
        Case("1 2; 3 + ; 4 * ; 5;", sync, 2),
        Case("1 + ; 2;", [], 100),
    ];
    auto parser = new Parser(grammar);
    int number = 0;
    foreach (c; cases)
    {
        number++;
        auto options = ParserOptions(true, null, c.sync, c.limit);
        auto text = Utf16Text.fromString(c.source);
        auto result = parser.parse(text, options);
        string label = c.limit != 100 ? "max_errors=2" : c.sync.length == 0 ? "no recovery" : "sync ; }";
        stdout.write("== ", number, ": ", c.source.replace("\n", "\\n"), "  [", label, "] ==\n");
        stdout.write("status: ", pascalName(result.status), "\n");
        stdout.write("errors: ", result.errors.length, "\n");
        stdout.write("truncated: ", result.truncated ? "true" : "false", "\n");
        stdout.write("tree: ", result.tree !is null ? toSexp(grammar, result.tree) : "(none)", "\n");
        string message = formatErrors(grammar, result, text, "input.txt");
        if (message !is null)
        {
            stdout.write("diagnostics:\n", message, "\n");
            auto errors = diagnoseAll(grammar, result, "input.txt");
            stdout.write("json:\n", renderJsonList(errors), "\n");
            stdout.write("lsp:\n", renderLspList(errors), "\n");
        }
        stdout.write("\n");
    }
    try
    {
        parser.parse(Utf16Text.fromString("1;"), ParserOptions(false, null, ["nope"]));
        stdout.write("unknown sync token: accepted (wrong)\n");
    }
    catch (ArgumentException)
    {
        stdout.write("unknown sync token: rejected\n");
    }

    // "did you mean": the Kw grammar has keywords next to an identifier class (see tools/pgt/make_kw_grammar.py)
    Grammar kw = KwGrammar.create();
    string[] hintCases = [
        "if x thne y = 1;",
        "while x dp y = 1;",
        "if x THEN y = 1;",
        "if x thn y = 1;",
        "if x thenn y = 1;",
        "if x qqqq y = 1;",
        "if x then;",
        "print 1",
        "while x d y = 1;",
        "pritn 1;",
        "print if;",
        "if x then y = 1; while (x dooo",
    ];
    number = 0;
    foreach (source; hintCases)
    {
        number++;
        auto text = Utf16Text.fromString(source);
        auto result = new Parser(kw).parse(text, ParserOptions(true));
        Diagnostic diagnostic = diagnose(kw, result, "input.txt").get;
        stdout.write("== hint ", number, ": ", source, " ==\n");
        stdout.write(renderText(diagnostic, text), "\n");
        stdout.write("json:\n", renderJson(diagnostic), "\n");
        stdout.write("lsp:\n", renderLsp(diagnostic), "\n\n");
    }
    return 0;
}
