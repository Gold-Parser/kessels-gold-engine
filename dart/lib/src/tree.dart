// Tree utilities: walking, visiting, searching, text extraction and S-expressions.
//
// An add-on: nothing in the engine core uses it. Every method is iterative, so very deep trees (long
// left-recursive chains) are safe. Identical in design in every language port; see docs/TREE.md.
import 'grammar.dart';
import 'token.dart';

/// Static helpers over parse trees.
abstract final class Tree {
  /// Every token of the tree, parents before children, children in order (pre-order).
  static Iterable<Token> walk(Token root) sync* {
    final stack = <Token>[root];
    while (stack.isNotEmpty) {
      final token = stack.removeLast();
      yield token;
      for (var i = token.children.length - 1; i >= 0; i--) {
        stack.add(token.children[i]);
      }
    }
  }

  /// Depth-first visit with callbacks. [enter] runs before the children; returning false skips them ([leave] still
  /// runs). [leave] runs after the children. Either may be null.
  static void visit(Token root, {bool Function(Token)? enter, void Function(Token)? leave}) {
    final stack = <(Token, bool)>[(root, false)];
    while (stack.isNotEmpty) {
      final (token, leaving) = stack.removeLast();
      if (leaving) {
        leave?.call(token);
        continue;
      }
      final descend = enter == null || enter(token);
      stack.add((token, true));
      if (descend) {
        for (var i = token.children.length - 1; i >= 0; i--) {
          stack.add((token.children[i], false));
        }
      }
    }
  }

  /// The terminals of the tree in source order.
  static Iterable<Token> terminals(Token root) => walk(root).where((token) => !token.isReduction);

  /// The texts of all terminals concatenated (no separators).
  static String text(Token root) {
    final sb = StringBuffer();
    for (final token in terminals(root)) {
      sb.write(token.data ?? '');
    }
    return sb.toString();
  }

  /// Name of the token's symbol (for a reduction: the rule's nonterminal).
  static String symbolName(Grammar grammar, Token token) => grammar.nameOf(token.symbol);

  /// All tokens (pre-order) for which the predicate is true.
  static List<Token> findAll(Token root, bool Function(Token) predicate) => walk(root).where(predicate).toList();

  /// The first token (pre-order) for which the predicate is true, else null.
  static Token? findFirst(Token root, bool Function(Token) predicate) {
    for (final token in walk(root)) {
      if (predicate(token)) {
        return token;
      }
    }
    return null;
  }

  /// The direct children whose symbol is called [name].
  static List<Token> childrenNamed(Grammar grammar, Token token, String name) =>
      token.children.where((child) => symbolName(grammar, child) == name).toList();

  /// The first direct child whose symbol is called [name], else null.
  static Token? childNamed(Grammar grammar, Token token, String name) {
    for (final child in token.children) {
      if (symbolName(grammar, child) == name) {
        return child;
      }
    }
    return null;
  }

  /// The tree as an S-expression. A reduction is `(Name child ...)` with spaces in the name written as `_`; a terminal is
  /// its text. Text is written bare when it is non-empty and made of the characters `!`..`~` except `( ) " ; \`;
  /// otherwise it is double-quoted with `\"`, `\\`, `\n`, `\r` and `\t` escapes.
  /// [pretty] puts every child of a reduction that has a reduction child on its own line, indented two spaces per
  /// level; a reduction whose children are all terminals stays on one line.
  static String toSexp(Grammar grammar, Token root, {bool pretty = false}) {
    final sb = StringBuffer();
    final stack = <_Frame>[];

    void open(Token token, int indent, bool newline) {
      final block = pretty && token.children.any((child) => child.isReduction);
      if (newline) {
        sb.write('\n${' ' * (indent * 2)}');
      }
      sb.write('(');
      sb.write(atom(symbolName(grammar, token).replaceAll(' ', '_')));
      stack.add(_Frame(token, indent, block));
    }

    if (root.isReduction) {
      open(root, 0, false);
    } else {
      sb.write(atom(root.data ?? ''));
    }
    while (stack.isNotEmpty) {
      final frame = stack.last;
      if (frame.next >= frame.token.children.length) {
        sb.write(')');
        stack.removeLast();
        continue;
      }
      final child = frame.token.children[frame.next++];
      if (child.isReduction) {
        if (!frame.block) {
          sb.write(' ');
        }
        open(child, frame.indent + 1, frame.block);
      } else if (frame.block) {
        sb.write('\n${' ' * ((frame.indent + 1) * 2)}${atom(child.data ?? '')}');
      } else {
        sb.write(' ${atom(child.data ?? '')}');
      }
    }
    return sb.toString();
  }

  /// [value] as an S-expression atom: bare when safe, otherwise quoted and escaped.
  static String atom(String value) {
    var bare = value.isNotEmpty;
    for (final c in value.codeUnits) {
      // ( ) " ; \
      if (c < 33 || c > 126 || c == 40 || c == 41 || c == 34 || c == 59 || c == 92) {
        bare = false;
        break;
      }
    }
    if (bare) {
      return value;
    }
    return '"${value.replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('\n', '\\n').replaceAll('\r', '\\r').replaceAll('\t', '\\t')}"';
  }
}

/// An open reduction: next child index, indent, and whether its children go on their own lines.
final class _Frame {
  _Frame(this.token, this.indent, this.block);

  final Token token;
  final int indent;
  final bool block;
  int next = 0;
}
