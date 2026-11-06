<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** One LALR table entry (Grammar.LalrArray[].Actions[]). */
final readonly class LalrAction
{
    public function __construct(public int $entry, public ActionKind $kind, public int $target)
    {
    }
}
