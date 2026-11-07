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
        DfaTokenizer tokenizer = new DfaTokenizer(tables, text);
        LalrMachine machine = new LalrMachine(tables, grammar, options.trimReductions(), trace);
        List<Token> commentStarts = new ArrayList<>();

        while (true) {
            Token token = tokenizer.nextToken();
            SymbolKind kind = grammar.kindOf(token.symbol());

            if (!commentStarts.isEmpty()) {
                switch (kind) {
                    case COMMENT_START -> commentStarts.add(token);
                    case COMMENT_END -> commentStarts.remove(commentStarts.size() - 1);
                    case EOF -> {
                        return ParseResult.of(ParseStatus.COMMENT_ERROR, commentStarts.get(commentStarts.size() - 1));
                    }
                    default -> { }
                }
                continue;
            }

            switch (kind) {
                case COMMENT_START -> {
                    emit(trace, "Parse: skipping comment.");
                    commentStarts.add(token);
                    continue;
                }
                case COMMENT_LINE -> {
                    tokenizer.skipLineComment();
                    continue;
                }
                case ERROR -> {
                    return ParseResult.of(ParseStatus.LEXICAL_ERROR, token);
                }
                case WHITE_SPACE -> {
                    continue;
                }
                case NON_TERMINAL -> {
                    emit(trace, "Error: tokenizer returned SYMBOLNONTERMINAL '" + token.data() + "'.");
                    return ParseResult.of(ParseStatus.TOKEN_ERROR, token);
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
