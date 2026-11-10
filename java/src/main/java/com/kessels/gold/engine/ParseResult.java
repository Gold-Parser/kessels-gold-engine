// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

import java.util.List;

/**
 * Result of a parse. {@code token} is the root on success, the offending token on error (may be null).
 * {@code lalrStack} (SYNTAX_ERROR only) is the LALR state stack, bottom to top, before the failing token
 * caused any reduction; see {@link Diagnostics#exactExpectedSymbols}.
 *
 * <p>Error recovery ({@link ParserOptions#syncTokens()}): {@code errors} lists every error found, in input order,
 * each as a ParseResult of its own (so {@link Diagnostics#formatError} works on it); status/token/lalrState/lalrStack
 * describe the first error. {@code tree} is the parse tree when the input was parsed to the end (also after recovered
 * errors), otherwise null. {@code truncated} is true when parsing stopped because maxErrors was reached.
 * Without recovery {@code errors} is empty and {@code tree} is null.
 */
public record ParseResult(ParseStatus status, Token token, int lalrState, int[] lalrStack,
                          List<ParseResult> errors, Token tree, boolean truncated) {
    public ParseResult {
        errors = errors == null ? List.of() : List.copyOf(errors);
    }

    public ParseResult(ParseStatus status, Token token, int lalrState, int[] lalrStack) {
        this(status, token, lalrState, lalrStack, List.of(), null, false);
    }

    public ParseResult(ParseStatus status, Token token, int lalrState) {
        this(status, token, lalrState, new int[0]);
    }

    public static ParseResult of(ParseStatus status, Token token) {
        return new ParseResult(status, token, -1, new int[0]);
    }

    public boolean isAccepted() { return status == ParseStatus.ACCEPT; }
}
