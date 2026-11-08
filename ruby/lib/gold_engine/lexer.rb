# frozen_string_literal: true

# Lexer-only and chunked access to the tokenizer (comments and white space handled).
# Added on top of the Kessels engine port; the layout is identical in every language port.
# The parser itself reads its tokens through this class, so both always agree.
module GoldEngine
  # Yields the significant terminals of an input: no tree, no LALR machine.
  #
  # White space and comments (nested block comments and line comments) are skipped exactly like the parser
  # does. Tokens are zero-copy views of the text. After EOF the EOF token is returned again on every call.
  # A lexical error does not stop the lexer; it continues behind the character.
  #
  # #status after #next: :ok (a terminal, or the EOF token once the input is complete), :need_more (chunked
  # input: call #feed or #finish, then #next again), :lexical_error (the token is the unrecognised
  # character), :token_error (the tables produced a non-terminal), :comment_error (end of input inside
  # /* ... */; the token is the innermost "/*").
  class Lexer
    attr_reader :status, :error_token

    def initialize(tables, text, trace: nil)
      tables = FlatTables.new(tables) unless tables.is_a?(FlatTables)
      @tables = tables
      @symbols = tables.grammar.symbols
      @trace = trace
      @tokenizer = DfaTokenizer.new(tables, text)
      @streaming = false
      @comments = []
      @skipping_line = false
      @status = :ok
      @error_token = nil
    end

    # A lexer that receives its input in pieces: #feed chunks, then #finish.
    #
    # A token is only returned when it is certain that more input cannot change it, so the token stream
    # (symbols, text, line, column, offsets) is identical for every way of cutting the input. Tokens are
    # views into the current buffer and stay valid until the next #feed.
    def self.streaming(tables, trace: nil)
      lexer = new(tables, Utf16Text.new([]), trace: trace)
      lexer.send(:start_streaming)
      lexer
    end

    # Appends input (streaming lexers only). Chunks may split tokens, surrogate pairs and CR LF.
    def feed(chunk)
      raise ArgumentError, 'feed() needs a lexer created with Lexer.streaming' unless @streaming

      old = @tokenizer
      raise ArgumentError, 'feed() after finish()' if old.final

      chunk = Utf16Text.from_string(chunk) if chunk.is_a?(String)
      @tokenizer = DfaTokenizer.new(@tables, Utf16Text.new(old.remaining + chunk.units), line: old.line,
                                    column: old.column, offset: old.offset, final: false)
    end

    # Declares the input complete (streaming lexers only).
    def finish
      @tokenizer.final = true if @streaming
    end

    def line
      @tokenizer.line
    end

    def column
      @tokenizer.column
    end

    def offset
      @tokenizer.offset
    end

    # The next significant token, or nil when the status is :need_more.
    def next
      tokenizer = @tokenizer
      loop do
        if @skipping_line
          unless tokenizer.skip_line_comment
            @status = :need_more
            return nil
          end
          @skipping_line = false
        end
        line = tokenizer.line
        column = tokenizer.column
        offset = tokenizer.offset
        symbol, data = tokenizer.next_token
        if symbol == NEED_MORE_SYMBOL
          @status = :need_more
          return nil
        end
        token = Token.new(reduction_rule: -1, symbol: symbol, data: data, line: line, column: column,
                          offset: offset, end_line: tokenizer.line, end_column: tokenizer.column,
                          end_offset: tokenizer.offset)
        kind = @symbols[symbol].kind

        unless @comments.empty?
          case kind
          when SymbolKind::COMMENT_START then @comments << token
          when SymbolKind::COMMENT_END then @comments.pop
          when SymbolKind::EOF
            token = @comments.last
            @comments.clear
            return fail_with(:comment_error, token)
          end
          next
        end

        case kind
        when SymbolKind::COMMENT_START
          @trace&.write('Parse: skipping comment.')
          @comments << token
          next
        when SymbolKind::COMMENT_LINE
          @skipping_line = true
          next
        when SymbolKind::ERROR
          return fail_with(:lexical_error, token)
        when SymbolKind::WHITE_SPACE
          next
        when SymbolKind::NON_TERMINAL
          @trace&.write("Error: tokenizer returned SYMBOLNONTERMINAL '#{token.data_text}'.")
          return fail_with(:token_error, token)
        end
        @status = :ok
        return token
      end
    end

    # Terminals until EOF (not yielded), an error or, when streaming, the end of the fed input. Afterwards
    # #status tells which of those happened; calling #each again continues.
    def each
      return enum_for(:each) unless block_given?

      loop do
        token = self.next
        return if token.nil? || @status != :ok || @symbols[token.symbol].kind == SymbolKind::EOF

        yield token
      end
    end
    include Enumerable

    private

    def start_streaming
      @streaming = true
      @tokenizer = DfaTokenizer.new(@tables, Utf16Text.new([]), final: false)
    end

    def fail_with(status, token)
      @status = status
      @error_token = token
    end
  end
end
