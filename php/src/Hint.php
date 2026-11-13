<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/**
 * A suggestion attached to a diagnostic. kind is "did-you-mean"; message is the sentence shown to a person; replacement
 * is the text that would replace the diagnostic's range.
 */
final readonly class Hint
{
    public function __construct(public string $kind, public string $message, public string $replacement)
    {
    }
}
