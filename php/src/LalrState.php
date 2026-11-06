<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** One LALR state (Grammar.LalrArray[]). */
final readonly class LalrState
{
    /** @param list<LalrAction> $actions */
    public function __construct(public array $actions)
    {
    }
}
