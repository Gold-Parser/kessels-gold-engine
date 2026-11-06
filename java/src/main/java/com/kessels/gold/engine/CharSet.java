// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

import java.util.Arrays;

/** Sorted set of UTF-16 code units (replaces the C FindChar() helper). */
public final class CharSet {
    /** Below this size a linear scan beats a binary search. */
    private static final int LINEAR_LIMIT = 11;

    private final char[] units;

    public CharSet(String characters) {
        units = characters.toCharArray();
        Arrays.sort(units);
    }

    /** Builds a set from UTF-16 code unit values (GOLD template output); the order does not matter. */
    public static CharSet ofUnits(int... codeUnits) {
        StringBuilder characters = new StringBuilder(codeUnits.length);
        for (int unit : codeUnits) {
            characters.append((char) unit);
        }
        return new CharSet(characters.toString());
    }

    public int size() { return units.length; }

    public boolean contains(char unit) {
        if (units.length < LINEAR_LIMIT) {
            for (char candidate : units) {
                if (candidate == unit) {
                    return true;
                }
            }
            return false;
        }
        return Arrays.binarySearch(units, unit) >= 0;
    }
}
