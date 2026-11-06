# frozen_string_literal: true

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # Kind of a grammar symbol (SYMBOL* in engine.h).
  module SymbolKind
    NON_TERMINAL = 0
    TERMINAL = 1
    WHITE_SPACE = 2
    EOF = 3
    COMMENT_START = 4
    COMMENT_END = 5
    COMMENT_LINE = 6
    ERROR = 7
  end

  # Kind of an LALR table action (ACTION* in engine.h).
  module ActionKind
    SHIFT = 1
    REDUCE = 2
    GOTO = 3
    ACCEPT = 4
  end

  # Outcome of a parse (PARSE* in engine.h).
  module ParseStatus
    ACCEPT = 0
    LEXICAL_ERROR = 1
    TOKEN_ERROR = 2
    SYNTAX_ERROR = 3
    COMMENT_ERROR = 4
    MEMORY_ERROR = 5 # kept for numeric parity; never produced in Ruby

    NAMES = %w[Accept LexicalError TokenError SyntaxError CommentError MemoryError].freeze

    # CamelCase name of a status value, e.g. "LexicalError".
    def self.name_of(status)
      NAMES.fetch(status)
    end
  end

  # GOLD convention hard-coded by the original engine.
  EOF_SYMBOL = 0
  ERROR_SYMBOL = 1
end
