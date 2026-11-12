<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** A line/column position; offset is a UTF-16 code-unit index, line and column are 1-based. */
final readonly class Position
{
    public function __construct(public int $offset, public int $line, public int $column)
    {
    }
}
