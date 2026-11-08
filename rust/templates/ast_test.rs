// Evaluates a Calc expression through the generated typed AST (run by run_test.sh).
#![allow(non_snake_case)]
use gold_engine::{tree, ParseOptions, Parser, Utf16Text};

mod Calc_ast;
mod Calc_grammar;
use Calc_ast::*;

struct Evaluator;

impl AstVisitor for Evaluator {
    type Output = i64;

    fn visit_Ast_AddExp_AddExp_Plus_MultExp(&mut self, n: &Ast_AddExp_AddExp_Plus_MultExp) -> i64 { self.visit(&n.children[0]) + self.visit(&n.children[2]) }
    fn visit_Ast_AddExp_AddExp_Minus_MultExp(&mut self, n: &Ast_AddExp_AddExp_Minus_MultExp) -> i64 { self.visit(&n.children[0]) - self.visit(&n.children[2]) }
    fn visit_Ast_AddExp_MultExp(&mut self, n: &Ast_AddExp_MultExp) -> i64 { self.visit(&n.children[0]) }
    fn visit_Ast_MultExp_MultExp_Times_NegateExp(&mut self, n: &Ast_MultExp_MultExp_Times_NegateExp) -> i64 { self.visit(&n.children[0]) * self.visit(&n.children[2]) }
    fn visit_Ast_MultExp_MultExp_Div_NegateExp(&mut self, n: &Ast_MultExp_MultExp_Div_NegateExp) -> i64 { self.visit(&n.children[0]) / self.visit(&n.children[2]) }
    fn visit_Ast_MultExp_NegateExp(&mut self, n: &Ast_MultExp_NegateExp) -> i64 { self.visit(&n.children[0]) }
    fn visit_Ast_NegateExp_Minus_Value(&mut self, n: &Ast_NegateExp_Minus_Value) -> i64 { -self.visit(&n.children[1]) }
    fn visit_Ast_NegateExp_Value(&mut self, n: &Ast_NegateExp_Value) -> i64 { self.visit(&n.children[0]) }
    fn visit_Ast_Value_Number(&mut self, n: &Ast_Value_Number) -> i64 { n.children[0].text().parse().unwrap() }
    fn visit_Ast_Value_Lparen_AddExp_Rparen(&mut self, n: &Ast_Value_Lparen_AddExp_Rparen) -> i64 { self.visit(&n.children[1]) }
}

struct Counter {
    nodes: usize,
}

impl AstVisitor for Counter {
    type Output = ();

    fn visit(&mut self, node: &Node) {
        self.nodes += 1;
        node.accept(self)
    }
}

fn main() {
    let grammar = Calc_grammar::create();
    let text = Utf16Text::from_str("10 / 2 + 1 * (3 - 4) - -5");
    let parsed = Parser::new(&grammar).parse(&text, ParseOptions::default().with_trim_reductions(false));
    let top = parsed.token.as_ref().expect("accepted");
    let root = build_ast(top);
    let mut counter = Counter { nodes: 0 };
    counter.visit(&root);
    println!("value: {}", Evaluator.visit(&root));
    println!("root: {} rule {} head {}", root.name(), root.rule().unwrap(), root.head().unwrap());
    println!("nodes: {} text: {}", counter.nodes, root.text());

    // tree utilities on the generic parse tree
    let texts: Vec<String> = tree::terminals(top).map(|t| t.data_text().unwrap()).collect();
    println!("terminals: {}", texts.join(" "));
    let numbers: Vec<String> = tree::find_all(top, |t| tree::symbol_name(&grammar, t) == "Number").iter().map(|t| t.data_text().unwrap()).collect();
    println!("numbers: {}", numbers.join(","));
    println!("named: {} {}", tree::children_named(&grammar, top, "Add Exp").len(), tree::text(tree::child_named(&grammar, top, "Mult Exp").unwrap()));
    let (depth, max_depth) = (std::cell::Cell::new(0usize), std::cell::Cell::new(0usize));
    tree::visit(
        top,
        |_| {
            depth.set(depth.get() + 1);
            max_depth.set(max_depth.get().max(depth.get()));
            true
        },
        |_| depth.set(depth.get() - 1),
    );
    println!("depth: {}", max_depth.get());
    let mut entered = 0;
    tree::visit(top, |t| { entered += 1; tree::symbol_name(&grammar, t) != "Value" }, |_| {});
    println!("skip-value: {entered}");
    println!("sexp: {}", tree::to_sexp(&grammar, top, false));
    let small_text = Utf16Text::from_str("(1 + 2) * 3");
    let small = Parser::new(&grammar).parse(&small_text, ParseOptions::default().with_trim_reductions(true));
    println!("pretty:");
    println!("{}", tree::to_sexp(&grammar, small.token.as_ref().unwrap(), true));
}
