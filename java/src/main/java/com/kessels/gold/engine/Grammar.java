// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** Immutable GOLD grammar tables. {@code caseSensitive} is kept for parity but unused by the engine, as in C. */
public record Grammar(
        boolean caseSensitive,
        int initialSymbol,
        int initialDfaState,
        int initialLalrState,
        Symbol[] symbols,
        Rule[] rules,
        DfaState[] dfaStates,
        LalrState[] lalrStates) {

    /** Symbol index 0 is EOF by GOLD convention. */
    public static final int EOF_SYMBOL = 0;
    /** Symbol index 1 is Error by GOLD convention. */
    public static final int ERROR_SYMBOL = 1;

    public SymbolKind kindOf(int symbol) { return symbols[symbol].kind(); }

    public String nameOf(int symbol) { return symbols[symbol].name(); }
}
