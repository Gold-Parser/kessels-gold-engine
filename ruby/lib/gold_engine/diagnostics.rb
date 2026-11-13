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

    Position = Struct.new(:offset, :line, :column)
    Range = Struct.new(:start, :end)
    Found = Struct.new(:symbol, :text)
    # Structured error: +range+ and +found+ are nil without a token, +label+ too; +expected+ holds terminal names
    # (EOF is "EOF") and is empty unless the error is a syntax error.
    # +hints+ are suggestions such as "did you mean" (see did_you_mean); +replacement+ would replace the range.
    Hint = Struct.new(:kind, :message, :replacement)
    Diagnostic = Struct.new(:severity, :code, :message, :label, :source, :range, :found, :expected, :hints)
    MAX_SUGGEST_UNITS = 64

    # ASCII lower case, so that every language port compares the same way.
    def fold(unit)
      unit.between?(65, 90) ? unit + 32 : unit
    end

    # ASCII letters, digits and _, not starting with a digit.
    def word_like?(units)
      !units.empty? && !units[0].between?(48, 57) &&
        units.all? { |u| u.between?(65, 90) || u.between?(97, 122) || u.between?(48, 57) || u == 95 }
    end

    # Optimal-string-alignment (Damerau-Levenshtein) distance of two unit arrays, ASCII case-insensitive:
    # insertions, deletions, substitutions and swaps of two neighbouring units each cost 1.
    def edit_distance(left, right)
      a = left.map { |u| fold(u) }
      b = right.map { |u| fold(u) }
      previous2 = []
      previous = (0..b.size).to_a
      (1..a.size).each do |i|
        row = [i] + [0] * b.size
        (1..b.size).each do |j|
          cost = a[i - 1] == b[j - 1] ? 0 : 1
          row[j] = [previous[j] + 1, row[j - 1] + 1, previous[j - 1] + cost].min
          row[j] = [row[j], previous2[j - 2] + 1].min if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]
        end
        previous2 = previous
        previous = row
      end
      previous[b.size]
    end

    # Does the grammar's DFA read exactly +units+ as one token of +symbol+? True for a keyword spelled as its
    # terminal's name, false for a class such as Number whose name is not text it matches.
    def lexes_as?(grammar, symbol, units)
      state = grammar.initial_dfa_state
      units.each do |unit|
        edge = grammar.dfa_states[state].edges.find { |e| e.character_set.contain?(unit) }
        return false if edge.nil?

        state = edge.target_state
      end
      grammar.dfa_states[state].accept_symbol == symbol
    end

    # The expected keyword closest to a misspelled word, or nil. Candidates are the expected terminals whose name is a
    # word that the grammar's own DFA reads back as that terminal (so then, not Number); the found text must be a word
    # of 2 to 64 units that is not itself a keyword spelled correctly. The distance must not exceed
    # max(1, max(found length, candidate length) / 3); the nearest wins, the first in index order on a tie.
    def did_you_mean(grammar, found_symbol, found, expected)
      return nil unless found.size.between?(2, MAX_SUGGEST_UNITS) && word_like?(found)
      return nil if grammar.symbols[found_symbol].name.each_char.map(&:ord) == found

      best = nil
      expected.each do |symbol|
        entry = grammar.symbols[symbol]
        next if entry.kind != SymbolKind::TERMINAL || symbol == found_symbol

        units = entry.name.ascii_only? ? entry.name.each_char.map(&:ord) : []
        next if units.size < 2 || !word_like?(units) || !lexes_as?(grammar, symbol, units)

        distance = edit_distance(found, units)
        next if (distance.zero? && units == found) || distance > [1, [found.size, units.size].max / 3].max

        best = [distance, entry.name] if best.nil? || distance < best[0]
      end
      best && Hint.new('did-you-mean', "did you mean `#{best[1]}`?", best[1])
    end

    # Data step of format_error: a Diagnostic for a failed parse, nil when it was accepted. Needs no source text.
    def diagnose(grammar, result, source_name = '<input>')
      status = result.status
      return nil if status == ParseStatus::ACCEPT
      return Diagnostic.new('error', 'memory-error', 'out of memory', nil, source_name, nil, nil, [], []) if status == ParseStatus::MEMORY_ERROR

      token = result.token
      data = token&.data
      shown = data && quote(data)
      message, label, expected = describe(grammar, result, status, shown)
      code = { ParseStatus::SYNTAX_ERROR => 'syntax-error', ParseStatus::LEXICAL_ERROR => 'lexical-error',
               ParseStatus::TOKEN_ERROR => 'tokenizer-error' }.fetch(status, 'comment-error')
      names = expected.map { |s| grammar.symbols[s].name }
      return Diagnostic.new('error', code, message, nil, source_name, nil, nil, names, []) if token.nil?

      where = Range.new(Position.new(token.offset, token.line, token.column),
                        Position.new(token.end_offset, token.end_line, token.end_column))
      text = data && units_to_s(data.each.to_a)
      hint = status == ParseStatus::SYNTAX_ERROR && data ? did_you_mean(grammar, token.symbol, data.each.to_a, expected) : nil
      Diagnostic.new('error', code, message, label, source_name, where,
                     Found.new(grammar.symbols[token.symbol].name, text), names, hint ? [hint] : [])
    end

    # Every error of a parse: the recovered errors in input order, or the single error, or [] when accepted.
    def diagnose_all(grammar, result, source_name = '<input>')
      results = result.errors.empty? ? [result] : result.errors
      results.map { |r| diagnose(grammar, r, source_name) }.compact
    end

    # Render step: the compiler-style message of a diagnostic; +text+ is the parsed Utf16Text.
    def render_text(diagnostic, text)
      head = "#{diagnostic.severity}: #{diagnostic.message}"
      where = diagnostic.range
      return head if where.nil?

      length = where.end.offset - where.start.offset
      lines = [head] + snippet(text, where.start.line, where.start.column, length, diagnostic.label || '', diagnostic.source)
      pad = ' ' * where.start.line.to_s.length
      (lines + diagnostic.hints.map { |hint| "#{pad} = help: #{hint.message}" }).join("\n")
    end

    # Multi-line message for a failed parse, nil when the parse was accepted: render_text(diagnose(...), text).
    def format_error(grammar, result, text, source_name = '<input>')
      diagnostic = diagnose(grammar, result, source_name)
      diagnostic && render_text(diagnostic, text)
    end

    def units_to_s(units)
      units.pack('v*').force_encoding(Encoding::UTF_16LE).encode(Encoding::UTF_8, invalid: :replace, undef: :replace, replace: "\uFFFD")
    end

    # ---- JSON and LSP: one writer, so the output is byte-identical in every language ----
    ESCAPES = { '"' => '\\"', '\\' => '\\\\', "\b" => '\\b', "\t" => '\\t', "\n" => '\\n', "\f" => '\\f', "\r" => '\\r' }.freeze

    def escape(text)
      body = text.gsub(/["\\\x00-\x1f]/) { |c| ESCAPES[c] || format('\\u%04x', c.ord) }
      "\"#{body}\""
    end

    # Values: nil, Integer, String, Array, Hash (insertion-ordered).
    def dump(value, pretty, level = 0)
      case value
      when nil then 'null'
      when Integer then value.to_s
      when String then escape(value)
      else
        hash = value.is_a?(Hash)
        return hash ? '{}' : '[]' if value.empty?

        items = if hash then value.map { |k, v| "#{escape(k.to_s)}:#{pretty ? ' ' : ''}#{dump(v, pretty, level + 1)}" }
                else value.map { |v| dump(v, pretty, level + 1) }
                end
        open, close = hash ? %w[{ }] : %w[[ ]]
        return "#{open}#{items.join(',')}#{close}" unless pretty

        inner = '  ' * (level + 1)
        "#{open}\n#{items.map { |i| inner + i }.join(",\n")}\n#{'  ' * level}#{close}"
      end
    end

    def position_hash(pos)
      { offset: pos.offset, line: pos.line, column: pos.column }
    end

    def found_hash(found)
      found && { symbol: found.symbol, text: found.text }
    end

    def hints_array(d)
      d.hints.map { |h| { kind: h.kind, message: h.message, replacement: h.replacement } }
    end

    def json_object(d)
      where = d.range && { start: position_hash(d.range.start), end: position_hash(d.range.end) }
      { severity: d.severity, code: d.code, message: d.message, label: d.label, source: d.source,
        range: where, found: found_hash(d.found), expected: d.expected.to_a, hints: hints_array(d) }
    end

    def lsp_object(d, tool)
      if d.range.nil?
        start = finish = { line: 0, character: 0 }
      else
        start = { line: d.range.start.line - 1, character: d.range.start.column - 1 }
        finish = { line: d.range.end.line - 1, character: d.range.end.column - 1 }
      end
      { range: { start: start, end: finish }, severity: 1, code: d.code, source: tool, message: d.message,
        data: { file: d.source, label: d.label, found: found_hash(d.found), expected: d.expected.to_a, hints: hints_array(d) } }
    end

    def render_json(diagnostic, pretty = false)
      dump(json_object(diagnostic), pretty)
    end

    def render_json_list(diagnostics, pretty = false)
      dump(diagnostics.map { |d| json_object(d) }, pretty)
    end

    def render_lsp(diagnostic, pretty = false, tool = 'kessels-gold')
      dump(lsp_object(diagnostic, tool), pretty)
    end

    def render_lsp_list(diagnostics, pretty = false, tool = 'kessels-gold')
      dump(diagnostics.map { |d| lsp_object(d, tool) }, pretty)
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
        [message, label, expected]
      when ParseStatus::LEXICAL_ERROR then ["unexpected character #{shown || 'end of input'}", 'not recognised', []]
      when ParseStatus::TOKEN_ERROR then ["invalid token #{shown || 'end of input'}", 'invalid token', []]
      else ['unterminated comment', 'comment starts here', []]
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
