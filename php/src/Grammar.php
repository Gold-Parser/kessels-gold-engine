<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** Immutable compiled grammar tables; passed to the Parser (no global state). */
final readonly class Grammar
{
    /**
     * @param list<Symbol> $symbols
     * @param list<Rule> $rules
     * @param list<DfaState> $dfaStates
     * @param list<LalrState> $lalrStates
     * @param bool $caseSensitive kept for parity, the engine does not use it
     */
    public function __construct(
        public bool $caseSensitive,
        public int $initialSymbol,
        public int $initialDfaState,
        public int $initialLalrState,
        public array $symbols,
        public array $rules,
        public array $dfaStates,
        public array $lalrStates,
    ) {
    }
}
