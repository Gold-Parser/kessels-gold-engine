// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

import java.util.Arrays;
import java.util.Collections;
import java.util.List;

/** Parser output node: a terminal (reductionRule == -1) or a reduction with children. */
public final class Token {
    public static final int TERMINAL_RULE = -1;
    private static final Token[] NO_CHILDREN = new Token[0];

    private final int reductionRule;
    private final Token[] children;
    private final CharSequence data;
    private int symbol;
    private int line;
    private int column;

    private Token(int reductionRule, Token[] children, int symbol, CharSequence data, int line, int column) {
        this.reductionRule = reductionRule;
        this.children = children;
        this.symbol = symbol;
        this.data = data;
        this.line = line;
        this.column = column;
    }

    public static Token terminal(int symbol, CharSequence data, int line, int column) {
        return new Token(TERMINAL_RULE, NO_CHILDREN, symbol, data, line, column);
    }

    static Token reduction(int rule, int symbol, int childCount, int line, int column) {
        return new Token(rule, new Token[childCount], symbol, null, line, column);
    }

    public int reductionRule() { return reductionRule; }

    public boolean isReduction() { return reductionRule >= 0; }

    public List<Token> children() { return Collections.unmodifiableList(Arrays.asList(children)); }

    public int symbol() { return symbol; }

    /** Zero-copy view into the input text; null for reductions and EOF. */
    public CharSequence data() { return data; }

    /** Materialises {@link #data()} as a String (null when there is no data). */
    public String dataText() { return data == null ? null : data.toString(); }

    public int line() { return line; }

    public int column() { return column; }

    void setSymbol(int symbol) { this.symbol = symbol; }

    void setChild(int index, Token child) { children[index] = child; }

    void setPosition(int line, int column) {
        this.line = line;
        this.column = column;
    }
}
