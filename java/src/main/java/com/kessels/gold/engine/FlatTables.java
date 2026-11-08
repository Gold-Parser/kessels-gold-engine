// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

import java.util.Arrays;

/**
 * Cache-friendly copy of the DFA and LALR tables, compiled once from a {@link Grammar} (see docs/PERFORMANCE.md).
 * The public Grammar types stay the source of truth; lookups give exactly the same answers as scanning them.
 */
public final class FlatTables {
    /** Code units below this value use the per-state lookup row; others scan the edges. */
    private static final int ASCII_LIMIT = 256;
    /** Dense LALR tables are used up to this many (state x symbol) cells; bigger grammars scan the action lists. */
    private static final int MAX_DENSE_LALR_CELLS = 4_000_000;

    public static final int KIND_SHIFT = 1;
    public static final int KIND_REDUCE = 2;
    public static final int KIND_GOTO = 3;
    public static final int KIND_ACCEPT = 4;

    private final Grammar grammar;
    private final int[] dfaAscii;
    private final int[] dfaAccept;
    private final int symbolCount;
    private final int[] lalrDense;

    /** The grammar these tables were compiled from. */
    public Grammar grammar() { return grammar; }

    public FlatTables(Grammar grammar) {
        this.grammar = grammar;
        DfaState[] states = grammar.dfaStates();
        dfaAscii = new int[states.length * ASCII_LIMIT];
        Arrays.fill(dfaAscii, -1);
        dfaAccept = new int[states.length];
        for (int state = 0; state < states.length; state++) {
            dfaAccept[state] = states[state].acceptSymbol();
            for (DfaEdge edge : states[state].edges()) { // first matching edge wins, like the scan
                for (int unit = 0; unit < ASCII_LIMIT; unit++) {
                    int cell = state * ASCII_LIMIT + unit;
                    if (dfaAscii[cell] < 0 && edge.characterSet().contains((char) unit)) {
                        dfaAscii[cell] = edge.targetState();
                    }
                }
            }
        }

        symbolCount = grammar.symbols().length;
        LalrState[] lalr = grammar.lalrStates();
        if ((long) lalr.length * symbolCount <= MAX_DENSE_LALR_CELLS) {
            lalrDense = new int[lalr.length * symbolCount];
            for (int state = 0; state < lalr.length; state++) {
                for (LalrAction action : lalr[state].actions()) {
                    int cell = state * symbolCount + action.entry();
                    if (lalrDense[cell] == 0) { // first action wins
                        lalrDense[cell] = encode(action);
                    }
                }
            }
        } else {
            lalrDense = null;
        }
    }

    private static int encode(LalrAction action) {
        return (action.target() << 3) | action.kind().value();
    }

    public int initialDfaState() { return grammar.initialDfaState(); }

    /** Next DFA state for a code unit, or -1. */
    public int dfaNext(int state, char unit) {
        if (unit < ASCII_LIMIT) {
            return dfaAscii[state * ASCII_LIMIT + unit];
        }
        DfaEdge edge = grammar.dfaStates()[state].findEdge(unit);
        return edge == null ? -1 : edge.targetState();
    }

    /** Accepting symbol of a DFA state, or -1. */
    public int dfaAccept(int state) { return dfaAccept[state]; }

    /**
     * First action of {@code state} for {@code symbol} as {@code (target << 3) | kind}, or 0 when there is none
     * (same answer as scanning {@link LalrState#actions()} in order).
     */
    public int lalrCell(int state, int symbol) {
        if (lalrDense != null) {
            return lalrDense[state * symbolCount + symbol];
        }
        LalrAction action = grammar.lalrStates()[state].findAction(symbol);
        return action == null ? 0 : encode(action);
    }
}
