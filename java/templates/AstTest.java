// Evaluates a Calc expression through the generated typed AST (run by run_test.sh).
import com.kessels.gold.engine.Grammar;
import com.kessels.gold.engine.ParseResult;
import com.kessels.gold.engine.Parser;
import com.kessels.gold.engine.ParserOptions;
import com.kessels.gold.engine.Token;
import com.kessels.gold.engine.Tree;
import com.kessels.gold.engine.Utf16Text;
import java.util.stream.Collectors;

public final class AstTest {
    private AstTest() { }

    static final class Evaluator extends AstVisitor<Integer> {
        @Override Integer visit_Ast_AddExp_AddExp_Plus_MultExp(Ast_AddExp_AddExp_Plus_MultExp n) { return n.children().get(0).accept(this) + n.children().get(2).accept(this); }
        @Override Integer visit_Ast_AddExp_AddExp_Minus_MultExp(Ast_AddExp_AddExp_Minus_MultExp n) { return n.children().get(0).accept(this) - n.children().get(2).accept(this); }
        @Override Integer visit_Ast_AddExp_MultExp(Ast_AddExp_MultExp n) { return n.children().get(0).accept(this); }
        @Override Integer visit_Ast_MultExp_MultExp_Times_NegateExp(Ast_MultExp_MultExp_Times_NegateExp n) { return n.children().get(0).accept(this) * n.children().get(2).accept(this); }
        @Override Integer visit_Ast_MultExp_MultExp_Div_NegateExp(Ast_MultExp_MultExp_Div_NegateExp n) { return n.children().get(0).accept(this) / n.children().get(2).accept(this); }
        @Override Integer visit_Ast_MultExp_NegateExp(Ast_MultExp_NegateExp n) { return n.children().get(0).accept(this); }
        @Override Integer visit_Ast_NegateExp_Minus_Value(Ast_NegateExp_Minus_Value n) { return -n.children().get(1).accept(this); }
        @Override Integer visit_Ast_NegateExp_Value(Ast_NegateExp_Value n) { return n.children().get(0).accept(this); }
        @Override Integer visit_Ast_Value_Number(Ast_Value_Number n) { return Integer.parseInt(n.children().get(0).text()); }
        @Override Integer visit_Ast_Value_Lparen_AddExp_Rparen(Ast_Value_Lparen_AddExp_Rparen n) { return n.children().get(1).accept(this); }
    }

    static final class Counter extends AstVisitor<Void> {
        int nodes;

        @Override Void visitDefault(AstNode node) {
            nodes++;
            return super.visitDefault(node);
        }
    }

    public static void main(String[] args) {
        Grammar grammar = CalcGrammar.create();
        ParseResult result = new Parser(grammar)
                .parse(Utf16Text.fromString("10 / 2 + 1 * (3 - 4) - -5"), ParserOptions.defaults().withTrimReductions(false));
        AstNode root = AstBuilder.build(result.token());
        Counter counter = new Counter();
        root.accept(counter);
        System.out.println("value: " + root.accept(new Evaluator()));
        System.out.println("root: " + root.name() + " rule " + root.rule() + " head " + root.head());
        System.out.println("nodes: " + counter.nodes + " text: " + root.text());

        // tree utilities on the generic parse tree
        Token top = result.token();
        System.out.println("terminals: " + Tree.terminals(top).stream().map(Token::dataText).collect(Collectors.joining(" ")));
        System.out.println("numbers: " + Tree.findAll(top, t -> Tree.symbolName(grammar, t).equals("Number")).stream()
                .map(Token::dataText).collect(Collectors.joining(",")));
        System.out.println("named: " + Tree.childrenNamed(grammar, top, "Add Exp").size() + " "
                + Tree.text(Tree.childNamed(grammar, top, "Mult Exp")));
        int[] depth = {0, 0};
        Tree.visit(top, t -> {
            depth[0]++;
            depth[1] = Math.max(depth[1], depth[0]);
            return true;
        }, t -> depth[0]--);
        System.out.println("depth: " + depth[1]);
        int[] entered = {0};
        Tree.visit(top, t -> {
            entered[0]++;
            return !Tree.symbolName(grammar, t).equals("Value");
        }, null);
        System.out.println("skip-value: " + entered[0]);
        System.out.println("sexp: " + Tree.toSexp(grammar, top));
        Token small = new Parser(grammar)
                .parse(Utf16Text.fromString("(1 + 2) * 3"), ParserOptions.defaults().withTrimReductions(true)).token();
        System.out.println("pretty:");
        System.out.println(Tree.toSexp(grammar, small, true));
    }
}
