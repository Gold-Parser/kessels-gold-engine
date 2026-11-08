# frozen_string_literal: true

# Sample: parse strings and a file with the "Sum" grammar.
# Run from the ruby/ folder:  ruby sample/sample.rb
# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
require 'tempfile'
require_relative '../lib/gold_engine'
require_relative '../lib/gold_engine/tree'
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

def span(token)
  "#{token.line}:#{token.column}-#{token.end_line}:#{token.end_column} @#{token.offset}..#{token.end_offset}"
end

def lex_line(status, token)
  text = token.data ? " '#{token.data_text}'" : ''
  "#{status.to_s.split('_').map(&:capitalize).join} #{GRAMMAR.symbols[token.symbol].name}#{text} #{span(token)}"
end

def eof?(lexer, token)
  lexer.status == :ok && GRAMMAR.symbols[token.symbol].kind == SymbolKind::EOF
end

def lex_whole(source)
  lexer = Lexer.new(GRAMMAR, Utf16Text.from_string(source))
  lines = []
  loop do
    token = lexer.next
    lines << lex_line(lexer.status, token)
    return lines if eof?(lexer, token)
  end
end

def lex_chunked(source, size)
  lexer = Lexer.streaming(GRAMMAR)
  lines = []
  drain = lambda do
    loop do
      token = lexer.next
      return if lexer.status == :need_more

      lines << lex_line(lexer.status, token)
      return if eof?(lexer, token)
    end
  end
  source.chars.each_slice(size) do |piece|
    lexer.feed(piece.join)
    drain.call
  end
  lexer.finish
  drain.call
  lines
end

def dump_spans(token, depth = 0)
  text = token.reduction? ? '' : " '#{token.data_text}'"
  lines = ["#{'  ' * depth}#{GRAMMAR.symbols[token.symbol].name}#{text} #{span(token)}"]
  token.children.each { |child| lines.concat(dump_spans(child, depth + 1)) }
  lines
end

mixed = "40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4"
puts '== N: lexer-only token list with positions =='
puts lex_whole(mixed)
puts

puts '== O: chunked lexing equals whole-text lexing =='
[mixed, '1 $ 2', '1 + /* never closed', "7 // tail\r\n+ 8"].each_with_index do |source, index|
  whole = lex_whole(source)
  same = (1..source.length).all? { |size| lex_chunked(source, size) == whole }
  puts "input #{index + 1}: #{whole.size} tokens, chunk sizes 1..#{source.length} #{same ? 'identical' : 'DIFFER'}"
  whole.reject { |line| line.start_with?('Ok ') }.each { |line| puts "  problem: #{line}" }
end
puts

puts '== P: parse tree spans =='
puts dump_spans(trimmed.parse_string("1 +\n 22 + 3").token)
puts

def tree_cases(parser)
  root = parser.parse_string("1 +\n 22 + 3").token
  name = ->(t) { GoldEngine::Tree.symbol_name(GRAMMAR, t) }
  tree = GoldEngine::Tree
  puts '== Q: tree utilities =='
  puts "sexp: #{tree.to_sexp(GRAMMAR, root)}"
  puts 'pretty:'
  puts tree.to_sexp(GRAMMAR, root, pretty: true)
  puts "text: #{tree.text(root)}"
  puts "terminals: #{tree.terminals(root).map(&:data_text).join(' | ')}"
  puts "walk: #{tree.walk(root).map(&name).join(' ')}"
  puts "find_all Number: #{tree.find_all(root) { |t| name.(t) == 'Number' }.map(&:data_text).join(' ')}"
  puts "find_first +: #{span(tree.find_first(root) { |t| name.(t) == '+' })}"
  puts "find_first Nope: #{tree.find_first(root) { |t| name.(t) == 'Nope' } ? 'found' : '(none)'}"
  puts "child_named Expr: #{tree.to_sexp(GRAMMAR, tree.child_named(GRAMMAR, root, 'Expr'))}"
  puts "children_named +: #{tree.children_named(GRAMMAR, root, '+').size}"
  puts "child_named Nope: #{tree.child_named(GRAMMAR, root, 'Nope') ? 'found' : '(none)'}"
  events = []
  tree.visit(root, enter: ->(t) { events << ">#{name.(t)}"; name.(t) != 'Expr' }, leave: ->(t) { events << "<#{name.(t)}" })
  puts "visit (skip Expr children): #{events.join(' ')}"
  puts "quoting: #{[%(a "b"\\), '', 'x;y', "tab\there"].map { |v| tree.atom(v) }.join(' ')}"
  deep = parser.parse_string('1' + ' + 1' * 20_000).token
  puts "deep: #{tree.walk(deep).count} tokens, #{tree.terminals(deep).count} terminals, " \
       "sexp #{tree.to_sexp(GRAMMAR, deep).length} chars, text #{tree.text(deep).length} chars"
  puts
end

tree_cases(trimmed)
