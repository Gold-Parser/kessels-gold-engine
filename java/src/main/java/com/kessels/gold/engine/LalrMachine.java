// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** LALR(1) action-table walker with its parse stack (C: ParseToken, made iterative). */
public final class LalrMachine {
    /** Outcome of {@link #feed(Token)}. */
    public enum Result { SHIFT, GOTO, ACCEPT, SYNTAX_ERROR }

    private final Grammar grammar;
    private final FlatTables tables;
    private final boolean trimReductions;
    private final ParseTrace trace;
    private int state;
    private Token[] tokens = new Token[64];
    private int[] statesBeforeShift = new int[64];
    private int depth;
    // Journal for exact error reporting: while one token is fed, every pop below the stack height that
    // existed when feed() started is remembered (low = lowest height reached).
    private int startState;
    private int low;
    private int[] journal = new int[16];
    private int journalSize;

    public LalrMachine(FlatTables tables, Grammar grammar, boolean trimReductions, ParseTrace trace) {
        this.tables = tables;
        this.grammar = grammar;
        this.trimReductions = trimReductions;
        this.trace = trace;
        this.state = grammar.initialLalrState();
        this.startState = state;
    }

    /**
     * LALR state stack (bottom to top, ending with the current state) as it was when the last
     * {@link #feed(Token)} started, i.e. before that token triggered any reductions.
     */
    public int[] errorStack() {
        int[] states = new int[low + journalSize + 1];
        System.arraycopy(statesBeforeShift, 0, states, 0, low);
        for (int i = 0; i < journalSize; i++) {
            states[low + i] = journal[journalSize - 1 - i];
        }
        states[states.length - 1] = startState;
        return states;
    }

    /**
     * Dry run: would terminal {@code symbol} be accepted from this state stack? Works on a copy of
     * {@code states} (bottom to top); only states are needed, no tokens.
     */
    public static boolean accepts(Grammar grammar, int[] states, int symbol) {
        int[] stack = java.util.Arrays.copyOf(states, states.length + 16);
        int size = states.length;
        for (int guard = 0; guard < 10_000; guard++) { // guards against cyclic (malformed) tables
            LalrAction action = findAction(grammar, stack[size - 1], symbol);
            if (action == null) {
                return false;
            }
            if (action.kind() != ActionKind.REDUCE) {
                return true; // shift or accept
            }
            Rule rule = grammar.rules()[action.target()];
            int count = rule.symbols().length;
            if (size <= count) {
                return false;
            }
            size -= count;
            LalrAction go = findAction(grammar, stack[size - 1], rule.head());
            if (go == null || (go.kind() != ActionKind.SHIFT && go.kind() != ActionKind.GOTO)) {
                return false;
            }
            if (size == stack.length) {
                stack = java.util.Arrays.copyOf(stack, size * 2);
            }
            stack[size++] = go.target();
        }
        return false;
    }

    private static LalrAction findAction(Grammar grammar, int state, int symbol) {
        for (LalrAction action : grammar.lalrStates()[state].actions()) {
            if (action.entry() == symbol) {
                return action;
            }
        }
        return null;
    }

    public int state() { return state; }

    // -- error recovery ----------------------------------------------------

    /** Number of entries on the parse stack. */
    public int height() { return depth; }

    /**
     * Dry run: would terminal {@code symbol} be accepted if the stack were cut to {@code height} entries?
     * Reductions are followed on a virtual stack; nothing is changed.
     */
    public boolean acceptsAt(int height, int symbol) {
        int[] extra = new int[16];
        int extraSize = 0;
        int base = height;
        for (int guard = 0; guard < 10_000; guard++) { // guards against cyclic (malformed) tables
            int top = extraSize > 0 ? extra[extraSize - 1] : stateAt(base);
            int cell = tables.lalrCell(top, symbol);
            if (cell == 0) {
                return false;
            }
            if ((cell & 7) != FlatTables.KIND_REDUCE) {
                return true; // shift or accept
            }
            Rule rule = grammar.rules()[cell >> 3];
            int pops = rule.symbols().length;
            while (pops > 0 && extraSize > 0) {
                extraSize--;
                pops--;
            }
            if (pops > base) {
                return false;
            }
            base -= pops;
            int go = tables.lalrCell(extraSize > 0 ? extra[extraSize - 1] : stateAt(base), rule.head());
            int kind = go & 7;
            if (go == 0 || (kind != FlatTables.KIND_SHIFT && kind != FlatTables.KIND_GOTO)) {
                return false;
            }
            if (extraSize == extra.length) {
                extra = java.util.Arrays.copyOf(extra, extraSize * 2);
            }
            extra[extraSize++] = go >> 3;
        }
        return false;
    }

    private int stateAt(int index) { return index < depth ? statesBeforeShift[index] : state; }

    /** Pops the parse stack down to {@code height} entries (the discarded tokens are dropped). */
    public void truncate(int height) {
        if (height < depth) {
            state = statesBeforeShift[height];
            for (int i = height; i < depth; i++) {
                tokens[i] = null;
            }
            depth = height;
        }
    }

