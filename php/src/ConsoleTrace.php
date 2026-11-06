<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** Writes trace lines to stdout. */
final class ConsoleTrace implements ParseTrace
{
    public function write(string $line): void
    {
        echo $line, "\n";
    }
}
