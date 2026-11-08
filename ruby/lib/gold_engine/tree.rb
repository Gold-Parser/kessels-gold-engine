# frozen_string_literal: true

# Tree utilities: walking, visiting, searching, text extraction and S-expressions.
#
# An add-on: nothing in the engine core requires it (require 'gold_engine/tree').
# Every method is iterative, so very deep trees (long left-recursive chains) are safe.
# Identical in design in every language port; see docs/TREE.md.
module GoldEngine
  module Tree
    UNSAFE = ['(', ')', '"', ';', '\\'].freeze

    module_function

    # Every token of the tree, parents before children, children in order (pre-order).
    # Returns an Enumerator without a block.
    def walk(root)
      return enum_for(:walk, root) unless block_given?

      stack = [root]
      until stack.empty?
        token = stack.pop
        yield token
        token.children.reverse_each { |child| stack << child }
      end
    end

    # Depth-first visit with callbacks. enter.call(token) runs before the children; returning false skips them
    # (leave still runs). leave.call(token) runs after the children. Either callback may be nil.
    def visit(root, enter: nil, leave: nil)
      stack = [[root, false]]
      until stack.empty?
        token, leaving = stack.pop
        if leaving
          leave&.call(token)
          next
        end
        descend = enter.nil? || enter.call(token) != false
        stack << [token, true]
        token.children.reverse_each { |child| stack << [child, false] } if descend
      end
    end

    # The terminals of the tree in source order (Enumerator without a block).
    def terminals(root, &block)
      return enum_for(:terminals, root) unless block

      walk(root) { |token| block.call(token) unless token.reduction? }
    end

    # The texts of all terminals concatenated (no separators).
    def text(root)
      terminals(root).map { |token| token.data_text || '' }.join
    end

    # Name of the token's symbol (for a reduction: the rule's nonterminal).
    def symbol_name(grammar, token)
      grammar.symbols[token.symbol].name
    end

    # All tokens (pre-order) for which the block is true.
    def find_all(root, &predicate)
      walk(root).select(&predicate)
    end

    # The first token (pre-order) for which the block is true, else nil.
    def find_first(root, &predicate)
      walk(root).find(&predicate)
    end

    # The direct children whose symbol is called +name+.
    def children_named(grammar, token, name)
      token.children.select { |child| symbol_name(grammar, child) == name }
    end

    # The first direct child whose symbol is called +name+, else nil.
    def child_named(grammar, token, name)
      token.children.find { |child| symbol_name(grammar, child) == name }
    end

    # The tree as an S-expression. A reduction is "(Name child ...)" with spaces in the name written as "_";
    # a terminal is its text. Text is written bare when it is non-empty and made of the characters "!".."~"
    # except ( ) " ; \ ; otherwise it is double-quoted with \", \\, \n, \r and \t escapes.
    #
    # pretty: true puts every child of a reduction that has a reduction child on its own line, indented two
    # spaces per level; a reduction whose children are all terminals stays on one line.
    def to_sexp(grammar, root, pretty: false)
      out = +''
      stack = [] # frame: [token, next child index, indent, block]
      open_reduction = lambda do |token, indent, newline|
        block = pretty && token.children.any?(&:reduction?)
        out << "\n" << ('  ' * indent) if newline
        out << '(' << atom(symbol_name(grammar, token).tr(' ', '_'))
        stack << [token, 0, indent, block]
      end

      if root.reduction?
        open_reduction.call(root, 0, false)
      else
        out << atom(root.data_text || '')
      end
      until stack.empty?
        frame = stack.last
        token, index, indent, block = frame
        if index >= token.children.size
          out << ')'
          stack.pop
          next
        end
        frame[1] += 1
        child = token.children[index]
        if child.reduction?
          out << ' ' unless block
          open_reduction.call(child, indent + 1, block)
        elsif block
          out << "\n" << ('  ' * (indent + 1)) << atom(child.data_text || '')
        else
          out << ' ' << atom(child.data_text || '')
        end
      end
      out
    end

    # +value+ as an S-expression atom: bare when safe, otherwise quoted and escaped (see to_sexp).
    def atom(value)
      return value if !value.empty? && value.each_char.all? { |c| c >= '!' && c <= '~' && !UNSAFE.include?(c) }

      escaped = value.gsub('\\') { '\\\\' }.gsub('"') { '\\"' }.gsub("\n") { '\\n' }.gsub("\r") { '\\r' }.gsub("\t") { '\\t' }
      "\"#{escaped}\""
    end
  end
end
