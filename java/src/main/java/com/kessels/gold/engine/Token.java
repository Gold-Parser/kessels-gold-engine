// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

import java.util.Arrays;
import java.util.Collections;
import java.util.List;

/**
 * Parser output node: a terminal (reductionRule == -1) or a reduction with children.
 *
 * <p>{@link #line()}/{@link #column()} are 1-based and mark the first unit. {@link #offset()}/{@link #endOffset()}
 * are UTF-16 code-unit indexes from the start of the input (end exclusive); {@link #endLine()}/{@link #endColumn()}
 * is the position just after the last unit. A reduction spans its first to its last child (an empty reduction sits
 * at the lookahead).
 */
public final class Token {
    public static final int TERMINAL_RULE = -1;
    private static final Token[] NO_CHILDREN = new Token[0];

    private final int reductionRule;
    private final Token[] children;
    private final CharSequence data;
    private int symbol;
    private int line;
    private int column;
    private int offset;
    private int endLine;
    private int endColumn;
    private int endOffset;

    private Token(int reductionRule, Token[] children, int symbol, CharSequence data, int line, int column) {
        this.reductionRule = reductionRule;
        this.children = children;
        this.symbol = symbol;
        this.data = data;
        this.line = line;
        this.column = column;
    }

    /** A terminal without span information (the end position equals the start). */
    public static Token terminal(int symbol, CharSequence data, int line, int column) {
        return terminal(symbol, data, line, column, 0, line, column, 0);
    }

    public static Token terminal(int symbol, CharSequence data, int line, int column, int offset,
                                 int endLine, int endColumn, int endOffset) {
        Token token = new Token(TERMINAL_RULE, NO_CHILDREN, symbol, data, line, column);
        token.offset = offset;
        token.endLine = endLine;
        token.endColumn = endColumn;
        token.endOffset = endOffset;
        return token;
    }

    /** A reduction that initially sits at the lookahead (an empty reduction keeps that position). */
    static Token reduction(int rule, int symbol, int childCount, int line, int column, int offset) {
        Token token = new Token(rule, new Token[childCount], symbol, null, line, column);
        token.offset = offset;
        token.endLine = line;
        token.endColumn = column;
        token.endOffset = offset;
        return token;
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

    /** UTF-16 code-unit index of the first unit. */
    public int offset() { return offset; }

    /** Line of the position just after the last unit. */
    public int endLine() { return endLine; }

    /** Column of the position just after the last unit. */
    public int endColumn() { return endColumn; }

    /** UTF-16 code-unit index just after the last unit. */
    public int endOffset() { return endOffset; }

    void setSymbol(int symbol) { this.symbol = symbol; }

    void setChild(int index, Token child) { children[index] = child; }

    void setStart(Token first) {
        this.line = first.line;
        this.column = first.column;
        this.offset = first.offset;
    }

    void setEnd(Token last) {
        this.endLine = last.endLine;
        this.endColumn = last.endColumn;
        this.endOffset = last.endOffset;
    }
}
