# frozen_string_literal: true

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # Result of a parse. +token+ is the root on accept, otherwise the offending
  # token (may be nil). +lalr_state+ is only meaningful for SYNTAX_ERROR (else -1).
  # +lalr_stack+ (SYNTAX_ERROR only) is the LALR state stack, bottom to top, before the failing token
  # caused any reduction; see Diagnostics.exact_expected_symbols.
  # +text+ keeps the input alive for the zero-copy token slices.
  ParseResult = Data.define(:status, :token, :lalr_state, :text, :lalr_stack) do
    def initialize(status:, token:, lalr_state:, text:, lalr_stack: [].freeze)
      super
    end

    def accepted?
      status == ParseStatus::ACCEPT
    end
  end

  # Parser driver (Parse of the C engine). Reusable between calls.
  class Parser
    def initialize(grammar, trim_reductions: false, trace: nil)
      @grammar = grammar
      @tables = FlatTables.new(grammar)
      @trim = trim_reductions
      @trace = trace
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

      loop do
        token = lexer.next
        return result(failures.fetch(lexer.status), token, text) unless lexer.status == :ok

        symbol = token.symbol
        data = token.data
        @trace&.write("Token Read: Lalr=#{machine.state} Symbol=#{symbols[symbol].name}[#{symbol}] " \
                      "Value='#{data ? token.data_text : '(null)'}'")

        case machine.feed(token)
        when :syntax_error then return result(ParseStatus::SYNTAX_ERROR, token, text, machine.state, machine.error_stack)
        when :accept then return result(ParseStatus::ACCEPT, machine.top_token, text)
        end
      end
    end

    private

    def result(status, token, text, lalr_state = -1, lalr_stack = [].freeze)
      ParseResult.new(status: status, token: token, lalr_state: lalr_state, text: text, lalr_stack: lalr_stack)
    end
  end
end
