# frozen_string_literal: true

# Tokenizer-only and full-parse throughput. Usage: bench.rb FILE [rounds]
require 'gold_engine'
require 'Calc_grammar'

rounds = (ARGV[1] || 3).to_i
text = GoldEngine::Utf16Text.from_file(ARGV[0])
grammar = CalcGrammar.create
mb = text.length / 1e6
parser = GoldEngine::Parser.new(grammar, trim_reductions: true)
source = defined?(GoldEngine::FlatTables) ? GoldEngine::FlatTables.new(grammar) : grammar
clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
best_lex = best_parse = Float::INFINITY
tokens = 0
rounds.times do
  t = clock.call
  tk = GoldEngine::DfaTokenizer.new(source, text)
  count = 0
  count += 1 until tk.next_token[0].zero?
  tokens = count
  best_lex = [best_lex, clock.call - t].min

  t = clock.call
  result = parser.parse(text)
  raise 'parse failed' unless result.accepted?

  best_parse = [best_parse, clock.call - t].min
end
puts format('input %.1f MB, %d tokens | tokenize %.3f s (%.2f MB/s) | parse %.3f s (%.2f MB/s)',
            mb, tokens, best_lex, mb / best_lex, best_parse, mb / best_parse)
