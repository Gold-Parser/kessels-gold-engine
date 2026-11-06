<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** A production rule (Grammar.RuleArray[]). */
final readonly class Rule
{
    /** @param list<int> $symbols */
    public function __construct(public int $head, public array $symbols, public string $description)
    {
    }
}
