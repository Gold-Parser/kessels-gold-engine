# frozen_string_literal: true

# Evaluates a Calc expression through the generated typed AST (run by run_test.sh).
require 'gold_engine'
require_relative 'Calc_grammar'
require_relative 'Calc_ast'

class Evaluator < CalcAst::Visitor
  def visit_Ast_AddExp_AddExp_Plus_MultExp(n) = n.children[0].accept(self) + n.children[2].accept(self)
  def visit_Ast_AddExp_AddExp_Minus_MultExp(n) = n.children[0].accept(self) - n.children[2].accept(self)
  def visit_Ast_AddExp_MultExp(n) = n.children[0].accept(self)
  def visit_Ast_MultExp_MultExp_Times_NegateExp(n) = n.children[0].accept(self) * n.children[2].accept(self)
  def visit_Ast_MultExp_MultExp_Div_NegateExp(n) = n.children[0].accept(self) / n.children[2].accept(self)
  def visit_Ast_MultExp_NegateExp(n) = n.children[0].accept(self)
  def visit_Ast_NegateExp_Minus_Value(n) = -n.children[1].accept(self)
  def visit_Ast_NegateExp_Value(n) = n.children[0].accept(self)
  def visit_Ast_Value_Number(n) = n.children[0].text.to_i
  def visit_Ast_Value_Lparen_AddExp_Rparen(n) = n.children[1].accept(self)
end

class Counter < CalcAst::Visitor
  attr_reader :nodes

  def initialize
    super
    @nodes = 0
  end

  def visit_default(node)
    @nodes += 1
    super
  end
end

parser = GoldEngine::Parser.new(CalcGrammar.create)
result = parser.parse(GoldEngine::Utf16Text.from_string('10 / 2 + 1 * (3 - 4) - -5'))
root = CalcAst.build(result.token)
counter = Counter.new
root.accept(counter)
puts "value: #{root.accept(Evaluator.new)}"
puts "root: #{root.name} rule #{root.rule} head #{root.head}"
puts "nodes: #{counter.nodes} text: #{root.text}"

# tree utilities on the generic parse tree
require 'gold_engine/tree'
tree = GoldEngine::Tree
grammar = CalcGrammar.create
top = result.token
puts "terminals: #{tree.terminals(top).map(&:data_text).join(' ')}"
puts "numbers: #{tree.find_all(top) { |t| tree.symbol_name(grammar, t) == 'Number' }.map(&:data_text).join(',')}"
puts "named: #{tree.children_named(grammar, top, 'Add Exp').size} #{tree.text(tree.child_named(grammar, top, 'Mult Exp'))}"
depth = 0
max_depth = 0
tree.visit(top, enter: ->(_t) { depth += 1; max_depth = [max_depth, depth].max; true }, leave: ->(_t) { depth -= 1 })
puts "depth: #{max_depth}"
entered = 0
tree.visit(top, enter: ->(t) { entered += 1; tree.symbol_name(grammar, t) != 'Value' })
puts "skip-value: #{entered}"
puts "sexp: #{tree.to_sexp(grammar, top)}"
small = GoldEngine::Parser.new(grammar, trim_reductions: true).parse(GoldEngine::Utf16Text.from_string('(1 + 2) * 3')).token
puts 'pretty:'
puts tree.to_sexp(grammar, small, pretty: true)
