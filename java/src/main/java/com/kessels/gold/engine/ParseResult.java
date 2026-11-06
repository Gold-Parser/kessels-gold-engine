// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** Result of a parse. {@code token} is the root on success, the offending token on error (may be null). */
public record ParseResult(ParseStatus status, Token token, int lalrState) {
    public static ParseResult of(ParseStatus status, Token token) {
        return new ParseResult(status, token, -1);
    }

    public boolean isAccepted() { return status == ParseStatus.ACCEPT; }
}
