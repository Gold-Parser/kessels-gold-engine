// Tree utilities: walking, visiting, searching, text extraction and S-expressions.
//
// An add-on: nothing in the engine core uses it. Every method is iterative, so very deep trees (long
// left-recursive chains) are safe. Identical in design in every language port; see docs/TREE.md.
package com.kessels.gold.engine;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;
import java.util.NoSuchElementException;
import java.util.function.Consumer;
import java.util.function.Predicate;

/** Static helpers over parse trees. */
public final class Tree {
    private Tree() { }

    /** Every token of the tree, parents before children, children in order (pre-order). */
    public static Iterable<Token> walk(Token root) {
        return () -> new Iterator<>() {
            private final ArrayDeque<Token> stack = new ArrayDeque<>(List.of(root));

            @Override public boolean hasNext() { return !stack.isEmpty(); }

            @Override public Token next() {
                if (stack.isEmpty()) {
                    throw new NoSuchElementException();
                }
                Token token = stack.pop();
                List<Token> children = token.children();
                for (int i = children.size() - 1; i >= 0; i--) {
                    stack.push(children.get(i));
                }
                return token;
            }
        };
    }

    /**
     * Depth-first visit with callbacks. {@code enter} runs before the children; returning false skips them
     * ({@code leave} still runs). {@code leave} runs after the children. Either may be null.
     */
    public static void visit(Token root, Predicate<Token> enter, Consumer<Token> leave) {
        record Frame(Token token, boolean leaving) { }
        ArrayDeque<Frame> stack = new ArrayDeque<>();
        stack.push(new Frame(root, false));
        while (!stack.isEmpty()) {
            Frame frame = stack.pop();
            Token token = frame.token();
            if (frame.leaving()) {
                if (leave != null) {
                    leave.accept(token);
                }
                continue;
            }
            boolean descend = enter == null || enter.test(token);
            stack.push(new Frame(token, true));
            if (descend) {
                List<Token> children = token.children();
                for (int i = children.size() - 1; i >= 0; i--) {
                    stack.push(new Frame(children.get(i), false));
                }
            }
        }
    }

    /** The terminals of the tree in source order. */
    public static List<Token> terminals(Token root) {
        List<Token> found = new ArrayList<>();
        for (Token token : walk(root)) {
            if (!token.isReduction()) {
                found.add(token);
            }
        }
        return found;
    }

    /** The texts of all terminals concatenated (no separators). */
    public static String text(Token root) {
        StringBuilder out = new StringBuilder();
        for (Token token : walk(root)) {
            if (!token.isReduction() && token.data() != null) {
                out.append(token.data());
            }
        }
        return out.toString();
    }

    /** Name of the token's symbol (for a reduction: the rule's nonterminal). */
    public static String symbolName(Grammar grammar, Token token) {
        return grammar.nameOf(token.symbol());
    }

    /** All tokens (pre-order) for which the predicate is true. */
    public static List<Token> findAll(Token root, Predicate<Token> predicate) {
        List<Token> found = new ArrayList<>();
        for (Token token : walk(root)) {
            if (predicate.test(token)) {
                found.add(token);
            }
        }
        return found;
    }

    /** The first token (pre-order) for which the predicate is true, else null. */
    public static Token findFirst(Token root, Predicate<Token> predicate) {
        for (Token token : walk(root)) {
            if (predicate.test(token)) {
                return token;
            }
        }
        return null;
    }

    /** The direct children whose symbol is called {@code name}. */
    public static List<Token> childrenNamed(Grammar grammar, Token token, String name) {
        List<Token> found = new ArrayList<>();
        for (Token child : token.children()) {
            if (symbolName(grammar, child).equals(name)) {
                found.add(child);
            }
        }
        return found;
    }

    /** The first direct child whose symbol is called {@code name}, else null. */
    public static Token childNamed(Grammar grammar, Token token, String name) {
        for (Token child : token.children()) {
            if (symbolName(grammar, child).equals(name)) {
                return child;
            }
        }
        return null;
    }

    /** {@link #toSexp(Grammar, Token, boolean)} on one line. */
    public static String toSexp(Grammar grammar, Token root) {
        return toSexp(grammar, root, false);
    }

    /**
     * The tree as an S-expression. A reduction is {@code (Name child ...)} with spaces in the name written as
     * {@code _}; a terminal is its text. Text is written bare when it is non-empty and made of the characters
     * {@code !}..{@code ~} except {@code ( ) " ; \}; otherwise it is double-quoted with {@code \"}, {@code \\},
     * {@code \n}, {@code \r} and {@code \t} escapes.
     *
     * <p>{@code pretty} puts every child of a reduction that has a reduction child on its own line, indented two
     * spaces per level; a reduction whose children are all terminals stays on one line.
     */
    public static String toSexp(Grammar grammar, Token root, boolean pretty) {
        StringBuilder out = new StringBuilder();
        ArrayDeque<SexpFrame> stack = new ArrayDeque<>();
        if (root.isReduction()) {
            open(grammar, out, stack, root, 0, false, pretty);
        } else {
            out.append(atom(textOf(root)));
        }
        while (!stack.isEmpty()) {
            SexpFrame frame = stack.peek();
            Token token = frame.token;
            if (frame.next >= token.children().size()) {
                out.append(')');
                stack.pop();
                continue;
            }
            Token child = token.children().get(frame.next++);
            if (child.isReduction()) {
                if (!frame.block) {
                    out.append(' ');
                }
                open(grammar, out, stack, child, frame.indent + 1, frame.block, pretty);
            } else if (frame.block) {
                out.append('\n').append("  ".repeat(frame.indent + 1)).append(atom(textOf(child)));
            } else {
                out.append(' ').append(atom(textOf(child)));
            }
        }
        return out.toString();
    }

    /** An open reduction: next child index, indent, and whether its children go on their own lines. */
    private static final class SexpFrame {
        final Token token;
        final int indent;
        final boolean block;
        int next;

        SexpFrame(Token token, int indent, boolean block) {
            this.token = token;
            this.indent = indent;
            this.block = block;
        }
    }

    private static void open(Grammar grammar, StringBuilder out, ArrayDeque<SexpFrame> stack, Token token, int indent,
                             boolean newline, boolean pretty) {
        boolean block = false;
        if (pretty) {
            for (Token child : token.children()) {
                if (child.isReduction()) {
                    block = true;
                    break;
                }
            }
        }
        if (newline) {
            out.append('\n').append("  ".repeat(indent));
        }
        out.append('(').append(atom(symbolName(grammar, token).replace(' ', '_')));
        stack.push(new SexpFrame(token, indent, block));
    }

    private static String textOf(Token token) {
        return token.data() == null ? "" : token.data().toString();
    }

    /** {@code value} as an S-expression atom: bare when safe, otherwise quoted and escaped (see toSexp). */
    public static String atom(String value) {
        boolean bare = !value.isEmpty();
        for (int i = 0; bare && i < value.length(); i++) {
            char c = value.charAt(i);
            bare = c >= '!' && c <= '~' && "()\";\\".indexOf(c) < 0;
        }
        if (bare) {
            return value;
        }
        return "\"" + value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\r", "\\r")
                .replace("\t", "\\t") + "\"";
    }
}
