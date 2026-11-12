# frozen_string_literal: true

# Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (see run_test.sh).
# The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
require 'gold_engine'
require 'gold_engine/tree'
require_relative 'Stmts_grammar'

include GoldEngine

grammar = StmtsGrammar.create
SYNC = %w[; }].freeze

CASES = [
  ['1 + 2; 3 * 4;', SYNC, 100],
  ['1 + ; 2 * 3;', SYNC, 100],
  ['1 2; 3 + ; 4 * ; 5;', SYNC, 100],
  ['{ 1 + ; 2; } 3;', SYNC, 100],
  ['1 + 2; $ 3; 4 @ 5;', SYNC, 100],
  ['(1 +; 2; 3;', SYNC, 100],
  ['4; (1 + ; 5;', SYNC, 100],
  ['1 + 2', SYNC, 100],
  ['1; 2 + 3', SYNC, 100],
  ["1 +\n;\n2 * ;\n3;", SYNC, 100],
  ['1 2; 3 + ; 4 * ; 5;', SYNC, 2],
  ['1 + ; 2;', [], 100]
].freeze

CASES.each_with_index do |(source, sync, limit), index|
  parser = Parser.new(grammar, trim_reductions: true, sync_tokens: sync, max_errors: limit)
  text = Utf16Text.from_string(source)
  result = parser.parse(text)
  label = if limit != 100 then 'max_errors=2'
          elsif sync.empty? then 'no recovery'
          else 'sync ; }'
          end
  puts "== #{index + 1}: #{source.gsub("\n", '\\n')}  [#{label}] =="
  puts "status: #{ParseStatus.name_of(result.status)}"
  puts "errors: #{result.errors.size}"
  puts "truncated: #{result.truncated ? 'true' : 'false'}"
  puts "tree: #{result.tree ? Tree.to_sexp(grammar, result.tree) : '(none)'}"
  message = Diagnostics.format_errors(grammar, result, text, 'input.txt')
  if message
    puts "diagnostics:\n#{message}"
    errors = Diagnostics.diagnose_all(grammar, result, 'input.txt')
    puts "json:\n#{Diagnostics.render_json_list(errors)}"
    puts "lsp:\n#{Diagnostics.render_lsp_list(errors)}"
  end
  puts
end

begin
  Parser.new(grammar, sync_tokens: ['nope'])
  puts 'unknown sync token: accepted (wrong)'
rescue ArgumentError
  puts 'unknown sync token: rejected'
end
