<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** Longest-match DFA scanner; owns the cursor and the line/column counters. */
final class DfaTokenizer
{
    private const CR = 0x0D;
    private const LF = 0x0A;

    private int $pos = 0;
    private int $line;
    private int $column;
    private readonly int $total;
    private readonly FlatTables $tables;

    /**
     * @param FlatTables|Grammar $tables compiled once per grammar (a plain Grammar is compiled here)
     * @param int $line   position of the first unit of $text (used when a chunked input continues)
     * @param int $offset absolute index of the first unit of $text
     * @param bool $final false means more input may follow, so a token that touches the end of $text is not
     *                    decided yet and nextToken() returns null
     */
    public function __construct(
        FlatTables|Grammar $tables,
        private readonly Utf16Text $text,
        int $line = 1,
        int $column = 1,
        private readonly int $offsetBase = 0,
        public bool $final = true,
    ) {
        $this->tables = $tables instanceof FlatTables ? $tables : new FlatTables($tables);
        $this->total = $text->length();
        $this->line = $line;
        $this->column = $column;
    }

    /** Absolute index (UTF-16 units) of the next unit to read. */
    public function offset(): int
    {
        return $this->offsetBase + $this->pos;
    }

    /** The unconsumed UTF-16LE bytes. */
    public function remainingBytes(): string
    {
        return $this->text->bytesFrom($this->pos);
    }

    public function line(): int
    {
        return $this->line;
    }

    public function column(): int
    {
        return $this->column;
    }

    /** Scans the next terminal token (EOF has symbol 0 and no data); null when a chunked input must grow first. */
    public function nextToken(): ?Token
    {
        $line = $this->line;
        $column = $this->column;
        $offset = $this->offsetBase + $this->pos;
        if ($this->pos >= $this->total) {
            return $this->final ? new Token(-1, [], WellKnownSymbol::EOF, null, $line, $column, $offset, $line, $column, $offset) : null;
        }

        $tables = $this->tables;
        $accept = $tables->dfaAccept;
        $ascii = $tables->dfaAscii;
        $dfa = $tables->grammar->initialDfaState;
        $length = 0;
        $acceptDfa = -1;
        $acceptLength = 0;
        while ($this->pos + $length < $this->total) {
            if ($accept[$dfa] >= 0) {
                $acceptDfa = $dfa;
                $acceptLength = $length;
            }
            $unit = $this->text->at($this->pos + $length);
            $target = $unit < 256 ? $ascii[($dfa << 8) + $unit] : $tables->dfaNext($dfa, $unit);
            if ($target < 0) {
                break;
            }
            $dfa = $target;
            $length++;
        }

        if (!$this->final && $this->pos + $length >= $this->total) {
            return null; // the match might still grow
        }
        if ($accept[$dfa] >= 0) {
            return $this->make($accept[$dfa], $length, $line, $column, $offset);
        }
        if ($acceptDfa >= 0) {
            return $this->make($accept[$acceptDfa], $acceptLength, $line, $column, $offset);
        }

        return $this->make(WellKnownSymbol::ERROR, 1, $line, $column, $offset);
    }

    private function make(int $symbol, int $count, int $line, int $column, int $offset): Token
    {
        $data = $this->read($count);

        return new Token(-1, [], $symbol, $data, $line, $column, $offset, $this->line, $this->column, $this->offsetBase + $this->pos);
    }

    /**
     * Skips the rest of the current line including its line break (after a CommentLine symbol). Returns false
     * when a chunked input ended before the line break (or right after a CR that might be followed by an LF);
     * the units seen so far are consumed and the call is repeated after more input arrived.
     */
    public function skipLineComment(): bool
    {
        while ($this->pos < $this->total) {
            $unit = $this->text->at($this->pos);
            if ($unit === self::CR || $unit === self::LF) {
                break;
            }
            $this->pos++;
        }
        if (!$this->final && ($this->pos >= $this->total
            || ($this->text->at($this->pos) === self::CR && $this->pos + 1 >= $this->total))) {
            return false;
        }
        if ($this->pos < $this->total && $this->text->at($this->pos) === self::CR) {
            $this->pos++;
        }
        if ($this->pos < $this->total && $this->text->at($this->pos) === self::LF) {
            $this->pos++;
        }
        $this->line++;
        $this->column = 1;

        return true;
    }

    /** Consumes $count code units, tracking line/column exactly like the C ReadString(). */
    private function read(int $count): Utf16Slice
    {
        $start = $this->pos;
        for ($i = 0; $i < $count; $i++) {
            $unit = $this->text->at($this->pos);
            if ($unit === self::CR && $this->pos + 1 < $this->total && $this->text->at($this->pos + 1) !== self::LF) {
                $this->line++;
                $this->column = 0;
            }
            if ($unit === self::LF) {
                $this->line++;
                $this->column = 0;
            }
            $this->pos++;
            $this->column++;
        }

        return $this->text->slice($start, $count);
    }
}
