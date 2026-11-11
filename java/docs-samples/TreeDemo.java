// Samples for docs/JAVA_TREE_UTILITIES.md: Tree.walk, Tree.visit and Tree.toSexp on the Calc grammar.
// Build and run: see java/docs-samples/README.md (run by java/templates/run_test.sh).
import com.kessels.gold.engine.Grammar;
import com.kessels.gold.engine.ParseResult;
import com.kessels.gold.engine.Parser;
import com.kessels.gold.engine.ParserOptions;
import com.kessels.gold.engine.Token;
import com.kessels.gold.engine.Tree;
import com.kessels.gold.engine.Utf16Text;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.List;
import java.util.stream.StreamSupport;

public final class TreeDemo {
    private TreeDemo() { }

    /** Parses an expression into a parse tree (the root Token); throws when the input is wrong. */
    static Token parse(Grammar grammar, String source, boolean trim) {
        ParseResult result = new Parser(grammar).parse(Utf16Text.fromString(source), ParserOptions.defaults().withTrimReductions(trim));
        if (!result.isAccepted()) {
            throw new IllegalArgumentException("cannot parse '" + source + "': " + result.status());
        }
        return result.token();
    }

    public static void main(String[] args) {
        Grammar grammar = CalcGrammar.create();
        Token root = parse(grammar, "1 + 2 * 3", false);

        // ---------------------------------------------------------------- Tree.walk
        System.out.println("== walk: every token, parents before children");
        int count = 0;
        for (Token token : Tree.walk(root)) {
            count++;
            String name = Tree.symbolName(grammar, token);
            System.out.println(token.isReduction() ? "reduction " + name + " (rule " + token.reductionRule() + ")"
                                                   : "terminal  " + name + " '" + token.dataText() + "'");
        }
        System.out.println("tokens: " + count);

        // the usual things walk is good for
        List<String> numbers = new ArrayList<>();
        for (Token token : Tree.walk(root)) {
            if (!token.isReduction() && Tree.symbolName(grammar, token).equals("Number")) {
                numbers.add(token.dataText() + "@" + token.line() + ":" + token.column());
            }
        }
        System.out.println("numbers with positions: " + numbers);
        System.out.println("walk is lazy, so you can stop early: first '*' is at column "
                + Tree.findFirst(root, t -> !t.isReduction() && "*".equals(t.dataText())).column());

        // walk returns an Iterable, so a stream is one call away
        long reductions = StreamSupport.stream(Tree.walk(root).spliterator(), false).filter(Token::isReduction).count();
        System.out.println("reductions: " + reductions + ", terminals: " + (count - reductions));

        // ---------------------------------------------------------------- Tree.visit
        System.out.println("== visit: enter and leave, with the depth");
        int[] depth = {0};
        Tree.visit(root,
                token -> {                                   // enter: before the children
                    System.out.println("  ".repeat(depth[0]) + "enter " + Tree.symbolName(grammar, token));
                    depth[0]++;
                    return true;                             // true = visit the children
                },
                token -> depth[0]--);                        // leave: after the children

        System.out.println("== visit: returning false skips the children (leave still runs)");
        int[] entered = {0};
        int[] left = {0};
        Tree.visit(root, token -> {
            entered[0]++;
            return !Tree.symbolName(grammar, token).equals("Mult Exp");   // do not look inside a product
        }, token -> left[0]++);
        System.out.println("entered " + entered[0] + " tokens, left " + left[0]);

        System.out.println("== visit: leave is a post-order, which is what an evaluator needs");
        for (String source : new String[] {"1 + 2 * 3", "(1 + 2) * 3", "10 / 2 + 1 * (3 - 4) - -5"}) {
            System.out.println(source + " = " + evaluate(grammar, parse(grammar, source, false)));
        }

        // ---------------------------------------------------------------- Tree.toSexp
        System.out.println("== toSexp");
        Token trimmed = parse(grammar, "(1 + 2) * 3", true);
        System.out.println(Tree.toSexp(grammar, trimmed));
        System.out.println(Tree.toSexp(grammar, trimmed, true));
        Token sum = Tree.findFirst(trimmed, t -> Tree.symbolName(grammar, t).equals("Add Exp") && t.children().size() == 3);
        System.out.println("any subtree: " + Tree.toSexp(grammar, sum));

        // ---------------------------------------------------------------- very deep trees
        StringBuilder chain = new StringBuilder("1");
        for (int i = 0; i < 20000; i++) {
            chain.append(" + 1");
        }
        Token deep = parse(grammar, chain.toString(), true);
        int tokens = 0;
        for (Token ignored : Tree.walk(deep)) {
            tokens++;
        }
        System.out.println("== deep tree: " + tokens + " tokens walked, toSexp length " + Tree.toSexp(grammar, deep).length());
    }

    /** Evaluates a Calc parse tree with Tree.visit: values are pushed on a stack as the nodes are left. */
    static int evaluate(Grammar grammar, Token root) {
        Deque<Integer> stack = new ArrayDeque<>();
        Tree.visit(root, null, token -> {
            List<Token> children = token.children();
            if (!token.isReduction()) {
                if (Tree.symbolName(grammar, token).equals("Number")) {
                    stack.push(Integer.parseInt(token.dataText()));
                }
            } else if (children.size() == 3 && !children.get(1).isReduction()) {          // a op b
                int right = stack.pop();
                int left = stack.pop();
                stack.push(switch (children.get(1).dataText()) {
                    case "+" -> left + right;
                    case "-" -> left - right;
                    case "*" -> left * right;
                    default -> left / right;
                });
            } else if (children.size() == 2 && "-".equals(children.get(0).dataText())) {   // - a
                stack.push(-stack.pop());
            }
            // every other rule (one child, or '(' expression ')') leaves its value as it is
        });
        return stack.pop();
    }
}
