<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** Symbol indexes the original engine hard-codes (GOLD convention). */
final class WellKnownSymbol
{
    public const EOF = 0;
    public const ERROR = 1;

    private function __construct()
    {
    }
}
