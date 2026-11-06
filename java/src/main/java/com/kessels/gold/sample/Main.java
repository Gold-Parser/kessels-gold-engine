// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.sample;

import com.kessels.gold.engine.ConsoleTrace;
import com.kessels.gold.engine.Grammar;
import com.kessels.gold.engine.ParseResult;
import com.kessels.gold.engine.ParseStatus;
import com.kessels.gold.engine.Parser;
import com.kessels.gold.engine.ParserOptions;
import com.kessels.gold.engine.Token;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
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
        System.out.flush();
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
