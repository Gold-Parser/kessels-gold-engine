// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** LALR(1) action-table walker with its parse stack (C: ParseToken, made iterative). */
public final class LalrMachine {
    /** Outcome of {@link #feed(Token)}. */
    public enum Result { SHIFT, GOTO, ACCEPT, SYNTAX_ERROR }

    private final Grammar grammar;
    private final boolean trimReductions;
    private final ParseTrace trace;
    private int state;
    private Token[] tokens = new Token[64];
    private int[] statesBeforeShift = new int[64];
    private int depth;

    public LalrMachine(Grammar grammar, boolean trimReductions, ParseTrace trace) {
        this.grammar = grammar;
        this.trimReductions = trimReductions;
        this.trace = trace;
        this.state = grammar.initialLalrState();
    }

    public int state() { return state; }

    /** Token on top of the parse stack, or null when the stack is empty. */
    public Token top() { return depth == 0 ? null : tokens[depth - 1]; }

    public Result feed(Token input) {
        while (true) {
            LalrAction action = grammar.lalrStates()[state].findAction(input.symbol());
            if (action == null) {
                emit("LALR Syntax error: symbol " + input.symbol() + " not found in LALR table " + state + ".");
                return Result.SYNTAX_ERROR;
            }
            switch (action.kind()) {
                case ACCEPT:
                    emit("LALR Accept: Target=" + action.target());
                    return Result.ACCEPT;
                case SHIFT:
                case GOTO:
                    return advance(input, action);
                case REDUCE:
                    if (!reduce(input, action.target())) {
                        return Result.SYNTAX_ERROR;
                    }
                    break;
                default:
                    return Result.SYNTAX_ERROR;
            }
        }
    }

    private Result advance(Token token, LalrAction action) {
        int previous = state;
        state = action.target();
        boolean shift = action.kind() == ActionKind.SHIFT;
        emit((shift ? "LALR Shift: Lalr=" : "LALR Goto: Lalr=") + state);
        push(token, previous);
        return shift ? Result.SHIFT : Result.GOTO;
    }

    /** Applies the goto for a non-terminal token; false when the tables have no such action. */
    private boolean stepNonTerminal(Token token) {
        LalrAction action = grammar.lalrStates()[state].findAction(token.symbol());
        if (action == null || (action.kind() != ActionKind.GOTO && action.kind() != ActionKind.SHIFT)) {
            return false;
        }
        advance(token, action);
        return true;
    }

    private boolean reduce(Token input, int ruleIndex) {
        Rule rule = grammar.rules()[ruleIndex];
        emit("LALR Reduce: Lalr=" + state + " TargetRule=" + describe(rule.head()) + " ==> " + rule.description());
        int[] symbols = rule.symbols();

        if (trimReductions && symbols.length == 1 && grammar.kindOf(symbols[0]) == SymbolKind.NON_TERMINAL) {
            emit("LALR TrimReduction.");
            if (depth == 0) {
                return false;
            }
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
        Token reduction = Token.reduction(ruleIndex, rule.head(), count, input.line(), input.column());
        for (int i = count; i > 0; i--) {
            depth--;
            Token popped = tokens[depth];
            int poppedState = statesBeforeShift[depth];
            tokens[depth] = null;
            tracePop(popped, symbols[i - 1], poppedState);
            reduction.setChild(i - 1, popped);
            state = poppedState;
            reduction.setPosition(popped.line(), popped.column());
        }
        emit("Calling Lalr 1: Lalr=" + state + " Symbol=" + describe(rule.head()));
        if (!stepNonTerminal(reduction)) {
            return false;
        }
        emit("Calling Lalr 2: Lalr=" + state + " Symbol=" + describe(input.symbol()));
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
