# frozen_string_literal: true

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # Terminal (reduction_rule == -1) or reduction node of the parse tree.
  class Token
    attr_accessor :symbol, :line, :column
    attr_reader :reduction_rule, :children, :data

    def initialize(reduction_rule:, symbol:, data:, line:, column:, children: [])
      @reduction_rule = reduction_rule
      @symbol = symbol
      @data = data # Utf16Slice or nil
      @line = line
      @column = column
      @children = children
    end

    def reduction?
      @reduction_rule >= 0
    end

    # Token text as String (allocates) or nil when there is no data.
    def data_text
      @data&.to_s
    end
  end
end
