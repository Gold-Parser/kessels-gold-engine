// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/**
 * Result of a parse. {@code token} is the root on success, the offending token on error (may be null).
 * {@code lalrStack} (SYNTAX_ERROR only) is the LALR state stack, bottom to top, before the failing token
 * caused any reduction; see {@link Diagnostics#exactExpectedSymbols}.
 */
public record ParseResult(ParseStatus status, Token token, int lalrState, int[] lalrStack) {
    public ParseResult(ParseStatus status, Token token, int lalrState) {
        this(status, token, lalrState, new int[0]);
    }

    public static ParseResult of(ParseStatus status, Token token) {
        return new ParseResult(status, token, -1, new int[0]);
    }

    public boolean isAccepted() { return status == ParseStatus.ACCEPT; }
}
