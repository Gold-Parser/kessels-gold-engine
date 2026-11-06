<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** One DFA state; $acceptSymbol is -1 when the state does not accept. */
final readonly class DfaState
{
    /** @param list<DfaEdge> $edges */
    public function __construct(public int $acceptSymbol, public array $edges)
    {
    }
}
