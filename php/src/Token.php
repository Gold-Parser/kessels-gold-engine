<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/**
 * Parse tree node: a terminal (reductionRule -1) or a reduction with children.
 *
 * line/column are 1-based and mark the first unit. offset/endOffset are UTF-16 code-unit indexes from the start
 * of the input (end exclusive); endLine/endColumn is the position just after the last unit. A reduction spans
 * its first to its last child (an empty reduction sits at the lookahead).
 */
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
        public int $offset = 0,
        public int $endLine = 0,
        public int $endColumn = 0,
        public int $endOffset = 0,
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
