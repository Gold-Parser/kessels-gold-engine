// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** Kind of an LALR action (numeric values match the C ACTION* defines). */
public enum ActionKind {
    SHIFT(1), REDUCE(2), GOTO(3), ACCEPT(4);

    private final int value;

    ActionKind(int value) { this.value = value; }

    public int value() { return value; }

    /** Returns the constant with the given numeric value (GOLD template output). */
    public static ActionKind of(int value) {
        for (ActionKind candidate : values()) {
            if (candidate.value == value) {
                return candidate;
            }
        }
        throw new IllegalArgumentException("Unknown ActionKind value: " + value);
    }
}
