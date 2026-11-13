<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/**
 * Structured error (see docs/DIAGNOSTICS.md). range, found and label are null without a token; expected holds terminal
 * names (EOF is "EOF") and is empty unless the error is a syntax error. hints are suggestions such as "did you mean".
 */
final readonly class Diagnostic
{
    /**
     * @param list<string> $expected
     * @param list<Hint> $hints
     */
    public function __construct(
        public string $severity,
        public string $code,
        public string $message,
        public ?string $label,
        public string $source,
        public ?Range $range,
        public ?Found $found,
        public array $expected,
        public array $hints = [],
    ) {
    }
}
