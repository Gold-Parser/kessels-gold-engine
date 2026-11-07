<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/**
 * Flat lookup tables compiled once from a Grammar.
 *
 * DFA: a row of 256 targets per state for code units below 256 (first matching edge wins,
 * -1 = no edge); other units fall back to the edge scan. LALR: a dense state x symbol grid of
 * (target << 3) | kind cells (0 = no action) while it stays within DENSE_LIMIT cells, otherwise
 * the linear action scan.
 */
final class FlatTables
{
    public const DENSE_LIMIT = 4_000_000;

    /** @var list<int> state * 256 + unit => target state or -1 */
    public readonly array $dfaAscii;

    /** @var list<int> accept symbol per DFA state or -1 */
    public readonly array $dfaAccept;

    /** @var list<int>|null state * symbolCount + symbol => (target << 3) | kind, 0 = none */
    public readonly ?array $lalrDense;

    public readonly int $symbolCount;

    public function __construct(public readonly Grammar $grammar)
    {
        $ascii = [];
        $accept = [];
        foreach ($grammar->dfaStates as $state) {
            $accept[] = $state->acceptSymbol;
            for ($unit = 0; $unit < 256; $unit++) {
                $target = -1;
                foreach ($state->edges as $edge) {
                    if ($edge->characterSet->contains($unit)) {
                        $target = $edge->targetState;
                        break;
                    }
                }
                $ascii[] = $target;
            }
        }
        $this->dfaAscii = $ascii;
        $this->dfaAccept = $accept;

        $this->symbolCount = count($grammar->symbols);
        $cells = count($grammar->lalrStates) * $this->symbolCount;
        $dense = null;
        if ($cells <= self::DENSE_LIMIT) {
            $dense = array_fill(0, $cells, 0);
            foreach ($grammar->lalrStates as $index => $state) {
                $base = $index * $this->symbolCount;
                foreach ($state->actions as $action) {
                    $slot = $base + $action->entry;
                    if ($dense[$slot] === 0) { // first action wins
                        $dense[$slot] = ($action->target << 3) | $action->kind->value;
                    }
                }
            }
        }
        $this->lalrDense = $dense;
    }

    /** Target DFA state for $unit or -1. */
    public function dfaNext(int $state, int $unit): int
    {
        if ($unit < 256) {
            return $this->dfaAscii[($state << 8) + $unit];
        }
        foreach ($this->grammar->dfaStates[$state]->edges as $edge) {
            if ($edge->characterSet->contains($unit)) {
                return $edge->targetState;
            }
        }

        return -1;
    }

    /** Encoded action (target << 3) | ActionKind value, or 0. */
    public function lalrCell(int $state, int $symbol): int
    {
        if ($this->lalrDense !== null) {
            return $this->lalrDense[$state * $this->symbolCount + $symbol];
        }
        foreach ($this->grammar->lalrStates[$state]->actions as $action) {
            if ($action->entry === $symbol) {
                return ($action->target << 3) | $action->kind->value;
            }
        }

        return 0;
    }
}
