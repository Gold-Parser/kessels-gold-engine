package com.kessels.gold.engine;

import java.util.List;

/**
 * Structured error (see docs/DIAGNOSTICS.md): the data step of {@link Diagnostics#formatError}. {@code range},
 * {@code found} and {@code label} are {@code null} without a token; {@code expected} holds terminal names (EOF is
 * "EOF") and is empty unless the error is a syntax error. Render it with {@link Diagnostics#renderText},
 * {@link Diagnostics#renderJson} or {@link Diagnostics#renderLsp}.
 *
 * @param hints suggestions such as "did you mean"
 * @param code syntax-error, lexical-error, tokenizer-error, comment-error or memory-error
 */
public record Diagnostic(String severity, String code, String message, String label, String source, Range range,
                         Found found, List<String> expected, List<Hint> hints) {
    /** A position: {@code offset} is a UTF-16 code-unit index; {@code line} and {@code column} are 1-based. */
    public record Position(int offset, int line, int column) { }

    /** Half-open range of the offending token. */
    public record Range(Position start, Position end) { }

    /** A suggestion: {@code kind} is "did-you-mean"; {@code replacement} would replace the diagnostic's range. */
    public record Hint(String kind, String message, String replacement) { }

    /** The token that was found; {@code text} is {@code null} at the end of input. */
    public record Found(String symbol, String text) { }
}
