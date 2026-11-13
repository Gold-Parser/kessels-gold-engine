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

    private static final int MAX_SUGGEST_UNITS = 64;

    /** ASCII lower case, so that every language port compares the same way. */
    private static int fold(int unit) {
        return unit >= 65 && unit <= 90 ? unit + 32 : unit;
    }

    /** ASCII letters, digits and _, not starting with a digit. */
    private static boolean wordLike(int[] units) {
        if (units.length == 0 || (units[0] >= 48 && units[0] <= 57)) {
            return false;
        }
        for (int u : units) {
            if (!((u >= 65 && u <= 90) || (u >= 97 && u <= 122) || (u >= 48 && u <= 57) || u == 95)) {
                return false;
            }
        }
        return true;
    }

    private static int[] units(CharSequence text) {
        int[] units = new int[text.length()];
        for (int i = 0; i < units.length; i++) {
            units[i] = text.charAt(i);
        }
        return units;
    }

    /**
     * Optimal-string-alignment (Damerau-Levenshtein) distance of two unit arrays, ASCII case-insensitive: insertions,
     * deletions, substitutions and swaps of two neighbouring units each cost 1.
     */
    public static int editDistance(int[] left, int[] right) {
        int n = left.length;
        int m = right.length;
        int[] a = new int[n];
        int[] b = new int[m];
        for (int i = 0; i < n; i++) {
            a[i] = fold(left[i]);
        }
        for (int j = 0; j < m; j++) {
            b[j] = fold(right[j]);
        }
        int[] previous2 = new int[m + 1];
        int[] previous = new int[m + 1];
        for (int j = 0; j <= m; j++) {
            previous[j] = j;
        }
        for (int i = 1; i <= n; i++) {
            int[] row = new int[m + 1];
            row[0] = i;
            for (int j = 1; j <= m; j++) {
                int cost = a[i - 1] == b[j - 1] ? 0 : 1;
                row[j] = Math.min(Math.min(previous[j] + 1, row[j - 1] + 1), previous[j - 1] + cost);
                if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
                    row[j] = Math.min(row[j], previous2[j - 2] + 1);
                }
            }
            previous2 = previous;
            previous = row;
        }
        return previous[m];
    }

    /**
     * Does the grammar's DFA read exactly {@code units} as one token of {@code symbol}? True for a keyword spelled as
     * its terminal's name, false for a class such as Number whose name is not text it matches.
     */
    public static boolean lexesAs(Grammar grammar, int symbol, int[] units) {
        int state = grammar.initialDfaState();
        for (int unit : units) {
            DfaEdge edge = grammar.dfaStates()[state].findEdge((char) unit);
            if (edge == null) {
                return false;
            }
            state = edge.targetState();
        }
        return grammar.dfaStates()[state].acceptSymbol() == symbol;
    }

    /**
     * The expected keyword closest to a misspelled word, or {@code null}. Candidates are the expected terminals whose
     * name is a word that the grammar's own DFA reads back as that terminal (so {@code then}, not {@code Number}); the
     * found text must be a word of 2 to 64 units that is not itself a keyword spelled correctly. The distance must not
     * exceed max(1, max(found length, candidate length) / 3); the nearest wins, the first in index order on a tie.
     */
    public static Diagnostic.Hint didYouMean(Grammar grammar, int foundSymbol, CharSequence found, int[] expected) {
        int[] word = units(found);
        if (word.length < 2 || word.length > MAX_SUGGEST_UNITS || !wordLike(word)) {
            return null;
        }
        if (java.util.Arrays.equals(units(grammar.nameOf(foundSymbol)), word)) {
            return null; // a keyword spelled correctly, just in the wrong place
        }
        int bestDistance = -1;
        String bestName = null;
        for (int symbol : expected) {
            if (grammar.symbols()[symbol].kind() != SymbolKind.TERMINAL || symbol == foundSymbol) {
                continue;
            }
            String name = grammar.nameOf(symbol);
            int[] candidate = units(name);
            if (candidate.length < 2 || !wordLike(candidate) || !lexesAs(grammar, symbol, candidate)) {
                continue;
            }
            int distance = editDistance(word, candidate);
            if ((distance == 0 && java.util.Arrays.equals(candidate, word))
                    || distance > Math.max(1, Math.max(word.length, candidate.length) / 3)) {
                continue;
            }
            if (bestName == null || distance < bestDistance) {
                bestDistance = distance;
                bestName = name;
            }
        }
        return bestName == null ? null : new Diagnostic.Hint("did-you-mean", "did you mean `" + bestName + "`?", bestName);
    }

    /** Data step of {@link #formatError}: a {@link Diagnostic} for a failed parse, {@code null} when it was accepted. */
    public static Diagnostic diagnose(Grammar grammar, ParseResult result, String sourceName) {
        ParseStatus status = result.status();
        if (status == ParseStatus.ACCEPT) {
            return null;
        }
        if (status == ParseStatus.MEMORY_ERROR) {
            return new Diagnostic("error", "memory-error", "out of memory", null, sourceName, null, null, List.of(), List.of());
        }
        Token token = result.token();
        CharSequence data = token == null ? null : token.data();
        String shown = data == null ? null : quote(data);
        String message;
        String label;
        String code;
        List<String> expectedNames = new ArrayList<>();
        List<Diagnostic.Hint> hints = List.of();
        switch (status) {
            case SYNTAX_ERROR -> {
                String found = shown != null ? shown : "end of input";
                List<String> names = new ArrayList<>();
                int[] expected = result.lalrStack().length > 0
                        ? exactExpectedSymbols(grammar, result.lalrStack())
                        : expectedSymbols(grammar, result.lalrState());
                for (int symbol : expected) {
                    names.add(symbolName(grammar, symbol));
                    expectedNames.add(grammar.nameOf(symbol));
                }
                if (token != null && data != null) {
                    Diagnostic.Hint hint = didYouMean(grammar, token.symbol(), data, expected);
                    hints = hint == null ? List.of() : List.of(hint);
                }
                message = names.isEmpty() ? "unexpected " + found : "expected " + list(names) + ", found " + found;
                label = names.size() == 1 ? "expected " + names.get(0) + " here"
                        : shown != null ? "unexpected token" : "unexpected end of input";
                code = "syntax-error";
            }
            case LEXICAL_ERROR -> {
                message = "unexpected character " + (shown != null ? shown : "end of input");
                label = "not recognised";
                code = "lexical-error";
            }
            case TOKEN_ERROR -> {
                message = "invalid token " + (shown != null ? shown : "end of input");
                label = "invalid token";
                code = "tokenizer-error";
            }
            default -> {
                message = "unterminated comment";
                label = "comment starts here";
                code = "comment-error";
            }
        }
        if (token == null) {
            return new Diagnostic("error", code, message, null, sourceName, null, null, expectedNames, List.of());
        }
        Diagnostic.Range where = new Diagnostic.Range(
                new Diagnostic.Position(token.offset(), token.line(), token.column()),
                new Diagnostic.Position(token.endOffset(), token.endLine(), token.endColumn()));
        String text = data == null ? null : wellFormed(data);
        return new Diagnostic("error", code, message, label, sourceName, where,
                new Diagnostic.Found(grammar.nameOf(token.symbol()), text), expectedNames, hints);
    }

    /** Every error of a parse: the recovered errors in input order, or the single error, or an empty list. */
    public static List<Diagnostic> diagnoseAll(Grammar grammar, ParseResult result, String sourceName) {
        List<ParseResult> results = result.errors().isEmpty() ? List.of(result) : result.errors();
        List<Diagnostic> out = new ArrayList<>();
        for (ParseResult r : results) {
            Diagnostic d = diagnose(grammar, r, sourceName);
            if (d != null) {
                out.add(d);
            }
        }
        return out;
    }

    /** Render step: the compiler-style message of a diagnostic; {@code text} is the parsed input. */
    public static String renderText(Diagnostic diagnostic, Utf16Text text) {
        String head = diagnostic.severity() + ": " + diagnostic.message();
        Diagnostic.Range where = diagnostic.range();
        if (where == null) {
            return head;
        }
        List<String> lines = new ArrayList<>();
        lines.add(head);
        lines.addAll(snippet(text, where.start().line(), where.start().column(), where.end().offset() - where.start().offset(),
                diagnostic.label() == null ? "" : diagnostic.label(), diagnostic.source()));
        String pad = " ".repeat(Integer.toString(where.start().line()).length());
        for (Diagnostic.Hint hint : diagnostic.hints()) {
            lines.add(pad + " = help: " + hint.message());
        }
        return String.join("\n", lines);
    }

    /** Multi-line message for a failed parse, {@code null} when the parse was accepted: render(diagnose(...)). */
    public static String formatError(Grammar grammar, ParseResult result, Utf16Text text, String sourceName) {
        Diagnostic diagnostic = diagnose(grammar, result, sourceName);
        return diagnostic == null ? null : renderText(diagnostic, text);
    }

    /** The units as a String, a lone surrogate replaced by U+FFFD. */
    private static String wellFormed(CharSequence data) {
        StringBuilder out = new StringBuilder();
        int n = data.length();
        for (int i = 0; i < n; i++) {
            char u = data.charAt(i);
            if (Character.isHighSurrogate(u) && i + 1 < n && Character.isLowSurrogate(data.charAt(i + 1))) {
                out.append(u).append(data.charAt(++i));
            } else {
                out.append(Character.isSurrogate(u) ? '\uFFFD' : u);
            }
        }
        return out.toString();
    }

    // ---- JSON and LSP: one writer, so the output is byte-identical in every language ----

    private static void escape(StringBuilder out, String text) {
        out.append('"');
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            switch (c) {
                case '"' -> out.append("\\\"");
                case '\\' -> out.append("\\\\");
                case '\b' -> out.append("\\b");
                case '\t' -> out.append("\\t");
                case '\n' -> out.append("\\n");
                case '\f' -> out.append("\\f");
                case '\r' -> out.append("\\r");
                default -> {
                    if (c < 0x20) {
                        out.append(String.format("\\u%04x", (int) c));
                    } else {
                        out.append(c);
                    }
                }
            }
        }
        out.append('"');
    }

    /** Values: null, Integer, String, List and Map (iteration-ordered). */
    private static void dump(StringBuilder out, Object value, boolean pretty, int level) {
        if (value == null) {
            out.append("null");
        } else if (value instanceof Integer number) {
            out.append(number.intValue());
        } else if (value instanceof String string) {
            escape(out, string);
        } else {
            boolean isList = value instanceof List<?>;
            List<?> items = isList ? (List<?>) value : new ArrayList<>(((java.util.Map<?, ?>) value).entrySet());
            out.append(isList ? '[' : '{');
            if (items.isEmpty()) {
                out.append(isList ? ']' : '}');
                return;
            }
            boolean first = true;
            for (Object item : items) {
                if (!first) {
                    out.append(',');
                }
                first = false;
                if (pretty) {
                    out.append('\n').append("  ".repeat(level + 1));
                }
                if (isList) {
                    dump(out, item, pretty, level + 1);
                } else {
                    java.util.Map.Entry<?, ?> entry = (java.util.Map.Entry<?, ?>) item;
                    escape(out, (String) entry.getKey());
                    out.append(pretty ? ": " : ":");
                    dump(out, entry.getValue(), pretty, level + 1);
                }
            }
            if (pretty) {
                out.append('\n').append("  ".repeat(level));
            }
            out.append(isList ? ']' : '}');
        }
    }

    private static String dump(Object value, boolean pretty) {
        StringBuilder out = new StringBuilder();
        dump(out, value, pretty, 0);
        return out.toString();
    }

    private static java.util.Map<String, Object> map(Object... keysAndValues) {
        java.util.Map<String, Object> map = new java.util.LinkedHashMap<>();
        for (int i = 0; i < keysAndValues.length; i += 2) {
            map.put((String) keysAndValues[i], keysAndValues[i + 1]);
        }
        return map;
    }

    private static Object positionObject(Diagnostic.Position p) {
        return map("offset", p.offset(), "line", p.line(), "column", p.column());
    }

    private static Object foundObject(Diagnostic.Found f) {
        return f == null ? null : map("symbol", f.symbol(), "text", f.text());
    }

    private static List<Object> hintsList(Diagnostic d) {
        List<Object> out = new ArrayList<>();
        for (Diagnostic.Hint h : d.hints()) {
            out.add(map("kind", h.kind(), "message", h.message(), "replacement", h.replacement()));
        }
        return out;
    }

    private static Object jsonObject(Diagnostic d) {
        Object range = d.range() == null ? null
                : map("start", positionObject(d.range().start()), "end", positionObject(d.range().end()));
        return map("severity", d.severity(), "code", d.code(), "message", d.message(), "label", d.label(),
                "source", d.source(), "range", range, "found", foundObject(d.found()), "expected", d.expected(),
                "hints", hintsList(d));
    }

    private static Object lspObject(Diagnostic d, String tool) {
        Object start;
        Object end;
        if (d.range() == null) {
            start = map("line", 0, "character", 0);
            end = map("line", 0, "character", 0);
        } else {
            start = map("line", d.range().start().line() - 1, "character", d.range().start().column() - 1);
            end = map("line", d.range().end().line() - 1, "character", d.range().end().column() - 1);
        }
        return map("range", map("start", start, "end", end), "severity", 1, "code", d.code(), "source", tool,
                "message", d.message(),
                "data", map("file", d.source(), "label", d.label(), "found", foundObject(d.found()),
                        "expected", d.expected(), "hints", hintsList(d)));
    }

    /** One diagnostic as a JSON object: severity code message label source range found expected. */
    public static String renderJson(Diagnostic diagnostic, boolean pretty) {
        return dump(jsonObject(diagnostic), pretty);
    }

    /** A JSON array of {@link #renderJson} objects ({@code []} for none). */
    public static String renderJsonList(List<Diagnostic> diagnostics, boolean pretty) {
        return dump(diagnostics.stream().map(Diagnostics::jsonObject).toList(), pretty);
    }

    /** One diagnostic as a Language Server Protocol Diagnostic object (0-based range, severity 1 = Error). */
    public static String renderLsp(Diagnostic diagnostic, boolean pretty, String tool) {
        return dump(lspObject(diagnostic, tool), pretty);
    }

    /** One diagnostic as an LSP Diagnostic object with source "kessels-gold". */
    public static String renderLsp(Diagnostic diagnostic, boolean pretty) {
        return renderLsp(diagnostic, pretty, "kessels-gold");
    }

    /** The {@code diagnostics} array of textDocument/publishDiagnostics. */
    public static String renderLspList(List<Diagnostic> diagnostics, boolean pretty, String tool) {
        return dump(diagnostics.stream().map(d -> lspObject(d, tool)).toList(), pretty);
    }

    /** {@link #renderLspList} with source "kessels-gold". */
    public static String renderLspList(List<Diagnostic> diagnostics, boolean pretty) {
        return renderLspList(diagnostics, pretty, "kessels-gold");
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
