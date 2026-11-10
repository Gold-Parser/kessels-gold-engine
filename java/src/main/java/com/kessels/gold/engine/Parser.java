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
        boolean[] sync = resolveSyncTokens(options);
        if (text.length() == 0) {
            return ParseResult.of(ParseStatus.ACCEPT, null);
        }
        boolean recover = sync != null;
        int maxErrors = options.maxErrors();
        ParseTrace trace = options.trace();
        Lexer lexer = new Lexer(tables, text, trace);
        LalrMachine machine = new LalrMachine(tables, grammar, options.trimReductions(), trace);
        List<ParseResult> errors = new ArrayList<>();
        boolean skipping = false; // after a syntax error: dropping tokens until a synchronizing token
        Token token = null;

        while (true) {
            if (token == null) {
                token = lexer.next();
                ParseStatus failed = switch (lexer.status()) {
                    case LEXICAL_ERROR -> ParseStatus.LEXICAL_ERROR;
                    case TOKEN_ERROR -> ParseStatus.TOKEN_ERROR;
                    case COMMENT_ERROR -> ParseStatus.COMMENT_ERROR;
                    default -> null;
                };
                if (failed != null) {
                    ParseResult failure = ParseResult.of(failed, token);
                    token = null;
                    if (!recover || failed == ParseStatus.TOKEN_ERROR) {
                        if (!errors.isEmpty()) {
                            errors.add(failure);
                            return finish(errors, null, false);
                        }
                        return failure;
                    }
                    errors.add(failure); // lexical and comment errors: report, drop the token, go on
                    if (errors.size() >= maxErrors) {
                        return finish(errors, null, true);
                    }
                    continue;
                }
            }
            int symbol = token.symbol();
            boolean atEnd = grammar.kindOf(symbol) == SymbolKind.EOF;

            if (skipping) {
                // Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts.
                if ((!sync[symbol] && !atEnd) || !resync(machine, symbol)) {
                    if (atEnd) {
                        return finish(errors, null, false);
                    }
                    token = null;
                    continue;
                }
                skipping = false;
            }

            if (trace != null) {
                emit(trace, "Token Read: Lalr=" + machine.state() + " Symbol=" + grammar.nameOf(symbol)
                        + "[" + symbol + "] Value='" + (token.data() == null ? "(null)" : token.data()) + "'");
            }
            switch (machine.feed(token)) {
                case SYNTAX_ERROR -> {
                    ParseResult failure = new ParseResult(ParseStatus.SYNTAX_ERROR, token, machine.state(), machine.errorStack());
                    if (!recover) {
                        return failure;
                    }
                    errors.add(failure);
                    if (errors.size() >= maxErrors) {
                        return finish(errors, null, true);
                    }
                    skipping = true; // the offending token is looked at again: it may be the synchronizing token
                    continue;
                }
                case ACCEPT -> {
                    Token root = machine.top();
                    if (!errors.isEmpty()) {
                        return finish(errors, root, false);
                    }
                    return new ParseResult(ParseStatus.ACCEPT, root, -1, new int[0], null, recover ? root : null, false);
                }
                default -> { }
            }
            token = null;
        }
    }

    /** Terminal flags of the sync tokens, or null when recovery is off; unknown names throw. */
    private boolean[] resolveSyncTokens(ParserOptions options) {
        if (options.syncTokens().isEmpty()) {
            return null;
        }
        boolean[] flags = new boolean[grammar.symbols().length];
        List<String> unknown = new ArrayList<>();
        for (String name : options.syncTokens()) {
            int found = -1;
            for (int i = 0; i < flags.length; i++) {
                if (grammar.kindOf(i) == SymbolKind.TERMINAL && grammar.nameOf(i).equals(name)) {
                    found = i;
                    break;
                }
            }
            if (found < 0) {
                unknown.add(name);
            } else {
                flags[found] = true;
            }
        }
        if (!unknown.isEmpty()) {
            throw new IllegalArgumentException("unknown synchronizing token(s): " + String.join(", ", unknown));
        }
        return flags;
    }

    private static ParseResult finish(List<ParseResult> errors, Token tree, boolean truncated) {
        ParseResult first = errors.get(0);
        return new ParseResult(first.status(), first.token(), first.lalrState(), first.lalrStack(), errors, tree, truncated);
    }

    /** Cuts the stack at the deepest entry that accepts {@code symbol}; false if no entry does. */
    private static boolean resync(LalrMachine machine, int symbol) {
        int height = machine.height();
        while (height >= 0 && !machine.acceptsAt(height, symbol)) {
            height--;
        }
        if (height < 0) {
            return false;
        }
        machine.truncate(height);
        return true;
    }

    private static void emit(ParseTrace trace, String line) {
        if (trace != null) {
            trace.write(line);
        }
    }
}
