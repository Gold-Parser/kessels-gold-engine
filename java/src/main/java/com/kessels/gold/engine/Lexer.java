// Lexer-only and chunked access to the tokenizer (comments and white space handled).
// Added on top of the Kessels engine port; the layout is identical in every language port.
// The parser itself reads its tokens through this class, so both always agree.
package com.kessels.gold.engine;

import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;
import java.util.NoSuchElementException;

/**
 * Yields the significant terminals of an input: no tree, no LALR machine.
 *
 * <p>White space and comments (nested block comments and line comments) are skipped exactly like the parser
 * does. Tokens are zero-copy views of the text. After EOF the EOF token is returned again on every call. A
 * lexical error does not stop the lexer; it continues behind the character.
 */
public final class Lexer implements Iterable<Token> {
    private final FlatTables tables;
    private final ParseTrace trace;
    private final boolean streaming;
    private final List<Token> comments = new ArrayList<>();
    private DfaTokenizer tokenizer;
    private boolean skippingLine;
    private LexStatus status = LexStatus.OK;
    private Token errorToken;

    public Lexer(Grammar grammar, Utf16Text text) {
        this(new FlatTables(grammar), text, null);
    }

    public Lexer(FlatTables tables, Utf16Text text, ParseTrace trace) {
        this(tables, new DfaTokenizer(tables, text), trace, false);
    }

    private Lexer(FlatTables tables, DfaTokenizer tokenizer, ParseTrace trace, boolean streaming) {
        this.tables = tables;
        this.tokenizer = tokenizer;
        this.trace = trace;
        this.streaming = streaming;
    }

    /**
     * A lexer that receives its input in pieces: {@link #feed} chunks, then {@link #finish()}.
     *
     * <p>A token is only returned when it is certain that more input cannot change it, so the token stream
     * (symbols, text, line, column, offsets) is identical for every way of cutting the input. Tokens are views
     * into the current buffer and stay valid until the next {@code feed}.
     */
    public static Lexer streaming(FlatTables tables, ParseTrace trace) {
        return new Lexer(tables, new DfaTokenizer(tables, Utf16Text.fromString(""), 1, 1, 0, false), trace, true);
    }

    public static Lexer streaming(Grammar grammar) {
        return streaming(new FlatTables(grammar), null);
    }

    /** Appends input (streaming lexers only). Chunks may split tokens, surrogate pairs and CR LF. */
    public void feed(CharSequence chunk) {
        if (!streaming) {
            throw new IllegalStateException("feed() needs a lexer created with Lexer.streaming()");
        }
        DfaTokenizer old = tokenizer;
        if (old.isComplete()) {
            throw new IllegalStateException("feed() after finish()");
        }
        String joined = new StringBuilder().append(old.remaining()).append(chunk).toString();
        tokenizer = new DfaTokenizer(tables, Utf16Text.fromString(joined), old.line(), old.column(), old.offset(), false);
    }

    /** Declares the input complete (streaming lexers only). */
    public void finish() {
        if (streaming) {
            tokenizer.setComplete();
        }
    }

    /** Outcome of the last {@link #next()}. */
    public LexStatus status() { return status; }

    /** The token of the last error status, otherwise {@code null}. */
    public Token errorToken() { return errorToken; }

    public int line() { return tokenizer.line(); }

    public int column() { return tokenizer.column(); }

    public int offset() { return tokenizer.offset(); }

    /** The next significant token, or {@code null} when the status is {@link LexStatus#NEED_MORE}. */
    public Token next() {
        while (true) {
            if (skippingLine) {
                if (!tokenizer.skipLineComment()) {
                    status = LexStatus.NEED_MORE;
                    return null;
                }
                skippingLine = false;
            }
            Token token = tokenizer.nextToken();
            if (token == null) {
                status = LexStatus.NEED_MORE;
                return null;
            }
            SymbolKind kind = tables.grammar().kindOf(token.symbol());

            if (!comments.isEmpty()) {
                switch (kind) {
                    case COMMENT_START -> comments.add(token);
                    case COMMENT_END -> comments.remove(comments.size() - 1);
                    case EOF -> {
                        Token start = comments.get(comments.size() - 1);
                        comments.clear();
                        return fail(LexStatus.COMMENT_ERROR, start);
                    }
                    default -> { }
                }
                continue;
            }

            switch (kind) {
                case COMMENT_START -> {
                    if (trace != null) {
                        trace.write("Parse: skipping comment.");
                    }
                    comments.add(token);
                }
                case COMMENT_LINE -> skippingLine = true;
                case ERROR -> {
                    return fail(LexStatus.LEXICAL_ERROR, token);
                }
                case WHITE_SPACE -> { }
                case NON_TERMINAL -> {
                    if (trace != null) {
                        trace.write("Error: tokenizer returned SYMBOLNONTERMINAL '" + token.data() + "'.");
                    }
                    return fail(LexStatus.TOKEN_ERROR, token);
                }
                default -> {
                    status = LexStatus.OK;
                    return token;
                }
            }
        }
    }

    /**
     * Terminals until EOF (not yielded), an error or, when streaming, the end of the fed input. Afterwards
     * {@link #status()} tells which of those happened; iterating again continues.
     */
    @Override
    public Iterator<Token> iterator() {
        return new Iterator<>() {
            private Token pending;

            @Override
            public boolean hasNext() {
                if (pending == null) {
                    Token token = Lexer.this.next();
                    if (token != null && status == LexStatus.OK && tables.grammar().kindOf(token.symbol()) != SymbolKind.EOF) {
                        pending = token;
                    }
                }
                return pending != null;
            }

            @Override
            public Token next() {
                if (!hasNext()) {
                    throw new NoSuchElementException();
                }
                Token token = pending;
                pending = null;
                return token;
            }
        };
    }

    private Token fail(LexStatus failure, Token token) {
        status = failure;
        errorToken = token;
        return token;
    }
}
