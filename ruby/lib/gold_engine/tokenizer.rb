# frozen_string_literal: true

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # Returned instead of a symbol when a chunked input must be extended before a token can be decided.
  NEED_MORE_SYMBOL = -2

  # DFA tokenizer (RetrieveToken / ReadString of the C engine).
  class DfaTokenizer
    CR = 13
    LF = 10

    attr_reader :line, :column
    attr_accessor :final

    # +tables+ is a FlatTables (compiled once per grammar) or a plain Grammar (compiled here).
    # +line+, +column+ and +offset+ give the position of the first unit of +text+ (used when a chunked input
    # continues); final: false means more input may follow, so a token that touches the end of +text+ is not
    # decided yet and #next_token returns [NEED_MORE_SYMBOL, nil].
    def initialize(tables, text, line: 1, column: 1, offset: 0, final: true)
      tables = FlatTables.new(tables) unless tables.is_a?(FlatTables)
      @tables = tables
      @accept = tables.dfa_accept
      @ascii = tables.dfa_ascii
      @initial = tables.grammar.initial_dfa_state
      @text = text
      @units = text.units
      @length = text.length
      @pos = 0
      @base = offset
      @final = final
      @line = line
      @column = column
    end

    # Absolute index (UTF-16 units) of the next unit to read.
    def offset
      @base + @pos
    end

    # The units that have not been consumed yet.
    def remaining
      @units[@pos..] || []
    end

    # Returns [symbol, data]; EOF is [0, nil].
    def next_token
      return [@final ? EOF_SYMBOL : NEED_MORE_SYMBOL, nil] if @pos >= @length

      dfa = @initial
      run = 0
      accept_dfa = -1
      accept_len = 0
      while @pos + run < @length
        if @accept[dfa] >= 0
          accept_dfa = dfa
          accept_len = run
        end
        unit = @units[@pos + run]
        target = unit < 256 ? @ascii[(dfa * 256) + unit] : @tables.dfa_next(dfa, unit)
        break if target.negative?

        dfa = target
        run += 1
      end

      return [NEED_MORE_SYMBOL, nil] if !@final && @pos + run >= @length # the match might still grow

      accept_symbol = @accept[dfa]
      return [accept_symbol, read(run)] if accept_symbol >= 0
      return [@accept[accept_dfa], read(accept_len)] if accept_dfa >= 0

      [ERROR_SYMBOL, read(1)]
    end

    # Skips to the end of the current line, including its line break. Returns false when a chunked input
    # ended before the line break (or right after a CR that might be followed by an LF); the units seen so
    # far are consumed and the call is repeated after more input arrived.
    def skip_line_comment
      pos = @pos
      pos += 1 while pos < @length && @units[pos] != CR && @units[pos] != LF
      if !@final && (pos >= @length || (@units[pos] == CR && pos + 1 >= @length))
        @pos = pos
        return false
      end
      pos += 1 if pos < @length && @units[pos] == CR
      pos += 1 if pos < @length && @units[pos] == LF
      @pos = pos
      @line += 1
      @column = 1
      true
    end

    private

    def read(count)
      start = @pos
      count.times do |i|
        unit = @units[start + i]
        if unit == CR
          if start + i + 1 < @length && @units[start + i + 1] != LF
            @line += 1
            @column = 0
          end
        elsif unit == LF
          @line += 1
          @column = 0
        end
        @column += 1
      end
      @pos = start + count
      @text.slice(start, count)
    end
  end
end
