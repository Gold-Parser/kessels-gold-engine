<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** One DFA transition (Grammar.DfaArray[].Edges[]). */
final readonly class DfaEdge
{
    public function __construct(public CharSet $characterSet, public int $targetState)
    {
    }
}
