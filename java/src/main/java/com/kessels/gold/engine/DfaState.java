// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** Grammar.DfaArray[] item. {@code acceptSymbol} is -1 when the state is not accepting. */
public record DfaState(int acceptSymbol, DfaEdge[] edges) {
    public boolean isAccepting() { return acceptSymbol >= 0; }

    /** First edge whose character set contains {@code unit}, or null. */
    public DfaEdge findEdge(char unit) {
        for (DfaEdge edge : edges) {
            if (edge.characterSet().contains(unit)) {
                return edge;
            }
        }
        return null;
    }
}
