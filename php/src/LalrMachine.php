<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** LALR(1) action-table walker with its parse stack (iterative form of ParseToken()). */
final class LalrMachine
{
    private int $state;

    /** @var list<array{0: Token, 1: int}> pairs of (token, state before shift) */
    private array $stack = [];

    private readonly FlatTables $tables;
    private readonly Grammar $grammar;

    /**
     * Journal for exact error reporting: while one token is fed, every pop below the stack height that
     * existed when feed() started is remembered ($low = lowest height reached).
     */
    private int $startState;
    private int $low = 0;

    /** @var list<int> */
    private array $journal = [];

    /** @param FlatTables|Grammar $tables compiled once per grammar (a plain Grammar is compiled here) */
    public function __construct(
        FlatTables|Grammar $tables,
        private readonly bool $trimReductions,
        private readonly ?ParseTrace $trace,
    ) {
        $this->tables = $tables instanceof FlatTables ? $tables : new FlatTables($tables);
        $this->grammar = $this->tables->grammar;
        $this->state = $this->grammar->initialLalrState;
        $this->startState = $this->state;
    }

    /**
     * LALR state stack (bottom to top, ending with the current state) as it was when the last feed()
     * started, i.e. before that token triggered any reductions.
     *
     * @return list<int>
     */
    public function errorStack(): array
    {
        $states = [];
        for ($i = 0; $i < $this->low; $i++) {
            $states[] = $this->stack[$i][1];
        }
        for ($i = count($this->journal) - 1; $i >= 0; $i--) {
            $states[] = $this->journal[$i];
        }
        $states[] = $this->startState;

        return $states;
    }

    /**
     * Dry run: would terminal $symbol be accepted from this state stack? Works on a copy of $states
     * (bottom to top); only states are needed, no tokens.
     *
     * @param list<int> $states
     */
    public static function accepts(Grammar $grammar, array $states, int $symbol): bool
    {
        for ($guard = 0; $guard < 10_000; $guard++) { // guards against cyclic (malformed) tables
            $action = self::findAction($grammar, $states[count($states) - 1], $symbol);
            if ($action === null) {
                return false;
            }
            if ($action->kind !== ActionKind::Reduce) {
                return true; // shift or accept
            }
            $rule = $grammar->rules[$action->target];
            $count = count($rule->symbols);
            if (count($states) <= $count) {
                return false;
            }
            array_splice($states, count($states) - $count);
            $goto = self::findAction($grammar, $states[count($states) - 1], $rule->head);
            if ($goto === null || ($goto->kind !== ActionKind::Shift && $goto->kind !== ActionKind::Goto)) {
                return false;
            }
            $states[] = $goto->target;
        }

        return false;
    }

    /** Number of entries on the parse stack. */
    public function height(): int
    {
        return count($this->stack);
    }

    /**
     * Dry run: would the terminal $symbol be accepted if the stack were cut to $height entries?
     * Reductions are followed on a virtual stack; nothing is changed.
     */
    public function acceptsAt(int $height, int $symbol): bool
    {
        $now = count($this->stack);
        $rules = $this->grammar->rules;
        $base = $height;
        $extra = [];
        for ($guard = 0; $guard < 10_000; $guard++) { // guards against cyclic (malformed) tables
            $top = $extra !== [] ? $extra[count($extra) - 1] : ($base < $now ? $this->stack[$base][1] : $this->state);
            $cell = $this->tables->lalrCell($top, $symbol);
            if ($cell === 0) {
                return false;
            }
            if (($cell & 7) !== 2) { // not a reduce: shift or accept
                return true;
            }
            $rule = $rules[$cell >> 3];
            $pops = count($rule->symbols);
            while ($pops > 0 && $extra !== []) {
                array_pop($extra);
                $pops--;
            }
            if ($pops > $base) {
                return false;
            }
            $base -= $pops;
            $below = $extra !== [] ? $extra[count($extra) - 1] : ($base < $now ? $this->stack[$base][1] : $this->state);
            $goto = $this->tables->lalrCell($below, $rule->head);
            if ($goto === 0 || ($goto & 7) !== 1 && ($goto & 7) !== 3) {
                return false;
            }
            $extra[] = $goto >> 3;
        }

        return false;
    }

    /** Pop the parse stack down to $height entries (the discarded tokens are dropped). */
    public function truncate(int $height): void
    {
        if ($height < count($this->stack)) {
            $this->state = $this->stack[$height][1];
            array_splice($this->stack, $height);
        }
    }

    private static function findAction(Grammar $grammar, int $state, int $symbol): ?LalrAction
    {
        foreach ($grammar->lalrStates[$state]->actions as $action) {
            if ($action->entry === $symbol) {
                return $action;
            }
        }

        return null;
    }

    /** Remembers the state of the entry about to be popped when it lies below the lowest height so far. */
    private function journalPop(): void
    {
        $height = count($this->stack);
        if ($height <= $this->low) {
            $this->low = $height - 1;
            $this->journal[] = $this->stack[$height - 1][1];
        }
    }

