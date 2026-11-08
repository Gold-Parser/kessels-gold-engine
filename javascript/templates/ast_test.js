// Evaluates a Calc expression through the generated typed AST (run by run_test.sh).
import { Parser, Utf16Text } from 'kessels-gold-engine';
import * as tree from 'kessels-gold-engine/tree';
import { AstVisitor, buildAst } from './CalcAst.js';
import { createCalcGrammar } from './CalcGrammar.js';

class Evaluator extends AstVisitor {
  visit_Ast_AddExp_AddExp_Plus_MultExp(n) { return n.children[0].accept(this) + n.children[2].accept(this); }
  visit_Ast_AddExp_AddExp_Minus_MultExp(n) { return n.children[0].accept(this) - n.children[2].accept(this); }
  visit_Ast_AddExp_MultExp(n) { return n.children[0].accept(this); }
  visit_Ast_MultExp_MultExp_Times_NegateExp(n) { return n.children[0].accept(this) * n.children[2].accept(this); }
  visit_Ast_MultExp_MultExp_Div_NegateExp(n) { return Math.trunc(n.children[0].accept(this) / n.children[2].accept(this)); }
  visit_Ast_MultExp_NegateExp(n) { return n.children[0].accept(this); }
  visit_Ast_NegateExp_Minus_Value(n) { return -n.children[1].accept(this); }
  visit_Ast_NegateExp_Value(n) { return n.children[0].accept(this); }
  visit_Ast_Value_Number(n) { return Number.parseInt(n.children[0].text, 10); }
  visit_Ast_Value_Lparen_AddExp_Rparen(n) { return n.children[1].accept(this); }
}

class Counter extends AstVisitor {
  nodes = 0;
  visit_default(node) {
    this.nodes++;
    return super.visit_default(node);
  }
}

const grammar = createCalcGrammar();
const result = new Parser(grammar, { trimReductions: false }).parse(Utf16Text.fromString('10 / 2 + 1 * (3 - 4) - -5'));
const root = buildAst(result.token);
const counter = new Counter();
root.accept(counter);
console.log(`value: ${root.accept(new Evaluator())}`);
console.log(`root: ${root.name} rule ${root.rule} head ${root.head}`);
console.log(`nodes: ${counter.nodes} text: ${root.text}`);

// tree utilities on the generic parse tree
const top = result.token;
console.log(`terminals: ${[...tree.terminals(top)].map((t) => t.dataText).join(' ')}`);
console.log(`numbers: ${tree.findAll(top, (t) => tree.symbolName(grammar, t) === 'Number').map((t) => t.dataText).join(',')}`);
console.log(`named: ${tree.childrenNamed(grammar, top, 'Add Exp').length} ${tree.text(tree.childNamed(grammar, top, 'Mult Exp'))}`);
let depth = 0;
let maxDepth = 0;
tree.visit(top, { enter: () => { depth++; maxDepth = Math.max(maxDepth, depth); return true; }, leave: () => { depth--; } });
console.log(`depth: ${maxDepth}`);
let entered = 0;
tree.visit(top, { enter: (t) => { entered++; return tree.symbolName(grammar, t) !== 'Value'; } });
console.log(`skip-value: ${entered}`);
console.log(`sexp: ${tree.toSexp(grammar, top)}`);
const small = new Parser(grammar, { trimReductions: true }).parse(Utf16Text.fromString('(1 + 2) * 3')).token;
console.log('pretty:');
console.log(tree.toSexp(grammar, small, { pretty: true }));
