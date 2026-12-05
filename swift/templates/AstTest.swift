// Evaluates a Calc expression through the generated typed AST (run by run_test.sh).
import GoldEngine

final class Evaluator: AstVisitor<Int> {
    init() { super.init(defaultResult: 0) }

    override func visit_Ast_AddExp_AddExp_Plus_MultExp(_ n: Ast_AddExp_AddExp_Plus_MultExp) -> Int { n.children[0].accept(self) + n.children[2].accept(self) }
    override func visit_Ast_AddExp_AddExp_Minus_MultExp(_ n: Ast_AddExp_AddExp_Minus_MultExp) -> Int { n.children[0].accept(self) - n.children[2].accept(self) }
    override func visit_Ast_AddExp_MultExp(_ n: Ast_AddExp_MultExp) -> Int { n.children[0].accept(self) }
    override func visit_Ast_MultExp_MultExp_Times_NegateExp(_ n: Ast_MultExp_MultExp_Times_NegateExp) -> Int { n.children[0].accept(self) * n.children[2].accept(self) }
    override func visit_Ast_MultExp_MultExp_Div_NegateExp(_ n: Ast_MultExp_MultExp_Div_NegateExp) -> Int { n.children[0].accept(self) / n.children[2].accept(self) }
    override func visit_Ast_MultExp_NegateExp(_ n: Ast_MultExp_NegateExp) -> Int { n.children[0].accept(self) }
    override func visit_Ast_NegateExp_Minus_Value(_ n: Ast_NegateExp_Minus_Value) -> Int { -n.children[1].accept(self) }
    override func visit_Ast_NegateExp_Value(_ n: Ast_NegateExp_Value) -> Int { n.children[0].accept(self) }
    override func visit_Ast_Value_Number(_ n: Ast_Value_Number) -> Int { Int(n.children[0].text)! }
    override func visit_Ast_Value_Lparen_AddExp_Rparen(_ n: Ast_Value_Lparen_AddExp_Rparen) -> Int { n.children[1].accept(self) }
}

final class Counter: AstVisitor<Void> {
    var nodes = 0

    init() { super.init(defaultResult: ()) }

    override func visitDefault(_ node: AstNode) {
        nodes += 1
        super.visitDefault(node)
    }
}

let grammar = CalcGrammar.create()
let result = try! Parser(grammar).parseString("10 / 2 + 1 * (3 - 4) - -5", options: ParserOptions())
let root = AstBuilder.build(result.token!)
let counter = Counter()
root.accept(counter)
print("value: \(root.accept(Evaluator()))")
print("root: \(root.name) rule \(root.rule) head \(root.head)")
print("nodes: \(counter.nodes) text: \(root.text)")

// tree utilities on the generic parse tree
let top = result.token!
print("terminals: \(Tree.terminals(top).map { $0.dataText ?? "" }.joined(separator: " "))")
print("numbers: \(Tree.findAll(top) { Tree.symbolName(grammar, $0) == "Number" }.map { $0.dataText ?? "" }.joined(separator: ","))")
print("named: \(Tree.childrenNamed(grammar, top, "Add Exp").count) \(Tree.text(Tree.childNamed(grammar, top, "Mult Exp")!))")
var depth = 0
var maxDepth = 0
Tree.visit(top, enter: { _ in
    depth += 1
    maxDepth = max(maxDepth, depth)
    return true
}, leave: { _ in depth -= 1 })
print("depth: \(maxDepth)")
var entered = 0
Tree.visit(top, enter: { t in
    entered += 1
    return Tree.symbolName(grammar, t) != "Value"
})
print("skip-value: \(entered)")
print("sexp: \(Tree.toSexp(grammar, top))")
let small = try! Parser(grammar).parseString("(1 + 2) * 3", options: ParserOptions(trimReductions: true)).token!
print("pretty:")
print(Tree.toSexp(grammar, small, pretty: true))
