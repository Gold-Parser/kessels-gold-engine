# frozen_string_literal: true

# Ruby port of the Kessels engine for GOLD (table driven DFA tokenizer + LALR parser).
# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
require_relative 'gold_engine/enums'
require_relative 'gold_engine/grammar'
require_relative 'gold_engine/text'
require_relative 'gold_engine/token'
require_relative 'gold_engine/flat_tables'
require_relative 'gold_engine/trace'
require_relative 'gold_engine/tokenizer'
require_relative 'gold_engine/lalr_machine'
require_relative 'gold_engine/lexer'
require_relative 'gold_engine/parser'
require_relative 'gold_engine/diagnostics'
