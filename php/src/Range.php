<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** Half-open range of the offending token. */
final readonly class Range
{
    public function __construct(public Position $start, public Position $end)
    {
    }
}
