// Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (run by run_test.sh).
// The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
import com.kessels.gold.engine.Diagnostic;
import com.kessels.gold.engine.Diagnostics;
import com.kessels.gold.engine.Grammar;
import com.kessels.gold.engine.ParseResult;
import com.kessels.gold.engine.ParseStatus;
import com.kessels.gold.engine.Parser;
import com.kessels.gold.engine.ParserOptions;
import com.kessels.gold.engine.Tree;
import com.kessels.gold.engine.Utf16Text;
import java.util.List;

public final class RecoverTest {
    private record Case(String source, String[] sync, int limit) {}

    private static String statusName(ParseStatus status) {
        StringBuilder name = new StringBuilder();
        for (String part : status.name().split("_")) {
            name.append(part.charAt(0)).append(part.substring(1).toLowerCase());
        }
        return name.toString();
    }

    /** "did you mean": the Kw grammar has keywords next to an identifier class (see tools/pgt/make_kw_grammar.py). */
    private static void hintCases() {
        Grammar kw = KwGrammar.create();
        String[] sources = {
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
        };
        int number = 0;
        for (String source : sources) {
            number++;
            Utf16Text text = Utf16Text.fromString(source);
            ParseResult result = new Parser(kw).parse(text, ParserOptions.defaults().withTrimReductions(true));
            Diagnostic diagnostic = Diagnostics.diagnose(kw, result, "input.txt");
            System.out.println("== hint " + number + ": " + source + " ==");
            System.out.println(Diagnostics.renderText(diagnostic, text));
            System.out.println("json:");
            System.out.println(Diagnostics.renderJson(diagnostic, false));
            System.out.println("lsp:");
            System.out.println(Diagnostics.renderLsp(diagnostic, false));
            System.out.println();
        }
    }

    public static void main(String[] args) {
        Grammar grammar = StmtsGrammar.create();
        String[] sync = {";", "}"};
        List<Case> cases = List.of(
                new Case("1 + 2; 3 * 4;", sync, 100),
                new Case("1 + ; 2 * 3;", sync, 100),
                new Case("1 2; 3 + ; 4 * ; 5;", sync, 100),
                new Case("{ 1 + ; 2; } 3;", sync, 100),
                new Case("1 + 2; $ 3; 4 @ 5;", sync, 100),
                new Case("(1 +; 2; 3;", sync, 100),
                new Case("4; (1 + ; 5;", sync, 100),
                new Case("1 + 2", sync, 100),
                new Case("1; 2 + 3", sync, 100),
                new Case("1 +\n;\n2 * ;\n3;", sync, 100),
                new Case("1 2; 3 + ; 4 * ; 5;", sync, 2),
                new Case("1 + ; 2;", new String[0], 100));
        int number = 0;
        for (Case c : cases) {
            number++;
            ParserOptions options = ParserOptions.defaults().withTrimReductions(true).withSyncTokens(c.sync()).withMaxErrors(c.limit());
            Utf16Text text = Utf16Text.fromString(c.source());
            ParseResult result = new Parser(grammar).parse(text, options);
            String label = c.limit() != 100 ? "max_errors=2" : c.sync().length == 0 ? "no recovery" : "sync ; }";
            System.out.println("== " + number + ": " + c.source().replace("\n", "\\n") + "  [" + label + "] ==");
            System.out.println("status: " + statusName(result.status()));
            System.out.println("errors: " + result.errors().size());
            System.out.println("truncated: " + (result.truncated() ? "true" : "false"));
            System.out.println("tree: " + (result.tree() != null ? Tree.toSexp(grammar, result.tree()) : "(none)"));
            String message = Diagnostics.formatErrors(grammar, result, text, "input.txt");
            if (message != null) {
                System.out.println("diagnostics:");
                System.out.println(message);
                List<Diagnostic> errors = Diagnostics.diagnoseAll(grammar, result, "input.txt");
                System.out.println("json:");
                System.out.println(Diagnostics.renderJsonList(errors, false));
                System.out.println("lsp:");
                System.out.println(Diagnostics.renderLspList(errors, false));
            }
            System.out.println();
        }
        try {
            new Parser(grammar).parse(Utf16Text.fromString("1;"), ParserOptions.defaults().withSyncTokens("nope"));
            System.out.println("unknown sync token: accepted (wrong)");
        } catch (IllegalArgumentException e) {
            System.out.println("unknown sync token: rejected");
        }
        hintCases();
    }
}
