# frozen_string_literal: true

require 'set'

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # Result of a parse. +token+ is the root on accept, otherwise the offending
  # token (may be nil). +lalr_state+ is only meaningful for SYNTAX_ERROR (else -1).
  # +lalr_stack+ (SYNTAX_ERROR only) is the LALR state stack, bottom to top, before the failing token
  # caused any reduction; see Diagnostics.exact_expected_symbols.
  # +text+ keeps the input alive for the zero-copy token slices.
  #
  # Error recovery (+sync_tokens+): +errors+ lists every error found, in input order, each as a ParseResult of its
  # own (so Diagnostics.format_error works on it); status/token describe the first error. +tree+ is the parse tree
  # when the input was parsed to the end (also after recovered errors), otherwise nil. +truncated+ is true when
  # parsing stopped because +max_errors+ was reached. Without recovery +errors+ is empty and +tree+ is nil.
  ParseResult = Data.define(:status, :token, :lalr_state, :text, :lalr_stack, :errors, :tree, :truncated) do
    def initialize(status:, token:, lalr_state:, text:, lalr_stack: [].freeze, errors: [].freeze, tree: nil,
                   truncated: false)
      super
    end

    def accepted?
      status == ParseStatus::ACCEPT
    end
  end

  # Parser driver (Parse of the C engine). Reusable between calls.
  class Parser
    # +sync_tokens+: names of terminals to resynchronize on after a syntax error (empty = stop at the first error);
    # an unknown name or a nonterminal raises ArgumentError. +max_errors+: with recovery, stop after this many errors.
    def initialize(grammar, trim_reductions: false, trace: nil, sync_tokens: [], max_errors: 100)
      @grammar = grammar
      @tables = FlatTables.new(grammar)
      @trim = trim_reductions
      @trace = trace
      @max_errors = max_errors
      by_name = {}
      grammar.symbols.each_with_index { |s, i| by_name[s.name] = i if s.kind == SymbolKind::TERMINAL }
      unknown = sync_tokens.reject { |name| by_name.key?(name) }
      raise ArgumentError, "unknown synchronizing token(s): #{unknown.join(', ')}" unless unknown.empty?

      @sync = sync_tokens.map { |name| by_name[name] }.to_set
    end

    def parse_string(source)
      parse(Utf16Text.from_string(source))
    end

    def parse_file(path)
      parse(Utf16Text.from_file(path))
    end

    def parse(text)
      return result(ParseStatus::ACCEPT, nil, text) if text.length.zero?

      symbols = @grammar.symbols
      lexer = Lexer.new(@tables, text, trace: @trace)
      machine = LalrMachine.new(@tables, trim_reductions: @trim, trace: @trace)
      failures = { lexical_error: ParseStatus::LEXICAL_ERROR, token_error: ParseStatus::TOKEN_ERROR,
                   comment_error: ParseStatus::COMMENT_ERROR }
      sync = @sync
      recover = !sync.empty?
      errors = []
      skipping = false # after a syntax error: dropping tokens until a synchronizing token
      token = nil

      loop do
        if token.nil?
          token = lexer.next
          unless lexer.status == :ok
            failure = result(failures.fetch(lexer.status), token, text)
            token = nil
            if !recover || lexer.status == :token_error
              return failure if errors.empty?

              errors << failure
              return finish(errors, text, nil, false)
            end
            errors << failure # lexical and comment errors: report, drop the token, go on
            return finish(errors, text, nil, true) if errors.size >= @max_errors

            next
          end
        end

        symbol = token.symbol
        data = token.data
        at_end = symbols[symbol].kind == SymbolKind::EOF

        if skipping
          # Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts.
          if (!sync.include?(symbol) && !at_end) || !resync(machine, symbol)
            return finish(errors, text, nil, false) if at_end

            token = nil
            next
          end
          skipping = false
        end

        @trace&.write("Token Read: Lalr=#{machine.state} Symbol=#{symbols[symbol].name}[#{symbol}] " \
                      "Value='#{data ? token.data_text : '(null)'}'")

        case machine.feed(token)
        when :syntax_error
          failure = result(ParseStatus::SYNTAX_ERROR, token, text, machine.state, machine.error_stack)
          return failure unless recover

          errors << failure
          return finish(errors, text, nil, true) if errors.size >= @max_errors

          skipping = true # the offending token is looked at again: it may be the synchronizing token
          next
        when :accept
          root = machine.top_token
          return finish(errors, text, root, false) unless errors.empty?

          return ParseResult.new(status: ParseStatus::ACCEPT, token: root, lalr_state: -1, text: text,
                                 tree: recover ? root : nil)
        end
        token = nil
      end
    end

    private

    def finish(errors, text, tree, truncated)
      first = errors.first
      ParseResult.new(status: first.status, token: first.token, lalr_state: first.lalr_state, text: text,
                      lalr_stack: first.lalr_stack, errors: errors.freeze, tree: tree, truncated: truncated)
    end

    # Cuts the stack at the deepest entry that accepts +symbol+; false if no entry does.
    def resync(machine, symbol)
      height = machine.height
      height -= 1 while height >= 0 && !machine.accepts_at?(height, symbol)
      return false if height.negative?

      machine.truncate(height)
      true
    end

    def result(status, token, text, lalr_state = -1, lalr_stack = [].freeze)
      ParseResult.new(status: status, token: token, lalr_state: lalr_state, text: text, lalr_stack: lalr_stack)
    end
  end
end
