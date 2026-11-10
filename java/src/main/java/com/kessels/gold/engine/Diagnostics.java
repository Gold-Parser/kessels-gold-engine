package com.kessels.gold.engine;

import java.util.ArrayList;
import java.util.List;
import java.util.TreeSet;

/**
 * Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).
 * Added on top of the engine port; the layout is identical in every language port.
 */
public final class Diagnostics {
    private static final char CR = '\r';
    private static final char LF = '\n';
    private static final char TAB = '\t';
    private static final int MAX_FOUND_UNITS = 40;
    private static final int MAX_LISTED = 6;

    private Diagnostics() { }

    /** Terminals the LALR state accepts, ascending by index with EOF last. */
    public static int[] expectedSymbols(Grammar grammar, int lalrState) {
        if (lalrState < 0 || lalrState >= grammar.lalrStates().length) {
            return new int[0];
        }
        TreeSet<Integer> terminals = new TreeSet<>();
        TreeSet<Integer> eof = new TreeSet<>();
        for (LalrAction action : grammar.lalrStates()[lalrState].actions()) {
            if (action.kind() == ActionKind.GOTO) {
                continue;
            }
            SymbolKind kind = grammar.kindOf(action.entry());
            if (kind == SymbolKind.TERMINAL) {
                terminals.add(action.entry());
            } else if (kind == SymbolKind.EOF) {
                eof.add(action.entry());
            }
        }
        return java.util.stream.Stream.concat(terminals.stream(), eof.stream()).mapToInt(Integer::intValue).toArray();
    }

    /**
     * Terminals that really are acceptable next, ascending by index with EOF last. Each terminal is dry-run
     * on a copy of the state stack as it was before the failing token triggered its reductions, so LALR
     * lookahead merging cannot add or hide entries.
     */
    public static int[] exactExpectedSymbols(Grammar grammar, int[] lalrStack) {
        if (lalrStack.length == 0) {
            return new int[0];
        }
        for (int state : lalrStack) {
            if (state < 0 || state >= grammar.lalrStates().length) {
                return new int[0];
            }
        }
        java.util.List<Integer> terminals = new ArrayList<>();
        java.util.List<Integer> eof = new ArrayList<>();
        for (int symbol = 0; symbol < grammar.symbols().length; symbol++) {
            SymbolKind kind = grammar.kindOf(symbol);
            if (kind == SymbolKind.TERMINAL) {
                terminals.add(symbol);
            } else if (kind == SymbolKind.EOF) {
                eof.add(symbol);
            }
        }
        terminals.addAll(eof);
        return terminals.stream().filter(s -> LalrMachine.accepts(grammar, lalrStack, s))
                .mapToInt(Integer::intValue).toArray();
    }

    /** Multi-line message for a failed parse, {@code null} when the parse was accepted. */
    public static String formatError(Grammar grammar, ParseResult result, Utf16Text text, String sourceName) {
        ParseStatus status = result.status();
        if (status == ParseStatus.ACCEPT) {
            return null;
        }
        if (status == ParseStatus.MEMORY_ERROR) {
            return "error: out of memory";
        }
        Token token = result.token();
        CharSequence data = token == null ? null : token.data();
        String shown = data == null ? null : quote(data);
        String message;
        String label;
        switch (status) {
            case SYNTAX_ERROR -> {
                String found = shown != null ? shown : "end of input";
                List<String> names = new ArrayList<>();
                int[] expected = result.lalrStack().length > 0
                        ? exactExpectedSymbols(grammar, result.lalrStack())
                        : expectedSymbols(grammar, result.lalrState());
                for (int symbol : expected) {
                    names.add(symbolName(grammar, symbol));
                }
                message = names.isEmpty() ? "unexpected " + found : "expected " + list(names) + ", found " + found;
                label = names.size() == 1 ? "expected " + names.get(0) + " here"
                        : shown != null ? "unexpected token" : "unexpected end of input";
            }
            case LEXICAL_ERROR -> {
                message = "unexpected character " + (shown != null ? shown : "end of input");
                label = "not recognised";
            }
            case TOKEN_ERROR -> {
                message = "invalid token " + (shown != null ? shown : "end of input");
                label = "invalid token";
            }
            default -> {
                message = "unterminated comment";
                label = "comment starts here";
            }
        }
        if (token == null) {
            return "error: " + message;
        }
        List<String> lines = new ArrayList<>();
        lines.add("error: " + message);
        lines.addAll(snippet(text, token.line(), token.column(), data == null ? 0 : data.length(), label, sourceName));
        return String.join("\n", lines);
    }

