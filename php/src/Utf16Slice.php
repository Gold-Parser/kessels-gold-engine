<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

use Stringable;

/** Zero-copy view (text, offset, length) of UTF-16 code units. */
final readonly class Utf16Slice implements Stringable
{
    public function __construct(
        public Utf16Text $text,
        public int $offset,
        public int $length,
    ) {
    }

    public function at(int $index): int
    {
        return $this->text->at($this->offset + $index);
    }

    /** Materialises the view as a UTF-8 string. */
    public function toString(): string
    {
        return $this->text->rangeToString($this->offset, $this->length);
    }

    public function __toString(): string
    {
        return $this->toString();
    }
}
