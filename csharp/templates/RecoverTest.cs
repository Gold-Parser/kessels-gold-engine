// Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (run by run_test.sh).
// The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
using Kessels.Gold.Engine;

internal static class RecoverTest
{
    private static int Main()
    {
        Grammar grammar = StmtsGrammar.Create();
        string[] sync = [";", "}"];
        (string Source, string[] Sync, int Limit)[] cases =
        [
            ("1 + 2; 3 * 4;", sync, 100),
            ("1 + ; 2 * 3;", sync, 100),
            ("1 2; 3 + ; 4 * ; 5;", sync, 100),
            ("{ 1 + ; 2; } 3;", sync, 100),
            ("1 + 2; $ 3; 4 @ 5;", sync, 100),
            ("(1 +; 2; 3;", sync, 100),
            ("4; (1 + ; 5;", sync, 100),
            ("1 + 2", sync, 100),
            ("1; 2 + 3", sync, 100),
            ("1 +\n;\n2 * ;\n3;", sync, 100),
            ("1 2; 3 + ; 4 * ; 5;", sync, 2),
            ("1 + ; 2;", [], 100),
        ];
        var parser = new Parser(grammar);
        int number = 0;
        foreach (var (source, syncTokens, limit) in cases)
        {
            number++;
            var options = new ParserOptions(true, null, syncTokens, limit);
            var text = Utf16Text.FromString(source);
            var result = parser.Parse(text, options);
            string label = limit != 100 ? "max_errors=2" : syncTokens.Length == 0 ? "no recovery" : "sync ; }";
            Console.Write($"== {number}: {source.Replace("\n", "\\n")}  [{label}] ==\n");
            Console.Write($"status: {result.Status}\n");
            Console.Write($"errors: {result.Errors.Count}\n");
            Console.Write($"truncated: {(result.Truncated ? "true" : "false")}\n");
            Console.Write($"tree: {(result.Tree is not null ? Tree.ToSexp(grammar, result.Tree) : "(none)")}\n");
            string? message = Diagnostics.FormatErrors(grammar, result, text, "input.txt");
            if (message is not null)
            {
                Console.Write($"diagnostics:\n{message}\n");
                var errors = Diagnostics.DiagnoseAll(grammar, result, "input.txt");
                Console.Write($"json:\n{Diagnostics.RenderJsonList(errors)}\n");
                Console.Write($"lsp:\n{Diagnostics.RenderLspList(errors)}\n");
            }
            Console.Write("\n");
        }
        try
        {
            parser.Parse(Utf16Text.FromString("1;"), new ParserOptions(false, null, ["nope"]));
            Console.Write("unknown sync token: accepted (wrong)\n");
        }
        catch (ArgumentException)
        {
            Console.Write("unknown sync token: rejected\n");
        }

        // "did you mean": the Kw grammar has keywords next to an identifier class (see tools/pgt/make_kw_grammar.py)
        Grammar kw = KwGrammar.Create();
        string[] hintCases =
        [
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
        foreach (string source in hintCases)
        {
            number++;
            var text = Utf16Text.FromString(source);
            var result = new Parser(kw).Parse(text, new ParserOptions(true));
            Diagnostic diagnostic = Diagnostics.Diagnose(kw, result, "input.txt")!;
            Console.Write($"== hint {number}: {source} ==\n");
            Console.Write($"{Diagnostics.RenderText(diagnostic, text)}\n");
            Console.Write($"json:\n{Diagnostics.RenderJson(diagnostic)}\n");
            Console.Write($"lsp:\n{Diagnostics.RenderLsp(diagnostic)}\n\n");
        }

        return 0;
    }
}
