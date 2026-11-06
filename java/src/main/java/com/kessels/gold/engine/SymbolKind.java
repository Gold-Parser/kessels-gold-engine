// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** Kind of a grammar symbol (numeric values match the C SYMBOL* defines). */
public enum SymbolKind {
    NON_TERMINAL(0), TERMINAL(1), WHITE_SPACE(2), EOF(3),
    COMMENT_START(4), COMMENT_END(5), COMMENT_LINE(6), ERROR(7);

    private final int value;

    SymbolKind(int value) { this.value = value; }

    public int value() { return value; }

    /** Returns the constant with the given numeric value (GOLD template output). */
    public static SymbolKind of(int value) {
        for (SymbolKind candidate : values()) {
            if (candidate.value == value) {
                return candidate;
            }
        }
        throw new IllegalArgumentException("Unknown SymbolKind value: " + value);
    }
}
