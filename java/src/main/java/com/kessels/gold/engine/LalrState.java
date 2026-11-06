// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** Grammar.LalrArray[] item. */
public record LalrState(LalrAction[] actions) {
    /** First action registered for {@code symbol}, or null. */
    public LalrAction findAction(int symbol) {
        for (LalrAction action : actions) {
            if (action.entry() == symbol) {
                return action;
            }
        }
        return null;
    }
}