    public function state(): int
    {
        return $this->state;
    }

    /** Top of the parse stack, or null when empty. */
    public function top(): ?Token
    {
        return $this->stack === [] ? null : $this->stack[array_key_last($this->stack)][0];
    }

    /** Feeds one terminal and performs all resulting reductions. */
    public function feed(Token $input): LalrResult
    {
        $grammar = $this->grammar;
        $trace = $this->trace;
        $this->startState = $this->state;
        $this->low = count($this->stack);
        if ($this->journal !== []) {
            $this->journal = [];
        }
        while (true) {
            $cell = $this->tables->lalrCell($this->state, $input->symbol);
            if ($cell === 0) {
                $trace?->write("LALR Syntax error: symbol {$input->symbol} not found in LALR table {$this->state}.");

                return LalrResult::SyntaxError;
            }
            $kind = $cell & 7;
            $target = $cell >> 3;
            if ($kind === 4) { // ActionKind::Accept
                $trace?->write("LALR Accept: Target={$target}");

                return LalrResult::Accept;
            }
            if ($kind === 1 || $kind === 3) { // Shift or Goto
                return $this->step($input, $target, $kind === 1);
            }

            $rule = $grammar->rules[$target];
            if ($trace !== null) {
                $head = $grammar->symbols[$rule->head]->name;
                $trace->write("LALR Reduce: Lalr={$this->state} TargetRule={$head}[{$rule->head}] ==> {$rule->description}");
            }

            if (
                $this->trimReductions
                && count($rule->symbols) === 1
                && $grammar->symbols[$rule->symbols[0]]->kind === SymbolKind::NonTerminal
            ) {
                $trace?->write('LALR TrimReduction.');
                if ($this->stack === []) {
                    return LalrResult::SyntaxError;
                }
                $this->journalPop();
                $popped = array_pop($this->stack);
                [$token, $this->state] = $popped;
                $token->symbol = $rule->head;
                if ($this->stepNonTerminal($token) === LalrResult::SyntaxError) {
                    return LalrResult::SyntaxError;
                }
                continue;
            }

            $count = count($rule->symbols);
            $reduction = new Token($target, array_fill(0, $count, $input), $rule->head, null, $input->line, $input->column,
                $input->offset, $input->line, $input->column, $input->offset);
            for ($i = $count; $i > 0; $i--) {
                if ($this->stack === []) {
                    return LalrResult::SyntaxError;
                }
                $this->journalPop();
                $popped = array_pop($this->stack);
                [$token, $poppedState] = $popped;
                if ($trace !== null) {
                    $this->tracePop($token, $rule->symbols[$i - 1], $poppedState);
                }
                $reduction->children[$i - 1] = $token;
                $this->state = $poppedState;
                if ($i === $count) {
                    $reduction->endLine = $token->endLine;
                    $reduction->endColumn = $token->endColumn;
                    $reduction->endOffset = $token->endOffset;
                }
                $reduction->line = $token->line;
                $reduction->column = $token->column;
                $reduction->offset = $token->offset;
            }
            if ($trace !== null) {
                $trace->write("Calling Lalr 1: Lalr={$this->state} Symbol={$head}[{$rule->head}]");
            }
            if ($this->stepNonTerminal($reduction) === LalrResult::SyntaxError) {
                return LalrResult::SyntaxError;
            }
            if ($trace !== null) {
                $name = $grammar->symbols[$input->symbol]->name;
                $trace->write("Calling Lalr 2: Lalr={$this->state} Symbol={$name}[{$input->symbol}]");
            }
        }
    }

    /** Executes a Shift/Goto action for $token and pushes it with the previous state. */
    private function step(Token $token, int $target, bool $shift): LalrResult
    {
        $previous = $this->state;
        $this->state = $target;
        $this->trace?->write(($shift ? 'LALR Shift' : 'LALR Goto') . ": Lalr={$this->state}");
        $this->stack[] = [$token, $previous];

        return $shift ? LalrResult::Shift : LalrResult::Goto;
    }

    /** Goto for a freshly reduced (or trimmed) non-terminal; anything else means corrupt tables. */
    private function stepNonTerminal(Token $token): LalrResult
    {
        $cell = $this->tables->lalrCell($this->state, $token->symbol);
        $kind = $cell & 7;
        if ($cell === 0 || ($kind !== 3 && $kind !== 1)) {
            return LalrResult::SyntaxError;
        }

        return $this->step($token, $cell >> 3, $kind === 1);
    }

    private function tracePop(Token $token, int $ruleSymbol, int $state): void
    {
        $symbols = $this->grammar->symbols;
        $line = "  + Symbol={$symbols[$token->symbol]->name}[{$token->symbol}]"
            . " RuleSymbol={$symbols[$ruleSymbol]->name}[{$ruleSymbol}]";
        if ($token->data !== null) {
            $line .= " Value='{$token->dataText()}'";
        }
        $this->trace?->write("$line Lalr=$state");
    }
}
