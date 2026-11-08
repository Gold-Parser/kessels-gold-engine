// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** Longest-match DFA scanner (C: RetrieveToken / ReadString) that also tracks line and column. */
public final class DfaTokenizer {
    private final FlatTables tables;
    private final Utf16Text text;
    private final int base;
    private int position;
    private int line;
    private int column;
    private boolean complete;

    /** Compiles the flat tables itself; prefer the overload below when scanning many texts. */
    public DfaTokenizer(Grammar grammar, Utf16Text text) {
        this(new FlatTables(grammar), text);
    }

    public DfaTokenizer(FlatTables tables, Utf16Text text) {
        this(tables, text, 1, 1, 0, true);
    }

    /**
     * Continues a chunked input: {@code line}, {@code column} and {@code offset} give the position of the first
     * unit of {@code text}. With {@code complete == false} more input may follow, so a token touching the end of
     * {@code text} is not decided yet and {@link #nextToken()} returns {@code null}.
     */
    public DfaTokenizer(FlatTables tables, Utf16Text text, int line, int column, int offset, boolean complete) {
        this.tables = tables;
        this.text = text;
        this.line = line;
        this.column = column;
        this.base = offset;
        this.complete = complete;
    }

    public int line() { return line; }

    public int column() { return column; }

    /** Absolute index (UTF-16 units) of the next unit to read. */
    public int offset() { return base + position; }

    /** Declares that no more input follows (see the constructor). */
    public void setComplete() { complete = true; }

    public boolean isComplete() { return complete; }

    /** The units that have not been consumed yet (a zero-copy view). */
    public CharSequence remaining() { return text.slice(position, text.length() - position); }

    /**
     * Scans the next terminal. EOF has symbol 0 and no data; unknown input yields a 1-unit Error token.
     * Returns {@code null} when a chunked input must grow before the token can be decided.
     */
    public Token nextToken() {
        int startLine = line;
        int startColumn = column;
        int length = text.length();
        if (position >= length) {
            return complete
                    ? Token.terminal(Grammar.EOF_SYMBOL, null, startLine, startColumn, offset(), startLine, startColumn, offset())
                    : null;
        }

        int dfa = tables.initialDfaState();
        int scanned = 0;
        int acceptDfa = -1;
        int acceptLength = 0;
        while (position + scanned < length) {
            if (tables.dfaAccept(dfa) >= 0) {
                acceptDfa = dfa;
                acceptLength = scanned;
            }
            int next = tables.dfaNext(dfa, text.at(position + scanned));
            if (next < 0) {
                break;
            }
            dfa = next;
            scanned++;
        }

        if (!complete && position + scanned >= length) {
            return null; // the match might still grow
        }
        if (tables.dfaAccept(dfa) >= 0) {
            return read(tables.dfaAccept(dfa), scanned, startLine, startColumn);
        }
        if (acceptDfa >= 0) {
            return read(tables.dfaAccept(acceptDfa), acceptLength, startLine, startColumn);
        }
        return read(Grammar.ERROR_SYMBOL, 1, startLine, startColumn);
    }

    /**
     * Skips the rest of the current line including its terminator (after a line-comment symbol). Returns false
     * when a chunked input ended before the line break (or right after a CR that might be followed by an LF);
     * the units seen so far are consumed and the call is repeated after more input arrived.
     */
    public boolean skipLineComment() {
        int length = text.length();
        while (position < length && text.at(position) != '\r' && text.at(position) != '\n') {
            position++;
        }
        if (!complete && (position >= length || (text.at(position) == '\r' && position + 1 >= length))) {
            return false;
        }
        if (position < length && text.at(position) == '\r') {
            position++;
        }
        if (position < length && text.at(position) == '\n') {
            position++;
        }
        line++;
        column = 1;
        return true;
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
        return Token.terminal(symbol, text.slice(start, count), startLine, startColumn, base + start, line, column,
                base + position);
    }
}
