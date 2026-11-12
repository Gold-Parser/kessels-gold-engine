<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** The token that was found; text is null at the end of input. */
final readonly class Found
{
    public function __construct(public string $symbol, public ?string $text)
    {
    }
}
