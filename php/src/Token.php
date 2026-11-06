<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** Parse tree node: a terminal (reductionRule -1) or a reduction with children. */
final class Token
{
    /**
     * @param list<Token> $children
     */
    public function __construct(
        public readonly int $reductionRule,
        public array $children,
        public int $symbol,
        public readonly ?Utf16Slice $data,
        public int $line,
        public int $column,
    ) {
    }

    public function isReduction(): bool
    {
        return $this->reductionRule >= 0;
    }

    /** Data as a UTF-8 string ('' when absent). */
    public function dataText(): string
    {
        return $this->data?->toString() ?? '';
    }
}
