// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** Per-parse options. {@code trace} may be null (tracing off). */
public record ParserOptions(boolean trimReductions, ParseTrace trace) {
    public static ParserOptions defaults() {
        return new ParserOptions(false, null);
    }

    public ParserOptions withTrimReductions(boolean value) {
        return new ParserOptions(value, trace);
    }

    public ParserOptions withTrace(ParseTrace value) {
        return new ParserOptions(trimReductions, value);
    }
}