    /**
     * All errors of a parse with error recovery ({@link ParserOptions#syncTokens()}): one {@link #formatError} block per
     * error, separated by blank lines, then {@code N error(s) found} (plus a note when maxErrors stopped the parse).
     * Without recovered errors this is {@link #formatError} of the result, so it is safe to call on any result.
     */
    public static String formatErrors(Grammar grammar, ParseResult result, Utf16Text text, String sourceName) {
        if (result.errors().isEmpty()) {
            return formatError(grammar, result, text, sourceName);
        }
        List<String> blocks = new ArrayList<>();
        for (ParseResult error : result.errors()) {
            blocks.add(formatError(grammar, error, text, sourceName));
        }
        int count = blocks.size();
        String summary = count + (count != 1 ? " errors found" : " error found");
        if (result.truncated()) {
            summary += " (stopped after " + count + ": too many errors)";
        }
        return String.join("\n\n", blocks) + "\n\n" + summary;
    }

    private static String symbolName(Grammar grammar, int symbol) {
        return grammar.kindOf(symbol) == SymbolKind.EOF ? "end of input" : "`" + grammar.nameOf(symbol) + "`";
    }

    private static String list(List<String> names) {
        int count = names.size();
        if (count == 1) {
            return names.get(0);
        }
        if (count <= MAX_LISTED) {
            return String.join(", ", names.subList(0, count - 1)) + " or " + names.get(count - 1);
        }
        return "one of " + String.join(", ", names.subList(0, MAX_LISTED)) + " or " + (count - MAX_LISTED) + " more";
    }

    private static String quote(CharSequence data) {
        StringBuilder body = new StringBuilder();
        for (int i = 0; i < Math.min(data.length(), MAX_FOUND_UNITS); i++) {
            char unit = data.charAt(i);
            if (unit >= 32 && unit <= 126) {
                body.append(unit);
            } else {
                body.append(String.format("[%04X]", (int) unit));
            }
        }
        return "`" + body + (data.length() > MAX_FOUND_UNITS ? "..." : "") + "`";
    }

    /** {start, end} of the 1-based line; the end excludes the line break. */
    private static int[] lineBounds(Utf16Text text, int line) {
        int length = text.length();
        int start = 0;
        int current = 1;
        for (int index = 0; current < line && index < length; index++) {
            char unit = text.at(index);
            if (unit == LF || (unit == CR && index + 1 < length && text.at(index + 1) != LF)) {
                current++;
                start = index + 1;
            }
        }
        int end = start;
        while (end < length && text.at(end) != LF && text.at(end) != CR) {
            end++;
        }
        return new int[] {start, end};
    }

    private static int width(Utf16Text text, int index, int start) {
        char unit = text.at(index);
        if (unit == TAB) {
            return 4;
        }
        if (Character.isLowSurrogate(unit) && index > start && Character.isHighSurrogate(text.at(index - 1))) {
            return 0;
        }
        return 1;
    }

    private static String display(Utf16Text text, int start, int end) {
        StringBuilder shown = new StringBuilder();
        for (int i = start; i < end; i++) {
            char unit = text.at(i);
            if (unit == TAB) {
                shown.append("    ");
            } else {
                shown.append(unit < 32 || unit == 127 ? '?' : unit);
            }
        }
        return shown.toString();
    }

    private static String numbered(int number, int gutter, String row) {
        return " ".repeat(gutter - String.valueOf(number).length()) + number + " |" + (row.isEmpty() ? "" : " " + row);
    }

    private static List<String> snippet(Utf16Text text, int line, int column, int length, String label, String sourceName) {
        int[] bounds = lineBounds(text, line);
        int start = bounds[0];
        int end = bounds[1];
        int first = Math.max(start, Math.min(start + column - 1, end));
        int last = Math.max(first, Math.min(first + length, end));
        int offset = 0;
        for (int i = start; i < first; i++) {
            offset += width(text, i, start);
        }
        int span = 0;
        for (int i = first; i < last; i++) {
            span += width(text, i, start);
        }
        span = Math.max(1, span);
        int gutter = String.valueOf(line).length();
        String pad = " ".repeat(gutter);

        List<String> lines = new ArrayList<>();
        lines.add(pad + "--> " + sourceName + ":" + line + ":" + column);
        lines.add(pad + " |");
        if (line > 1) {
            int[] previous = lineBounds(text, line - 1);
            lines.add(numbered(line - 1, gutter, display(text, previous[0], previous[1])));
        }
        lines.add(numbered(line, gutter, display(text, start, end)));
        lines.add(pad + " | " + " ".repeat(offset) + "^".repeat(span) + " " + label);
        return lines;
    }
}
