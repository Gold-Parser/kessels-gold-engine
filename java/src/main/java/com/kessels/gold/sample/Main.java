// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.sample;

import com.kessels.gold.engine.ConsoleTrace;
import com.kessels.gold.engine.Grammar;
import com.kessels.gold.engine.LexStatus;
import com.kessels.gold.engine.Lexer;
import com.kessels.gold.engine.ParseResult;
import com.kessels.gold.engine.ParseStatus;
import com.kessels.gold.engine.Parser;
import com.kessels.gold.engine.ParserOptions;
import com.kessels.gold.engine.SymbolKind;
import com.kessels.gold.engine.Token;
import com.kessels.gold.engine.Tree;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.function.Supplier;

/** Runs the documented sample cases; output must equal docs/expected_output.txt. */
public final class Main {
    private static final Grammar GRAMMAR = SumGrammar.create();
    private static final Parser PARSER = new Parser(GRAMMAR);
    private static final ParserOptions TRIM = ParserOptions.defaults().withTrimReductions(true);
    private static final ParserOptions NO_TRIM = ParserOptions.defaults();

    private Main() { }

    public static void main(String[] args) throws IOException {
        String source = "1 + 2 /* block */ + 3 // trailing\n";
        run("A: string, trim=off", () -> PARSER.parseString(source, NO_TRIM));
        run("B: string, trim=on", () -> PARSER.parseString(source, TRIM));
        run("C: file with CRLF, trim=on", Main::parseTempFile);
        run("D: syntax error", () -> PARSER.parseString("1 + + 2", NO_TRIM));
        run("E: lexical error", () -> PARSER.parseString("1 $ 2", NO_TRIM));
        run("F: unterminated comment", () -> PARSER.parseString("1 + /* never closed", NO_TRIM));
        run("G: empty input", () -> PARSER.parseString("", NO_TRIM));
        run("H: unicode whitespace", () -> PARSER.parseString("1\u00A0+\u30002", NO_TRIM));
        run("I: trace, trim=on", () -> PARSER.parseString("1 + 2", TRIM.withTrace(new ConsoleTrace())));
        run("J: syntax error at first token", () -> PARSER.parseString("+ 1", NO_TRIM));
        run("K: nested comments", () -> PARSER.parseString("1 /* a /* b */ c */ + 2", TRIM));
        run("L: line comment at EOF", () -> PARSER.parseString("1 + 2 // no newline", TRIM));
        run("M: lone CR and CRLF line breaks", () -> PARSER.parseString("1\r+\r\n2", TRIM));
        lexerCases();
        System.out.flush();
    }

    private static void lexerCases() {
        String mixed = "40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4";
        System.out.print("== N: lexer-only token list with positions ==\n");
        System.out.print(String.join("\n", lexWhole(mixed)) + "\n\n");

        System.out.print("== O: chunked lexing equals whole-text lexing ==\n");
        String[] sources = {mixed, "1 $ 2", "1 + /* never closed", "7 // tail\r\n+ 8"};
        for (int index = 0; index < sources.length; index++) {
            String source = sources[index];
            List<String> whole = lexWhole(source);
            boolean same = true;
            for (int size = 1; size <= source.length(); size++) {
                same = same && lexChunked(source, size).equals(whole);
            }
            System.out.print("input " + (index + 1) + ": " + whole.size() + " tokens, chunk sizes 1.." + source.length()
                    + " " + (same ? "identical" : "DIFFER") + "\n");
            for (String line : whole) {
                if (!line.startsWith("Ok ")) {
                    System.out.print("  problem: " + line + "\n");
                }
            }
        }
        System.out.print("\n");

        System.out.print("== P: parse tree spans ==\n");
        StringBuilder out = new StringBuilder();
        dumpSpans(out, PARSER.parseString("1 +\n 22 + 3", TRIM).token(), 0);
        System.out.print(out + "\n");

        treeCases();
    }

    private static void treeCases() {
        Token root = PARSER.parseString("1 +\n 22 + 3", TRIM).token();
        java.util.function.Function<Token, String> name = t -> Tree.symbolName(GRAMMAR, t);
        StringBuilder o = new StringBuilder("== Q: tree utilities ==\n");
        o.append("sexp: ").append(Tree.toSexp(GRAMMAR, root)).append('\n');
        o.append("pretty:\n").append(Tree.toSexp(GRAMMAR, root, true)).append('\n');
        o.append("text: ").append(Tree.text(root)).append('\n');
        o.append("terminals: ")
                .append(Tree.terminals(root).stream().map(Token::dataText).collect(java.util.stream.Collectors.joining(" | ")))
                .append('\n');
        StringBuilder walk = new StringBuilder();
        for (Token t : Tree.walk(root)) walk.append(walk.length() == 0 ? "" : " ").append(name.apply(t));
        o.append("walk: ").append(walk).append('\n');
        o.append("find_all Number: ")
                .append(Tree.findAll(root, t -> name.apply(t).equals("Number")).stream().map(Token::dataText)
                        .collect(java.util.stream.Collectors.joining(" ")))
                .append('\n');
        o.append("find_first +: ").append(span(Tree.findFirst(root, t -> name.apply(t).equals("+")))).append('\n');
        o.append("find_first Nope: ").append(Tree.findFirst(root, t -> name.apply(t).equals("Nope")) == null ? "(none)" : "found").append('\n');
        o.append("child_named Expr: ").append(Tree.toSexp(GRAMMAR, Tree.childNamed(GRAMMAR, root, "Expr"))).append('\n');
        o.append("children_named +: ").append(Tree.childrenNamed(GRAMMAR, root, "+").size()).append('\n');
        o.append("child_named Nope: ").append(Tree.childNamed(GRAMMAR, root, "Nope") == null ? "(none)" : "found").append('\n');
        StringBuilder events = new StringBuilder();
        Tree.visit(root, t -> {
            events.append(events.length() == 0 ? "" : " ").append('>').append(name.apply(t));
            return !name.apply(t).equals("Expr");
        }, t -> events.append(' ').append('<').append(name.apply(t)));
        o.append("visit (skip Expr children): ").append(events).append('\n');
        o.append("quoting: ").append(Tree.atom("a \"b\"\\")).append(' ').append(Tree.atom("")).append(' ')
                .append(Tree.atom("x;y")).append(' ').append(Tree.atom("tab\there")).append('\n');
        Token deep = PARSER.parseString("1" + " + 1".repeat(20000), TRIM).token();
        int tokens = 0;
        for (Token t : Tree.walk(deep)) tokens++;
        o.append("deep: ").append(tokens).append(" tokens, ").append(Tree.terminals(deep).size()).append(" terminals, sexp ")
                .append(Tree.toSexp(GRAMMAR, deep).length()).append(" chars, text ").append(Tree.text(deep).length())
                .append(" chars\n\n");
        System.out.print(o);
    }

