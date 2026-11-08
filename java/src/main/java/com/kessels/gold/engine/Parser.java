// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

import java.io.IOException;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

/** Parser driver (C: Parse). Stateless between calls, so one instance can be reused. */
public final class Parser {
    private final Grammar grammar;
    private final FlatTables tables;

    public Parser(Grammar grammar) {
        this.grammar = grammar;
        this.tables = new FlatTables(grammar);
    }

    public ParseResult parseString(String text) {
        return parse(Utf16Text.fromString(text), ParserOptions.defaults());
    }

    public ParseResult parseString(String text, ParserOptions options) {
        return parse(Utf16Text.fromString(text), options);
    }

    public ParseResult parseFile(Path path, ParserOptions options) throws IOException {
        return parse(Utf16Text.fromFile(path), options);
    }

    public ParseResult parse(Utf16Text text) {
        return parse(text, ParserOptions.defaults());
    }

    public ParseResult parse(Utf16Text text, ParserOptions options) {
        if (text.length() == 0) {
            return ParseResult.of(ParseStatus.ACCEPT, null);
        }
        ParseTrace trace = options.trace();
        Lexer lexer = new Lexer(tables, text, trace);
        LalrMachine machine = new LalrMachine(tables, grammar, options.trimReductions(), trace);

        while (true) {
            Token token = lexer.next();
            switch (lexer.status()) {
                case LEXICAL_ERROR -> {
                    return ParseResult.of(ParseStatus.LEXICAL_ERROR, token);
                }
                case TOKEN_ERROR -> {
                    return ParseResult.of(ParseStatus.TOKEN_ERROR, token);
                }
                case COMMENT_ERROR -> {
                    return ParseResult.of(ParseStatus.COMMENT_ERROR, token);
                }
                default -> { }
            }

            if (trace != null) {
                emit(trace, "Token Read: Lalr=" + machine.state() + " Symbol=" + grammar.nameOf(token.symbol())
                        + "[" + token.symbol() + "] Value='" + (token.data() == null ? "(null)" : token.data()) + "'");
            }
            switch (machine.feed(token)) {
                case SYNTAX_ERROR -> {
                    return new ParseResult(ParseStatus.SYNTAX_ERROR, token, machine.state(), machine.errorStack());
                }
                case ACCEPT -> {
                    return ParseResult.of(ParseStatus.ACCEPT, machine.top());
                }
                default -> { }
            }
        }
    }

    private static void emit(ParseTrace trace, String line) {
        if (trace != null) {
            trace.write(line);
        }
    }
}
