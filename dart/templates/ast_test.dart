// Evaluates a Calc expression through the generated typed AST (run by run_test.sh).
import 'dart:math';

import 'package:kessels_gold_engine/kessels_gold_engine.dart';

import 'Calc_ast.dart';
import 'Calc_grammar.dart';

final class Evaluator extends AstVisitor<int> {
  @override
  int visit_Ast_AddExp_AddExp_Plus_MultExp(Ast_AddExp_AddExp_Plus_MultExp n) => n.children[0].accept(this) + n.children[2].accept(this);
  @override
  int visit_Ast_AddExp_AddExp_Minus_MultExp(Ast_AddExp_AddExp_Minus_MultExp n) => n.children[0].accept(this) - n.children[2].accept(this);
  @override
  int visit_Ast_AddExp_MultExp(Ast_AddExp_MultExp n) => n.children[0].accept(this);
  @override
  int visit_Ast_MultExp_MultExp_Times_NegateExp(Ast_MultExp_MultExp_Times_NegateExp n) => n.children[0].accept(this) * n.children[2].accept(this);
  @override
  int visit_Ast_MultExp_MultExp_Div_NegateExp(Ast_MultExp_MultExp_Div_NegateExp n) => n.children[0].accept(this) ~/ n.children[2].accept(this);
  @override
  int visit_Ast_MultExp_NegateExp(Ast_MultExp_NegateExp n) => n.children[0].accept(this);
  @override
  int visit_Ast_NegateExp_Minus_Value(Ast_NegateExp_Minus_Value n) => -n.children[1].accept(this);
  @override
  int visit_Ast_NegateExp_Value(Ast_NegateExp_Value n) => n.children[0].accept(this);
  @override
  int visit_Ast_Value_Number(Ast_Value_Number n) => int.parse(n.children[0].text);
  @override
  int visit_Ast_Value_Lparen_AddExp_Rparen(Ast_Value_Lparen_AddExp_Rparen n) => n.children[1].accept(this);
}

final class Counter extends AstVisitor<Object?> {
  int nodes = 0;

  @override
  Object? visitDefault(AstNode node) {
    nodes++;
    return super.visitDefault(node);
  }
}

void main() {
  final grammar = CalcGrammar.create();
  final result = Parser(grammar).parseString('10 / 2 + 1 * (3 - 4) - -5', const ParserOptions());
  final root = AstBuilder.build(result.token!);
  final counter = Counter();
  root.accept(counter);
  print('value: ${root.accept(Evaluator())}');
  print('root: ${root.name} rule ${root.rule} head ${root.head}');
  print('nodes: ${counter.nodes} text: ${root.text}');

  // tree utilities on the generic parse tree
  final top = result.token!;
  print('terminals: ${Tree.terminals(top).map((t) => t.data).join(' ')}');
  print('numbers: ${Tree.findAll(top, (t) => Tree.symbolName(grammar, t) == 'Number').map((t) => t.data).join(',')}');
  print('named: ${Tree.childrenNamed(grammar, top, 'Add Exp').length} ${Tree.text(Tree.childNamed(grammar, top, 'Mult Exp')!)}');
  var depth = 0;
  var maxDepth = 0;
  Tree.visit(top, enter: (_) {
    depth++;
    maxDepth = max(maxDepth, depth);
    return true;
  }, leave: (_) => depth--);
  print('depth: $maxDepth');
  var entered = 0;
  Tree.visit(top, enter: (t) {
    entered++;
    return Tree.symbolName(grammar, t) != 'Value';
  });
  print('skip-value: $entered');
  print('sexp: ${Tree.toSexp(grammar, top)}');
  final small = Parser(grammar).parseString('(1 + 2) * 3', const ParserOptions(trimReductions: true)).token!;
  print('pretty:');
  print(Tree.toSexp(grammar, small, pretty: true));
}
