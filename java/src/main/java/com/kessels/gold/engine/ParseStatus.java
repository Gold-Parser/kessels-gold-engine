// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** Outcome of a parse (numeric values match the C PARSE* defines). */
public enum ParseStatus {
    ACCEPT(0), LEXICAL_ERROR(1), TOKEN_ERROR(2), SYNTAX_ERROR(3), COMMENT_ERROR(4), MEMORY_ERROR(5);

    private final int value;

    ParseStatus(int value) { this.value = value; }

    public int value() { return value; }

    /** Returns the constant with the given numeric value (GOLD template output). */
    public static ParseStatus of(int value) {
        for (ParseStatus candidate : values()) {
            if (candidate.value == value) {
                return candidate;
            }
        }
        throw new IllegalArgumentException("Unknown ParseStatus value: " + value);
    }
}
