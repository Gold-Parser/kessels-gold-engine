<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** Sorted set of UTF-16 code units. */
final class CharSet
{
    /** Below this size a linear scan is used (same threshold as the C code). */
    private const LINEAR_LIMIT = 11;

    private readonly int $count;

    /** @param list<int> $sortedUnits ascending UTF-16 code units */
    public function __construct(private readonly array $sortedUnits)
    {
        $this->count = count($sortedUnits);
    }

    /** Builds a set from the (BMP) characters of a UTF-8 string. */
    public static function fromString(string $text): self
    {
        $units = [];
        foreach (mb_str_split($text, 1, 'UTF-8') as $char) {
            $units[mb_ord($char, 'UTF-8')] = true;
        }
        $keys = array_keys($units);
        sort($keys);

        return new self($keys);
    }

    public function contains(int $unit): bool
    {
        $set = $this->sortedUnits;
        if ($this->count < self::LINEAR_LIMIT) {
            for ($i = 0; $i < $this->count; $i++) {
                if ($set[$i] === $unit) {
                    return true;
                }
            }

            return false;
        }
        $low = 0;
        $high = $this->count - 1;
        while ($low <= $high) {
            $mid = ($low + $high) >> 1;
            $value = $set[$mid];
            if ($value === $unit) {
                return true;
            }
            if ($value < $unit) {
                $low = $mid + 1;
            } else {
                $high = $mid - 1;
            }
        }

        return false;
    }
}
