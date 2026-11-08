# frozen_string_literal: true

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # Terminal (reduction_rule == -1) or reduction node of the parse tree.
  #
  # line/column are 1-based and mark the first unit. offset/end_offset are UTF-16 code-unit indexes from the
  # start of the input (end exclusive); end_line/end_column is the position just after the last unit.
  # A reduction spans its first to its last child (an empty reduction sits at the lookahead).
  class Token
    attr_accessor :symbol, :line, :column, :offset, :end_line, :end_column, :end_offset
    attr_reader :reduction_rule, :children, :data

    def initialize(reduction_rule:, symbol:, data:, line:, column:, children: [],
                   offset: 0, end_line: 0, end_column: 0, end_offset: 0)
      @reduction_rule = reduction_rule
      @symbol = symbol
      @data = data # Utf16Slice or nil
      @line = line
      @column = column
      @children = children
      @offset = offset
      @end_line = end_line
      @end_column = end_column
      @end_offset = end_offset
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
