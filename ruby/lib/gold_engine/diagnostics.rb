# frozen_string_literal: true

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).
  # Added on top of the engine port; the layout is identical in every language port.
  module Diagnostics
    CR = 0x0D
    LF = 0x0A
    TAB = 0x09
    MAX_FOUND_UNITS = 40
    MAX_LISTED = 6

    module_function

    # Terminals the LALR state accepts, ascending by index with EOF last.
    def expected_symbols(grammar, lalr_state)
      return [] unless lalr_state.between?(0, grammar.lalr_states.size - 1)

      found = grammar.lalr_states[lalr_state].actions
                     .reject { |action| action.kind == ActionKind::GOTO }
                     .map(&:entry)
                     .select { |s| [SymbolKind::TERMINAL, SymbolKind::EOF].include?(grammar.symbols[s].kind) }
                     .uniq.sort
      eof, terminals = found.partition { |s| grammar.symbols[s].kind == SymbolKind::EOF }
      terminals + eof
    end

    # Terminals that really are acceptable next, ascending by index with EOF last. Each terminal is dry-run on a
    # copy of the state stack as it was before the failing token triggered its reductions, so LALR lookahead
    # merging cannot add or hide entries.
    def exact_expected_symbols(grammar, lalr_stack)
      return [] if lalr_stack.empty? || !lalr_stack.all? { |s| s.between?(0, grammar.lalr_states.size - 1) }

      indexes = grammar.symbols.each_index.to_a
      terminals = indexes.select { |i| grammar.symbols[i].kind == SymbolKind::TERMINAL }
      eof = indexes.select { |i| grammar.symbols[i].kind == SymbolKind::EOF }
      (terminals + eof).select { |s| LalrMachine.accepts?(grammar, lalr_stack, s) }
    end

    # Multi-line message for a failed parse, nil when the parse was accepted.
    def format_error(grammar, result, text, source_name = '<input>')
      status = result.status
      return nil if status == ParseStatus::ACCEPT
      return 'error: out of memory' if status == ParseStatus::MEMORY_ERROR

      token = result.token
      data = token&.data
      shown = data && quote(data)
      message, label = describe(grammar, result, status, shown)
      return "error: #{message}" if token.nil?

      length = data ? data.length : 0
      (["error: #{message}"] + snippet(text, token.line, token.column, length, label, source_name)).join("\n")
    end

    # All errors of a parse with error recovery (+sync_tokens+): one format_error block per error, separated by blank
    # lines, then "N error(s) found" (plus a note when +max_errors+ stopped the parse). Without recovered errors this
    # is format_error of the result, so it is safe to call on any result.
    def format_errors(grammar, result, text, source_name = '<input>')
      return format_error(grammar, result, text, source_name) if result.errors.empty?

      blocks = result.errors.map { |error| format_error(grammar, error, text, source_name) }
      count = blocks.size
      summary = "#{count} error#{'s' if count != 1} found"
      summary += " (stopped after #{count}: too many errors)" if result.truncated
      "#{blocks.join("\n\n")}\n\n#{summary}"
    end

    def describe(grammar, result, status, shown)
      case status
      when ParseStatus::SYNTAX_ERROR
        found = shown || 'end of input'
        expected = if result.lalr_stack.empty? then expected_symbols(grammar, result.lalr_state)
                   else exact_expected_symbols(grammar, result.lalr_stack)
                   end
        names = expected.map { |s| symbol_name(grammar, s) }
        message = names.empty? ? "unexpected #{found}" : "expected #{list(names)}, found #{found}"
        label = if names.size == 1 then "expected #{names[0]} here"
                else shown ? 'unexpected token' : 'unexpected end of input'
                end
        [message, label]
      when ParseStatus::LEXICAL_ERROR then ["unexpected character #{shown || 'end of input'}", 'not recognised']
      when ParseStatus::TOKEN_ERROR then ["invalid token #{shown || 'end of input'}", 'invalid token']
      else ['unterminated comment', 'comment starts here']
      end
    end

    def symbol_name(grammar, symbol)
      entry = grammar.symbols[symbol]
      entry.kind == SymbolKind::EOF ? 'end of input' : "`#{entry.name}`"
    end

    def list(names)
      return names[0] if names.size == 1
      return "#{names[0..-2].join(', ')} or #{names[-1]}" if names.size <= MAX_LISTED

      "one of #{names.first(MAX_LISTED).join(', ')} or #{names.size - MAX_LISTED} more"
    end

    def quote(data)
      body = data.each.first(MAX_FOUND_UNITS).map { |u| u.between?(32, 126) ? u.chr : format('[%04X]', u) }.join
      "`#{body}#{'...' if data.length > MAX_FOUND_UNITS}`"
    end

    # [start, end) of the 1-based line; the end excludes the line break.
    def line_bounds(units, line)
      length = units.size
      start = 0
      current = 1
      index = 0
      while current < line && index < length
        unit = units[index]
        if unit == LF || (unit == CR && index + 1 < length && units[index + 1] != LF)
          current += 1
          start = index + 1
        end
        index += 1
      end
      finish = start
      finish += 1 while finish < length && units[finish] != LF && units[finish] != CR
      [start, finish]
    end

    def width(units, index, start)
      unit = units[index]
      return 4 if unit == TAB
      return 0 if unit.between?(0xDC00, 0xDFFF) && index > start && units[index - 1].between?(0xD800, 0xDBFF)

      1
    end

    def display(units, start, finish)
      shown = units[start...finish].flat_map do |unit|
        if unit == TAB then [0x20] * 4
        elsif unit < 32 || unit == 127 then [0x3F]
        else [unit]
        end
      end
      shown.pack('v*').force_encoding(Encoding::UTF_16LE).encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
    end

    def snippet(text, line, column, length, label, source_name)
      units = text.units
      start, finish = line_bounds(units, line)
      first = (start + column - 1).clamp(start, finish)
      last = (first + length).clamp(first, finish)
      offset = (start...first).sum { |i| width(units, i, start) }
      span = [1, (first...last).sum { |i| width(units, i, start) }].max
      gutter = line.to_s.length
      pad = ' ' * gutter
      numbered = ->(number, row) { "#{number.to_s.rjust(gutter)} |#{row.empty? ? '' : " #{row}"}" }

      lines = ["#{pad}--> #{source_name}:#{line}:#{column}", "#{pad} |"]
      lines << numbered.call(line - 1, display(units, *line_bounds(units, line - 1))) if line > 1
      lines << numbered.call(line, display(units, start, finish))
      lines << "#{pad} | #{' ' * offset}#{'^' * span} #{label}"
      lines
    end
  end
end
