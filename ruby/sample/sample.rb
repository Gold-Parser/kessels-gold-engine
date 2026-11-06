# frozen_string_literal: true

# Sample: parse strings and a file with the "Sum" grammar.
# Run from the ruby/ folder:  ruby sample/sample.rb
# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
require 'tempfile'
require_relative '../lib/gold_engine'
require_relative 'sum_grammar'

include GoldEngine

GRAMMAR = SumGrammar.build

# Renders the parse tree, two spaces per level.
def dump(token, depth = 0)
  name = GRAMMAR.symbols[token.symbol].name
  pad = '  ' * depth
  place = "@#{token.line}:#{token.column}"
  return ["#{pad}#{name} '#{token.data_text}' #{place}"] unless token.reduction?

  rule = GRAMMAR.rules[token.reduction_rule]
  lines = ["#{pad}#{name} [rule #{token.reduction_rule}: #{rule.description}] #{place}"]
  token.children.each { |child| lines.concat(dump(child, depth + 1)) }
  lines
end

def report(result)
  puts "status: #{ParseStatus.name_of(result.status)}"
  puts "lalr state: #{result.lalr_state}" if result.status == ParseStatus::SYNTAX_ERROR
  if result.accepted?
    puts(result.token ? dump(result.token).join("\n") : '(no tokens)')
  elsif result.token
    puts "token: '#{result.token.data_text}' @#{result.token.line}:#{result.token.column}"
  end
  puts
end

def run_case(title, parser, source)
  puts "== #{title} =="
  report(parser.parse_string(source))
end

plain = Parser.new(GRAMMAR)
trimmed = Parser.new(GRAMMAR, trim_reductions: true)
traced = Parser.new(GRAMMAR, trim_reductions: true, trace: ConsoleTrace.new)

block = "1 + 2 /* block */ + 3 // trailing\n"
run_case('A: string, trim=off', plain, block)
run_case('B: string, trim=on', trimmed, block)

puts '== C: file with CRLF, trim=on =='
Tempfile.create(['sample', '.txt'], binmode: true) do |file|
  file.write("40 +\r\n  2\r\n".encode(Encoding::UTF_8))
  file.flush
  report(trimmed.parse_file(file.path))
end

run_case('D: syntax error', plain, '1 + + 2')
run_case('E: lexical error', plain, '1 $ 2')
run_case('F: unterminated comment', plain, '1 + /* never closed')
run_case('G: empty input', plain, '')
run_case('H: unicode whitespace', plain, "1 +　2")
run_case('I: trace, trim=on', traced, '1 + 2')
run_case('J: syntax error at first token', plain, '+ 1')
run_case('K: nested comments', trimmed, '1 /* a /* b */ c */ + 2')
run_case('L: line comment at EOF', trimmed, '1 + 2 // no newline')
run_case('M: lone CR and CRLF line breaks', trimmed, "1\r+\r\n2")
