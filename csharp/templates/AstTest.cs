// Evaluates a Calc expression through the generated typed AST (run by run_test.sh).
using Kessels.Gold.Engine;

internal sealed class Evaluator : AstVisitor<int>
{
    public override int Visit_Ast_AddExp_AddExp_Plus_MultExp(Ast_AddExp_AddExp_Plus_MultExp n) => n.Children[0].Accept(this) + n.Children[2].Accept(this);
    public override int Visit_Ast_AddExp_AddExp_Minus_MultExp(Ast_AddExp_AddExp_Minus_MultExp n) => n.Children[0].Accept(this) - n.Children[2].Accept(this);
    public override int Visit_Ast_AddExp_MultExp(Ast_AddExp_MultExp n) => n.Children[0].Accept(this);
    public override int Visit_Ast_MultExp_MultExp_Times_NegateExp(Ast_MultExp_MultExp_Times_NegateExp n) => n.Children[0].Accept(this) * n.Children[2].Accept(this);
    public override int Visit_Ast_MultExp_MultExp_Div_NegateExp(Ast_MultExp_MultExp_Div_NegateExp n) => n.Children[0].Accept(this) / n.Children[2].Accept(this);
    public override int Visit_Ast_MultExp_NegateExp(Ast_MultExp_NegateExp n) => n.Children[0].Accept(this);
    public override int Visit_Ast_NegateExp_Minus_Value(Ast_NegateExp_Minus_Value n) => -n.Children[1].Accept(this);
    public override int Visit_Ast_NegateExp_Value(Ast_NegateExp_Value n) => n.Children[0].Accept(this);
    public override int Visit_Ast_Value_Number(Ast_Value_Number n) => int.Parse(n.Children[0].Text);
    public override int Visit_Ast_Value_Lparen_AddExp_Rparen(Ast_Value_Lparen_AddExp_Rparen n) => n.Children[1].Accept(this);
}

internal sealed class Counter : AstVisitor<object?>
{
    public int Nodes;

    public override object? VisitDefault(AstNode node)
    {
        Nodes++;
        return base.VisitDefault(node);
    }
}

internal static class AstTest
{
    private static int Main()
    {
        Grammar grammar = CalcGrammar.Create();
        ParseResult result = new Parser(grammar).Parse(Utf16Text.FromString("10 / 2 + 1 * (3 - 4) - -5"), new ParserOptions(false));
        AstNode root = AstBuilder.Build(result.Token!);
        var counter = new Counter();
        root.Accept(counter);
        Console.WriteLine($"value: {root.Accept(new Evaluator())}");
        Console.WriteLine($"root: {root.Name} rule {root.Rule} head {root.Head}");
        Console.WriteLine($"nodes: {counter.Nodes} text: {root.Text}");

        // tree utilities on the generic parse tree
        Token top = result.Token!;
        Console.WriteLine($"terminals: {string.Join(' ', Tree.Terminals(top).Select(t => t.DataText()))}");
        Console.WriteLine($"numbers: {string.Join(',', Tree.FindAll(top, t => Tree.SymbolName(grammar, t) == "Number").Select(t => t.DataText()))}");
        Console.WriteLine($"named: {Tree.ChildrenNamed(grammar, top, "Add Exp").Count} {Tree.Text(Tree.ChildNamed(grammar, top, "Mult Exp")!)}");
        int depth = 0, maxDepth = 0;
        Tree.Visit(top, _ => { depth++; maxDepth = Math.Max(maxDepth, depth); return true; }, _ => depth--);
        Console.WriteLine($"depth: {maxDepth}");
        int entered = 0;
        Tree.Visit(top, t => { entered++; return Tree.SymbolName(grammar, t) != "Value"; });
        Console.WriteLine($"skip-value: {entered}");
        Console.WriteLine($"sexp: {Tree.ToSexp(grammar, top)}");
        Token small = new Parser(grammar).Parse(Utf16Text.FromString("(1 + 2) * 3"), new ParserOptions(true)).Token!;
        Console.WriteLine("pretty:");
        Console.WriteLine(Tree.ToSexp(grammar, small, pretty: true));
        return 0;
    }
}
