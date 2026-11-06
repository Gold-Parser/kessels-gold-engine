# frozen_string_literal: true

# Hand-built tables of the sample "Sum" grammar (see docs/DESIGN.md section 8).
# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
require_relative '../lib/gold_engine'

module SumGrammar
  include GoldEngine

  def self.build
    digits = CharSet.from_string('0123456789')
    plus = CharSet.from_string('+')
    slash = CharSet.from_string('/')
    star = CharSet.from_string('*')
    white = CharSet.from_string("\t\n\v\f\r      　")

    symbols = [
      GrammarSymbol.new(SymbolKind::EOF, 'EOF'), GrammarSymbol.new(SymbolKind::ERROR, 'Error'),
      GrammarSymbol.new(SymbolKind::WHITE_SPACE, 'Whitespace'),
      GrammarSymbol.new(SymbolKind::COMMENT_LINE, '//'),
      GrammarSymbol.new(SymbolKind::COMMENT_START, '/*'),
      GrammarSymbol.new(SymbolKind::COMMENT_END, '*/'),
      GrammarSymbol.new(SymbolKind::TERMINAL, 'Number'), GrammarSymbol.new(SymbolKind::TERMINAL, '+'),
      GrammarSymbol.new(SymbolKind::NON_TERMINAL, 'Expr'),
      GrammarSymbol.new(SymbolKind::NON_TERMINAL, 'Program')
    ]
    dfa_states = [
      DfaState.new(-1, [DfaEdge.new(1, digits), DfaEdge.new(2, plus), DfaEdge.new(3, white),
                        DfaEdge.new(4, slash), DfaEdge.new(7, star)]),
      DfaState.new(6, [DfaEdge.new(1, digits)]),
      DfaState.new(7),
      DfaState.new(2, [DfaEdge.new(3, white)]),
      DfaState.new(-1, [DfaEdge.new(5, slash), DfaEdge.new(6, star)]),
      DfaState.new(3),
      DfaState.new(4),
      DfaState.new(-1, [DfaEdge.new(8, slash)]),
      DfaState.new(5)
    ]
    rules = [
      Rule.new(9, [8], '<Program> ::= <Expr>'),
      Rule.new(8, [8, 7, 6], '<Expr> ::= <Expr> + Number'),
      Rule.new(8, [6], '<Expr> ::= Number')
    ]
    shift = ActionKind::SHIFT
    reduce = ActionKind::REDUCE
    goto = ActionKind::GOTO
    accept = ActionKind::ACCEPT
    lalr_states = [
      LalrState.new([LalrAction.new(6, shift, 1), LalrAction.new(8, goto, 2), LalrAction.new(9, goto, 3)]),
      LalrState.new([LalrAction.new(0, reduce, 2), LalrAction.new(7, reduce, 2)]),
      LalrState.new([LalrAction.new(0, reduce, 0), LalrAction.new(7, shift, 4)]),
      LalrState.new([LalrAction.new(0, accept, 0)]),
      LalrState.new([LalrAction.new(6, shift, 5)]),
      LalrState.new([LalrAction.new(0, reduce, 1), LalrAction.new(7, reduce, 1)])
    ]
    Grammar.new(true, 9, 0, 0, symbols, rules, dfa_states, lalr_states)
  end
end
