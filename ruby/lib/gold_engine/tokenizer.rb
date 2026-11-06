# frozen_string_literal: true

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # DFA tokenizer (RetrieveToken / ReadString of the C engine).
  class DfaTokenizer
    CR = 13
    LF = 10

    attr_reader :line, :column

    def initialize(grammar, text)
      @states = grammar.dfa_states
      @initial = grammar.initial_dfa_state
      @text = text
      @units = text.units
      @length = text.length
      @pos = 0
      @line = 1
      @column = 1
    end

    # Returns [symbol, data]; EOF is [0, nil].
    def next_token
      return [EOF_SYMBOL, nil] if @pos >= @length

      dfa = @initial
      run = 0
      accept_dfa = -1
      accept_len = 0
      while @pos + run < @length
        state = @states[dfa]
        if state.accept_symbol >= 0
          accept_dfa = dfa
          accept_len = run
        end
        target = find_target(state, @units[@pos + run])
        break if target.nil?

        dfa = target
        run += 1
      end

      accept_symbol = @states[dfa].accept_symbol
      return [accept_symbol, read(run)] if accept_symbol >= 0
      return [@states[accept_dfa].accept_symbol, read(accept_len)] if accept_dfa >= 0

      [ERROR_SYMBOL, read(1)]
    end

    # Skips to the end of the current line, including its line break.
    def skip_line_comment
      pos = @pos
      pos += 1 while pos < @length && @units[pos] != CR && @units[pos] != LF
      pos += 1 if pos < @length && @units[pos] == CR
      pos += 1 if pos < @length && @units[pos] == LF
      @pos = pos
      @line += 1
      @column = 1
    end

    private

    def find_target(state, unit)
      state.edges.each do |edge|
        return edge.target_state if edge.character_set.contain?(unit)
      end
      nil
    end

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
