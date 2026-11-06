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

    public function __construct(private readonly Grammar $grammar, private readonly Utf16Text $text)
    {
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

        $dfaStates = $this->grammar->dfaStates;
        $dfa = $this->grammar->initialDfaState;
        $length = 0;
        $acceptDfa = -1;
        $acceptLength = 0;
        while ($this->pos + $length < $this->total) {
            $state = $dfaStates[$dfa];
            if ($state->acceptSymbol >= 0) {
                $acceptDfa = $dfa;
                $acceptLength = $length;
            }
            $unit = $this->text->at($this->pos + $length);
            $target = -1;
            foreach ($state->edges as $edge) {
                if ($edge->characterSet->contains($unit)) {
                    $target = $edge->targetState;
                    break;
                }
            }
            if ($target < 0) {
                break;
            }
            $dfa = $target;
            $length++;
        }

        if ($dfaStates[$dfa]->acceptSymbol >= 0) {
            return new Token(-1, [], $dfaStates[$dfa]->acceptSymbol, $this->read($length), $line, $column);
        }
        if ($acceptDfa >= 0) {
            return new Token(-1, [], $dfaStates[$acceptDfa]->acceptSymbol, $this->read($acceptLength), $line, $column);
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
