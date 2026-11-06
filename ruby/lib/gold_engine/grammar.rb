# frozen_string_literal: true

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # Sorted set of UTF-16 code units (replaces FindChar).
  class CharSet
    LINEAR_SEARCH_LIMIT = 11 # fewer entries than this: linear scan

    # Builds a set from the UTF-16 code units of a String.
    def self.from_string(characters)
      new(characters.encode('UTF-16LE').unpack('v*'))
    end

    def initialize(units)
      @units = units.sort.uniq.freeze
      @linear = @units.size < LINEAR_SEARCH_LIMIT
    end

    def size
      @units.size
    end

    def contain?(unit)
      return @units.include?(unit) if @linear

      !@units.bsearch { |candidate| unit <=> candidate }.nil?
    end
  end

  # NOTE: named GrammarSymbol to avoid shadowing ::Symbol inside the module.
  GrammarSymbol = Data.define(:kind, :name)
  DfaEdge = Data.define(:target_state, :character_set)
  DfaState = Data.define(:accept_symbol, :edges) do
    def initialize(accept_symbol:, edges: [].freeze) = super
  end
  Rule = Data.define(:head, :symbols, :description)
  LalrAction = Data.define(:entry, :kind, :target)
  LalrState = Data.define(:actions)
  Grammar = Data.define(:case_sensitive, :initial_symbol, :initial_dfa_state,
                        :initial_lalr_state, :symbols, :rules, :dfa_states, :lalr_states)
end
