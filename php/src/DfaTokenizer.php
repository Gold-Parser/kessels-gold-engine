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
    private int $line = 1;
    private int $column = 1;
    private readonly int $total;
    private readonly FlatTables $tables;

    /** @param FlatTables|Grammar $tables compiled once per grammar (a plain Grammar is compiled here) */
    public function __construct(FlatTables|Grammar $tables, private readonly Utf16Text $text)
    {
        $this->tables = $tables instanceof FlatTables ? $tables : new FlatTables($tables);
        $this->total = $text->length();
    }

    public function line(): int
    {
        return $this->line;
    }

    public function column(): int
    {
        return $this->column;
    }

    /** Scans the next terminal token (EOF has symbol 0 and no data). */
    public function nextToken(): Token
    {
        $line = $this->line;
        $column = $this->column;
        if ($this->pos >= $this->total) {
            return new Token(-1, [], WellKnownSymbol::EOF, null, $line, $column);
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

        if ($accept[$dfa] >= 0) {
            return new Token(-1, [], $accept[$dfa], $this->read($length), $line, $column);
        }
        if ($acceptDfa >= 0) {
            return new Token(-1, [], $accept[$acceptDfa], $this->read($acceptLength), $line, $column);
        }

        return new Token(-1, [], WellKnownSymbol::ERROR, $this->read(1), $line, $column);
    }

    /** Skips the rest of the current line including its line break (after a CommentLine symbol). */
    public function skipLineComment(): void
    {
        while ($this->pos < $this->total) {
            $unit = $this->text->at($this->pos);
            if ($unit === self::CR || $unit === self::LF) {
                break;
            }
            $this->pos++;
        }
        if ($this->pos < $this->total && $this->text->at($this->pos) === self::CR) {
            $this->pos++;
        }
        if ($this->pos < $this->total && $this->text->at($this->pos) === self::LF) {
            $this->pos++;
        }
        $this->line++;
        $this->column = 1;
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
