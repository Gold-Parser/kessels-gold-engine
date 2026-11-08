<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

use InvalidArgumentException;

/**
 * Immutable UTF-16 text: a binary string of UTF-16LE bytes read with ord() arithmetic.
 * slice() is zero-copy (returns a view object).
 */
final class Utf16Text
{
    private readonly int $length;

    private function __construct(private readonly string $bytes)
    {
        $this->length = intdiv(strlen($bytes), 2);
    }

    public static function fromString(string $utf8): self
    {
        return new self(mb_convert_encoding($utf8, 'UTF-16LE', 'UTF-8'));
    }

    /** Wraps raw UTF-16LE bytes (two per code unit). */
    public static function fromUtf16LE(string $bytes): self
    {
        return new self($bytes);
    }

    /** The UTF-16LE bytes of the code units from $start on (a copy; used to join chunks). */
    public function bytesFrom(int $start): string
    {
        return substr($this->bytes, $start << 1);
    }

    /** BOM sniffing: EF BB BF UTF-8, FF FE UTF-16LE, FE FF UTF-16BE, otherwise UTF-8. */
    public static function fromBytes(string $data): self
    {
        $bom2 = substr($data, 0, 2);
        if ($bom2 === "\xFF\xFE") {
            return new self(substr($data, 2));
        }
        if ($bom2 === "\xFE\xFF") {
            return new self(mb_convert_encoding(substr($data, 2), 'UTF-16LE', 'UTF-16BE'));
        }
        if (str_starts_with($data, "\xEF\xBB\xBF")) {
            $data = substr($data, 3);
        }

        return self::fromString($data);
    }

    public static function fromFile(string $path): self
    {
        $data = @file_get_contents($path);
        if ($data === false) {
            throw new InvalidArgumentException("Cannot read file: $path");
        }

        return self::fromBytes($data);
    }

    public function length(): int
    {
        return $this->length;
    }

    /** UTF-16 code unit at $index. */
    public function at(int $index): int
    {
        $p = $index << 1;

        return ord($this->bytes[$p]) | (ord($this->bytes[$p + 1]) << 8);
    }

    /** Zero-copy view of $length code units starting at $start. */
    public function slice(int $start, int $length): Utf16Slice
    {
        return new Utf16Slice($this, $start, $length);
    }

    /** Converts a range to UTF-8 (used by Utf16Slice::toString()). */
    public function rangeToString(int $start, int $length): string
    {
        return mb_convert_encoding(substr($this->bytes, $start << 1, $length << 1), 'UTF-8', 'UTF-16LE');
    }
}
