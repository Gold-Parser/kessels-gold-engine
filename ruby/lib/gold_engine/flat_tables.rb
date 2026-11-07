# frozen_string_literal: true

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # Flat lookup tables compiled once from a Grammar.
  #
  # DFA: a row of 256 targets per state for code units below 256 (first matching edge wins,
  # -1 = no edge); other units fall back to the edge scan. LALR: a dense state x symbol grid of
  # (target << 3) | kind cells (0 = no action) while it stays within DENSE_LIMIT cells,
  # otherwise the linear action scan.
  class FlatTables
    DENSE_LIMIT = 4_000_000

    attr_reader :grammar, :dfa_ascii, :dfa_accept, :lalr_dense, :symbol_count

    def initialize(grammar)
      @grammar = grammar
      states = grammar.dfa_states
      @dfa_ascii = Array.new(states.size * 256, -1)
      states.each_with_index do |state, index|
        256.times do |unit|
          edge = state.edges.find { |e| e.character_set.contain?(unit) }
          @dfa_ascii[(index * 256) + unit] = edge.target_state if edge
        end
      end
      @dfa_accept = states.map(&:accept_symbol)

      @symbol_count = grammar.symbols.size
      cells = grammar.lalr_states.size * @symbol_count
      @lalr_dense = cells <= DENSE_LIMIT ? build_dense(grammar) : nil
    end

    # Target DFA state for +unit+ or -1.
    def dfa_next(state, unit)
      return @dfa_ascii[(state * 256) + unit] if unit < 256

      edge = @grammar.dfa_states[state].edges.find { |e| e.character_set.contain?(unit) }
      edge ? edge.target_state : -1
    end

    # Encoded action (target << 3) | ActionKind, or 0.
    def lalr_cell(state, symbol)
      return @lalr_dense[(state * @symbol_count) + symbol] if @lalr_dense

      action = @grammar.lalr_states[state].actions.find { |a| a.entry == symbol }
      action ? (action.target << 3) | action.kind : 0
    end

    private

    def build_dense(grammar)
      dense = Array.new(grammar.lalr_states.size * @symbol_count, 0)
      grammar.lalr_states.each_with_index do |state, index|
        base = index * @symbol_count
        state.actions.each do |action|
          slot = base + action.entry
          dense[slot] = (action.target << 3) | action.kind if dense[slot].zero? # first action wins
        end
      end
      dense
    end
  end
end
