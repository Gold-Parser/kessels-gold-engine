// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

import java.util.List;

/**
 * Per-parse options. {@code trace} may be null (tracing off). {@code syncTokens} are names of terminals to
 * resynchronize on after a syntax error (error recovery); empty = stop at the first error. {@code maxErrors}
 * stops a recovering parse after that many errors. Unknown names make {@link Parser#parse} throw
 * {@link IllegalArgumentException}.
 */
public record ParserOptions(boolean trimReductions, ParseTrace trace, List<String> syncTokens, int maxErrors) {
    public ParserOptions {
        syncTokens = syncTokens == null ? List.of() : List.copyOf(syncTokens);
    }

    public ParserOptions(boolean trimReductions, ParseTrace trace) {
        this(trimReductions, trace, List.of(), 100);
    }

    public static ParserOptions defaults() {
        return new ParserOptions(false, null);
    }

    public ParserOptions withTrimReductions(boolean value) {
        return new ParserOptions(value, trace, syncTokens, maxErrors);
    }

    public ParserOptions withTrace(ParseTrace value) {
        return new ParserOptions(trimReductions, value, syncTokens, maxErrors);
    }

    public ParserOptions withSyncTokens(String... names) {
        return new ParserOptions(trimReductions, trace, List.of(names), maxErrors);
    }

    public ParserOptions withMaxErrors(int value) {
        return new ParserOptions(trimReductions, trace, syncTokens, value);
    }
}
