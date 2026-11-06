// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** Longest-match DFA scanner (C: RetrieveToken / ReadString) that also tracks line and column. */
public final class DfaTokenizer {
    private final Grammar grammar;
    private final Utf16Text text;
    private int position;
    private int line = 1;
    private int column = 1;

    public DfaTokenizer(Grammar grammar, Utf16Text text) {
        this.grammar = grammar;
        this.text = text;
    }

    public int line() { return line; }

    public int column() { return column; }

    /** Scans the next terminal. EOF has symbol 0 and no data; unknown input yields a 1-unit Error token. */
    public Token nextToken() {
        int startLine = line;
        int startColumn = column;
        int length = text.length();
        if (position >= length) {
            return Token.terminal(Grammar.EOF_SYMBOL, null, startLine, startColumn);
        }

        DfaState[] states = grammar.dfaStates();
        int dfa = grammar.initialDfaState();
        int scanned = 0;
        int acceptDfa = -1;
        int acceptLength = 0;
        while (position + scanned < length) {
            DfaState current = states[dfa];
            if (current.isAccepting()) {
                acceptDfa = dfa;
                acceptLength = scanned;
            }
            DfaEdge edge = current.findEdge(text.at(position + scanned));
            if (edge == null) {
                break;
            }
            dfa = edge.targetState();
            scanned++;
        }

        if (states[dfa].isAccepting()) {
            return read(states[dfa].acceptSymbol(), scanned, startLine, startColumn);
        }
        if (acceptDfa >= 0) {
            return read(states[acceptDfa].acceptSymbol(), acceptLength, startLine, startColumn);
        }
        return read(Grammar.ERROR_SYMBOL, 1, startLine, startColumn);
    }

    /** Skips the rest of the current line including its terminator (after a line-comment symbol). */
    public void skipLineComment() {
        int length = text.length();
        while (position < length && text.at(position) != '\r' && text.at(position) != '\n') {
            position++;
        }
        if (position < length && text.at(position) == '\r') {
            position++;
        }
        if (position < length && text.at(position) == '\n') {
            position++;
        }
        line++;
        column = 1;
    }

    private Token read(int symbol, int count, int startLine, int startColumn) {
        int length = text.length();
        int start = position;
        for (int i = 0; i < count; i++) {
            char unit = text.at(position);
            if (unit == '\r' && position + 1 < length && text.at(position + 1) != '\n') {
                line++;
                column = 0;
            }
            if (unit == '\n') {
                line++;
                column = 0;
            }
            position++;
            column++;
        }
        return Token.terminal(symbol, text.slice(start, count), startLine, startColumn);
    }
}
