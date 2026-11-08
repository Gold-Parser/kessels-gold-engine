// Evaluates a Calc expression through the generated typed AST (run by run_test.sh).
import { Parser, Utf16Text } from 'kessels-gold-engine';
import * as tree from 'kessels-gold-engine/tree';
import {
  AstNode, AstVisitor, buildAst,
  type Ast_AddExp_AddExp_Minus_MultExp, type Ast_AddExp_AddExp_Plus_MultExp, type Ast_AddExp_MultExp,
  type Ast_MultExp_MultExp_Div_NegateExp, type Ast_MultExp_MultExp_Times_NegateExp, type Ast_MultExp_NegateExp,
  type Ast_NegateExp_Minus_Value, type Ast_NegateExp_Value, type Ast_Value_Lparen_AddExp_Rparen, type Ast_Value_Number,
} from './CalcAst.js';
import { createCalcGrammar } from './CalcGrammar.js';

class Evaluator extends AstVisitor<number> {
  override visit_Ast_AddExp_AddExp_Plus_MultExp(n: Ast_AddExp_AddExp_Plus_MultExp): number { return n.children[0]!.accept(this) + n.children[2]!.accept(this); }
  override visit_Ast_AddExp_AddExp_Minus_MultExp(n: Ast_AddExp_AddExp_Minus_MultExp): number { return n.children[0]!.accept(this) - n.children[2]!.accept(this); }
  override visit_Ast_AddExp_MultExp(n: Ast_AddExp_MultExp): number { return n.children[0]!.accept(this); }
  override visit_Ast_MultExp_MultExp_Times_NegateExp(n: Ast_MultExp_MultExp_Times_NegateExp): number { return n.children[0]!.accept(this) * n.children[2]!.accept(this); }
  override visit_Ast_MultExp_MultExp_Div_NegateExp(n: Ast_MultExp_MultExp_Div_NegateExp): number { return Math.trunc(n.children[0]!.accept(this) / n.children[2]!.accept(this)); }
  override visit_Ast_MultExp_NegateExp(n: Ast_MultExp_NegateExp): number { return n.children[0]!.accept(this); }
  override visit_Ast_NegateExp_Minus_Value(n: Ast_NegateExp_Minus_Value): number { return -n.children[1]!.accept(this); }
  override visit_Ast_NegateExp_Value(n: Ast_NegateExp_Value): number { return n.children[0]!.accept(this); }
  override visit_Ast_Value_Number(n: Ast_Value_Number): number { return Number.parseInt(n.children[0]!.text, 10); }
  override visit_Ast_Value_Lparen_AddExp_Rparen(n: Ast_Value_Lparen_AddExp_Rparen): number { return n.children[1]!.accept(this); }
}

class Counter extends AstVisitor {
  nodes = 0;
  override visit_default(node: AstNode): void {
    this.nodes++;
    super.visit_default(node);
  }
}

const grammar = createCalcGrammar();
const result = new Parser(grammar, { trimReductions: false }).parse(Utf16Text.fromString('10 / 2 + 1 * (3 - 4) - -5'));
const root = buildAst(result.token!);
const counter = new Counter();
root.accept(counter);
console.log(`value: ${root.accept(new Evaluator())}`);
console.log(`root: ${root.name} rule ${root.rule} head ${root.head}`);
console.log(`nodes: ${counter.nodes} text: ${root.text}`);

// tree utilities on the generic parse tree
const top = result.token!;
console.log(`terminals: ${[...tree.terminals(top)].map((t) => t.dataText).join(' ')}`);
console.log(`numbers: ${tree.findAll(top, (t) => tree.symbolName(grammar, t) === 'Number').map((t) => t.dataText).join(',')}`);
console.log(`named: ${tree.childrenNamed(grammar, top, 'Add Exp').length} ${tree.text(tree.childNamed(grammar, top, 'Mult Exp')!)}`);
let depth = 0;
let maxDepth = 0;
tree.visit(top, { enter: () => { depth++; maxDepth = Math.max(maxDepth, depth); return true; }, leave: () => { depth--; } });
console.log(`depth: ${maxDepth}`);
let entered = 0;
tree.visit(top, { enter: (t) => { entered++; return tree.symbolName(grammar, t) !== 'Value'; } });
console.log(`skip-value: ${entered}`);
console.log(`sexp: ${tree.toSexp(grammar, top)}`);
const small = new Parser(grammar, { trimReductions: true }).parse(Utf16Text.fromString('(1 + 2) * 3')).token!;
console.log('pretty:');
console.log(tree.toSexp(grammar, small, { pretty: true }));
