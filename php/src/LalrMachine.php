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

    public function __construct(
        private readonly Grammar $grammar,
        private readonly bool $trimReductions,
        private readonly ?ParseTrace $trace,
    ) {
        $this->state = $grammar->initialLalrState;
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
        while (true) {
            $action = $this->find($input->symbol);
            if ($action === null) {
                $trace?->write("LALR Syntax error: symbol {$input->symbol} not found in LALR table {$this->state}.");

                return LalrResult::SyntaxError;
            }
            if ($action->kind === ActionKind::Accept) {
                $trace?->write("LALR Accept: Target={$action->target}");

                return LalrResult::Accept;
            }
            if ($action->kind === ActionKind::Shift || $action->kind === ActionKind::Goto) {
                return $this->step($input, $action);
            }

            $rule = $grammar->rules[$action->target];
            $head = $grammar->symbols[$rule->head]->name;
            $trace?->write("LALR Reduce: Lalr={$this->state} TargetRule={$head}[{$rule->head}] ==> {$rule->description}");

            if (
                $this->trimReductions
                && count($rule->symbols) === 1
                && $grammar->symbols[$rule->symbols[0]]->kind === SymbolKind::NonTerminal
            ) {
                $trace?->write('LALR TrimReduction.');
                $popped = array_pop($this->stack);
                if ($popped === null) {
                    return LalrResult::SyntaxError;
                }
                [$token, $this->state] = $popped;
                $token->symbol = $rule->head;
                if ($this->stepNonTerminal($token) === LalrResult::SyntaxError) {
                    return LalrResult::SyntaxError;
                }
                continue;
            }

            $count = count($rule->symbols);
            $reduction = new Token($action->target, array_fill(0, $count, $input), $rule->head, null, $input->line, $input->column);
            for ($i = $count; $i > 0; $i--) {
                $popped = array_pop($this->stack);
                if ($popped === null) {
                    return LalrResult::SyntaxError;
                }
                [$token, $poppedState] = $popped;
                if ($trace !== null) {
                    $this->tracePop($token, $rule->symbols[$i - 1], $poppedState);
                }
                $reduction->children[$i - 1] = $token;
                $this->state = $poppedState;
                $reduction->line = $token->line;
                $reduction->column = $token->column;
            }
            $trace?->write("Calling Lalr 1: Lalr={$this->state} Symbol={$head}[{$rule->head}]");
            if ($this->stepNonTerminal($reduction) === LalrResult::SyntaxError) {
                return LalrResult::SyntaxError;
            }
            $name = $grammar->symbols[$input->symbol]->name;
            $trace?->write("Calling Lalr 2: Lalr={$this->state} Symbol={$name}[{$input->symbol}]");
        }
    }

    private function find(int $symbol): ?LalrAction
    {
        foreach ($this->grammar->lalrStates[$this->state]->actions as $action) {
            if ($action->entry === $symbol) {
                return $action;
            }
        }

        return null;
    }

    /** Executes a Shift/Goto action for $token and pushes it with the previous state. */
    private function step(Token $token, LalrAction $action): LalrResult
    {
        $previous = $this->state;
        $this->state = $action->target;
        $shift = $action->kind === ActionKind::Shift;
        $this->trace?->write(($shift ? 'LALR Shift' : 'LALR Goto') . ": Lalr={$this->state}");
        $this->stack[] = [$token, $previous];

        return $shift ? LalrResult::Shift : LalrResult::Goto;
    }

    /** Goto for a freshly reduced (or trimmed) non-terminal; anything else means corrupt tables. */
    private function stepNonTerminal(Token $token): LalrResult
    {
        $action = $this->find($token->symbol);
        if ($action === null || ($action->kind !== ActionKind::Goto && $action->kind !== ActionKind::Shift)) {
            return LalrResult::SyntaxError;
        }

        return $this->step($token, $action);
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