    private static String span(Token token) {
        return token.line() + ":" + token.column() + "-" + token.endLine() + ":" + token.endColumn()
                + " @" + token.offset() + ".." + token.endOffset();
    }

    private static String lexLine(LexStatus status, Token token) {
        String text = token.data() == null ? "" : " '" + token.dataText() + "'";
        return status.displayName() + " " + GRAMMAR.nameOf(token.symbol()) + text + " " + span(token);
    }

    private static boolean isEof(Lexer lexer, Token token) {
        return lexer.status() == LexStatus.OK && GRAMMAR.kindOf(token.symbol()) == SymbolKind.EOF;
    }

    private static List<String> lexWhole(String source) {
        Lexer lexer = new Lexer(GRAMMAR, com.kessels.gold.engine.Utf16Text.fromString(source));
        List<String> lines = new ArrayList<>();
        while (true) {
            Token token = lexer.next();
            lines.add(lexLine(lexer.status(), token));
            if (isEof(lexer, token)) {
                return lines;
            }
        }
    }

    private static List<String> lexChunked(String source, int size) {
        Lexer lexer = Lexer.streaming(GRAMMAR);
        List<String> lines = new ArrayList<>();
        for (int start = 0; start < source.length(); start += size) {
            lexer.feed(source.substring(start, Math.min(source.length(), start + size)));
            drain(lexer, lines);
        }
        lexer.finish();
        drain(lexer, lines);
        return lines;
    }

    private static void drain(Lexer lexer, List<String> lines) {
        while (true) {
            Token token = lexer.next();
            if (lexer.status() == LexStatus.NEED_MORE) {
                return;
            }
            lines.add(lexLine(lexer.status(), token));
            if (isEof(lexer, token)) {
                return;
            }
        }
    }

    private static void dumpSpans(StringBuilder out, Token token, int depth) {
        out.append("  ".repeat(depth)).append(GRAMMAR.nameOf(token.symbol()));
        if (!token.isReduction()) {
            out.append(" '").append(token.dataText()).append("'");
        }
        out.append(' ').append(span(token)).append('\n');
        for (Token child : token.children()) {
            dumpSpans(out, child, depth + 1);
        }
    }

    private static ParseResult parseTempFile() {
        try {
            Path file = Files.createTempFile("gold-sample", ".txt");
            try {
                Files.write(file, "40 +\r\n  2\r\n".getBytes(StandardCharsets.UTF_8));
                return PARSER.parseFile(file, TRIM);
            } finally {
                Files.deleteIfExists(file);
            }
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    private static void run(String title, Supplier<ParseResult> parse) {
        System.out.print("== " + title + " ==\n");
        ParseResult result = parse.get();
        StringBuilder out = new StringBuilder("status: " + statusName(result.status()) + "\n");
        if (result.status() == ParseStatus.SYNTAX_ERROR) {
            out.append("lalr state: ").append(result.lalrState()).append('\n');
        }
        Token token = result.token();
        if (result.isAccepted()) {
            if (token == null) {
                out.append("(no tokens)\n");
            } else {
                dump(out, token, 0);
            }
        } else if (token != null) {
            out.append("token: '").append(token.dataText()).append("' @")
               .append(token.line()).append(':').append(token.column()).append('\n');
        }
        out.append('\n');
        System.out.print(out);
    }

    private static void dump(StringBuilder out, Token token, int depth) {
        out.append("  ".repeat(depth)).append(GRAMMAR.nameOf(token.symbol()));
        if (token.isReduction()) {
            out.append(" [rule ").append(token.reductionRule()).append(": ")
               .append(GRAMMAR.rules()[token.reductionRule()].description()).append("]");
        } else {
            out.append(" '").append(token.dataText()).append("'");
        }
        out.append(" @").append(token.line()).append(':').append(token.column()).append('\n');
        for (Token child : token.children()) {
            dump(out, child, depth + 1);
        }
    }

    private static String statusName(ParseStatus status) {
        return switch (status) {
            case ACCEPT -> "Accept";
            case LEXICAL_ERROR -> "LexicalError";
            case TOKEN_ERROR -> "TokenError";
            case SYNTAX_ERROR -> "SyntaxError";
            case COMMENT_ERROR -> "CommentError";
            case MEMORY_ERROR -> "MemoryError";
        };
    }
}