    /** Token on top of the parse stack, or null when the stack is empty. */
    public Token top() { return depth == 0 ? null : tokens[depth - 1]; }

    public Result feed(Token input) {
        startState = state;
        low = depth;
        journalSize = 0;
        while (true) {
            int cell = tables.lalrCell(state, input.symbol());
            if (cell == 0) {
                if (trace != null) {
                    emit("LALR Syntax error: symbol " + input.symbol() + " not found in LALR table " + state + ".");
                }
                return Result.SYNTAX_ERROR;
            }
            int target = cell >> 3;
            switch (cell & 7) {
                case FlatTables.KIND_ACCEPT:
                    if (trace != null) {
                        emit("LALR Accept: Target=" + target);
                    }
                    return Result.ACCEPT;
                case FlatTables.KIND_SHIFT:
                    return advance(input, target, true);
                case FlatTables.KIND_GOTO:
                    return advance(input, target, false);
                case FlatTables.KIND_REDUCE:
                    if (!reduce(input, target)) {
                        return Result.SYNTAX_ERROR;
                    }
                    break;
                default:
                    return Result.SYNTAX_ERROR;
            }
        }
    }

    private Result advance(Token token, int target, boolean shift) {
        int previous = state;
        state = target;
        if (trace != null) {
            emit((shift ? "LALR Shift: Lalr=" : "LALR Goto: Lalr=") + state);
        }
        push(token, previous);
        return shift ? Result.SHIFT : Result.GOTO;
    }

    /** Applies the goto for a non-terminal token; false when the tables have no such action. */
    private boolean stepNonTerminal(Token token) {
        int cell = tables.lalrCell(state, token.symbol());
        int kind = cell & 7;
        if (cell == 0 || (kind != FlatTables.KIND_GOTO && kind != FlatTables.KIND_SHIFT)) {
            return false;
        }
        advance(token, cell >> 3, kind == FlatTables.KIND_SHIFT);
        return true;
    }

    private boolean reduce(Token input, int ruleIndex) {
        Rule rule = grammar.rules()[ruleIndex];
        if (trace != null) {
            emit("LALR Reduce: Lalr=" + state + " TargetRule=" + describe(rule.head()) + " ==> " + rule.description());
        }
        int[] symbols = rule.symbols();

        if (trimReductions && symbols.length == 1 && grammar.kindOf(symbols[0]) == SymbolKind.NON_TERMINAL) {
            emit("LALR TrimReduction.");
            if (depth == 0) {
                return false;
            }
            journalPop();
            depth--;
            Token top = tokens[depth];
            tokens[depth] = null;
            state = statesBeforeShift[depth];
            top.setSymbol(rule.head());
            return stepNonTerminal(top);
        }

        int count = symbols.length;
        if (depth < count) {
            return false;
        }
        Token reduction = Token.reduction(ruleIndex, rule.head(), count, input.line(), input.column(), input.offset());
        for (int i = count; i > 0; i--) {
            journalPop();
            depth--;
            Token popped = tokens[depth];
            int poppedState = statesBeforeShift[depth];
            tokens[depth] = null;
            tracePop(popped, symbols[i - 1], poppedState);
            reduction.setChild(i - 1, popped);
            state = poppedState;
            if (i == count) {
                reduction.setEnd(popped);
            }
            reduction.setStart(popped);
        }
        if (trace != null) {
            emit("Calling Lalr 1: Lalr=" + state + " Symbol=" + describe(rule.head()));
        }
        if (!stepNonTerminal(reduction)) {
            return false;
        }
        if (trace != null) {
            emit("Calling Lalr 2: Lalr=" + state + " Symbol=" + describe(input.symbol()));
        }
        return true;
    }

    private void tracePop(Token popped, int ruleSymbol, int poppedState) {
        if (trace == null) {
            return;
        }
        String value = popped.data() != null ? " Value='" + popped.data() + "'" : "";
        trace.write("  + Symbol=" + describe(popped.symbol()) + " RuleSymbol=" + describe(ruleSymbol)
                + value + " Lalr=" + poppedState);
    }

    /** Remembers the state of the entry about to be popped when it lies below the lowest height so far. */
    private void journalPop() {
        if (depth <= low) {
            low = depth - 1;
            if (journalSize == journal.length) {
                journal = java.util.Arrays.copyOf(journal, journalSize * 2);
            }
            journal[journalSize++] = statesBeforeShift[depth - 1];
        }
    }

    private void push(Token token, int stateBeforeShift) {
        if (depth == tokens.length) {
            tokens = java.util.Arrays.copyOf(tokens, depth * 2);
            statesBeforeShift = java.util.Arrays.copyOf(statesBeforeShift, depth * 2);
        }
        tokens[depth] = token;
        statesBeforeShift[depth] = stateBeforeShift;
        depth++;
    }

    private String describe(int symbol) { return grammar.nameOf(symbol) + "[" + symbol + "]"; }

    private void emit(String line) {
        if (trace != null) {
            trace.write(line);
        }
    }
}
