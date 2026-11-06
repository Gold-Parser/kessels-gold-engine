<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** Optional sink for the debug messages; receives one finished line without newline. */
interface ParseTrace
{
    public function write(string $line): void;
}
