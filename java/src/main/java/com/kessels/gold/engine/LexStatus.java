// Lexer-only and chunked access to the tokenizer; added on top of the Kessels engine port.
package com.kessels.gold.engine;

/** Outcome of the last {@link Lexer#next()} call. */
public enum LexStatus {
    /** A terminal, or the EOF token once the input is complete. */
    OK("Ok"),
    /** Chunked input: call feed() or finish(), then next() again. */
    NEED_MORE("NeedMore"),
    /** The token is the unrecognised character. */
    LEXICAL_ERROR("LexicalError"),
    /** The tables produced a non-terminal (corrupt grammar). */
    TOKEN_ERROR("TokenError"),
    /** End of input inside a block comment; the token is the innermost comment start. */
    COMMENT_ERROR("CommentError");

    private final String displayName;

    LexStatus(String displayName) {
        this.displayName = displayName;
    }

    /** CamelCase name, e.g. {@code LexicalError}. */
    public String displayName() { return displayName; }
}
