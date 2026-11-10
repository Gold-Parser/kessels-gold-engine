<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/**
 * Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).
 * Added on top of the engine port; the layout is identical in every language port.
 */
final class Diagnostics
{
    private const CR = 0x0D;
    private const LF = 0x0A;
    private const TAB = 0x09;
    private const MAX_FOUND_UNITS = 40;
    private const MAX_LISTED = 6;

    private function __construct()
    {
    }

    /**
     * Terminals the LALR state accepts, ascending by index with EOF last.
     *
     * @return list<int>
     */
    public static function expectedSymbols(Grammar $grammar, int $lalrState): array
    {
        if ($lalrState < 0 || $lalrState >= count($grammar->lalrStates)) {
            return [];
        }
        $terminals = [];
        $eof = [];
        foreach ($grammar->lalrStates[$lalrState]->actions as $action) {
            if ($action->kind === ActionKind::Goto) {
                continue;
            }
            $kind = $grammar->symbols[$action->entry]->kind;
            if ($kind === SymbolKind::Terminal) {
                $terminals[$action->entry] = $action->entry;
            } elseif ($kind === SymbolKind::Eof) {
                $eof[$action->entry] = $action->entry;
            }
        }
        sort($terminals);
        sort($eof);

        return [...$terminals, ...$eof];
    }

    /**
     * Terminals that really are acceptable next, ascending by index with EOF last. Each terminal is dry-run
     * on a copy of the state stack as it was before the failing token triggered its reductions, so LALR
     * lookahead merging cannot add or hide entries.
     *
     * @param list<int> $lalrStack
     * @return list<int>
     */
    public static function exactExpectedSymbols(Grammar $grammar, array $lalrStack): array
    {
        if ($lalrStack === []) {
            return [];
        }
        foreach ($lalrStack as $state) {
            if ($state < 0 || $state >= count($grammar->lalrStates)) {
                return [];
            }
        }
        $terminals = [];
        $eof = [];
        foreach ($grammar->symbols as $index => $symbol) {
            if ($symbol->kind === SymbolKind::Terminal) {
                $terminals[] = $index;
            } elseif ($symbol->kind === SymbolKind::Eof) {
                $eof[] = $index;
            }
        }

        return array_values(array_filter(
            [...$terminals, ...$eof],
            static fn (int $s): bool => LalrMachine::accepts($grammar, $lalrStack, $s),
        ));
    }

    /**
     * All errors of a parse with error recovery (Parser $syncTokens): one formatError() block per error, separated by
     * blank lines, then "N error(s) found" (plus a note when maxErrors stopped the parse). Without recovered errors this
     * is formatError() of the result, so it is safe to call on any result.
     */
    public static function formatErrors(Grammar $grammar, ParseResult $result, Utf16Text $text, string $sourceName = '<input>'): ?string
    {
        if ($result->errors === []) {
            return self::formatError($grammar, $result, $text, $sourceName);
        }
        $blocks = [];
        foreach ($result->errors as $error) {
            $blocks[] = self::formatError($grammar, $error, $text, $sourceName);
        }
        $count = count($blocks);
        $summary = $count . ($count === 1 ? ' error found' : ' errors found');
        if ($result->truncated) {
            $summary .= " (stopped after $count: too many errors)";
        }

        return implode("\n\n", $blocks) . "\n\n" . $summary;
    }

    /** Multi-line message for a failed parse, null when the parse was accepted. */
    public static function formatError(Grammar $grammar, ParseResult $result, Utf16Text $text, string $sourceName = '<input>'): ?string
    {
        $status = $result->status;
        if ($status === ParseStatus::Accept) {
            return null;
        }
        if ($status === ParseStatus::MemoryError) {
            return 'error: out of memory';
        }
        $token = $result->token;
        $data = $token?->data;
        $shown = $data !== null ? self::quote($data) : null;
        switch ($status) {
            case ParseStatus::SyntaxError:
                $found = $shown ?? 'end of input';
                $names = array_map(
                    static fn (int $s): string => self::symbolName($grammar, $s),
                    $result->lalrStack !== []
                        ? self::exactExpectedSymbols($grammar, $result->lalrStack)
                        : self::expectedSymbols($grammar, $result->lalrState),
                );
                $message = $names === [] ? "unexpected $found" : 'expected ' . self::list($names) . ", found $found";
                $label = count($names) === 1
                    ? "expected {$names[0]} here"
                    : ($shown !== null ? 'unexpected token' : 'unexpected end of input');
                break;
            case ParseStatus::LexicalError:
                [$message, $label] = ['unexpected character ' . ($shown ?? 'end of input'), 'not recognised'];
                break;
            case ParseStatus::TokenError:
                [$message, $label] = ['invalid token ' . ($shown ?? 'end of input'), 'invalid token'];
                break;
            default: // CommentError
                [$message, $label] = ['unterminated comment', 'comment starts here'];
        }
        if ($token === null) {
            return "error: $message";
        }
        $length = $data !== null ? $data->length : 0;

        return implode("\n", ["error: $message", ...self::snippet($text, $token->line, $token->column, $length, $label, $sourceName)]);
    }

    private static function symbolName(Grammar $grammar, int $symbol): string
    {
        $entry = $grammar->symbols[$symbol];

        return $entry->kind === SymbolKind::Eof ? 'end of input' : "`{$entry->name}`";
    }

    /** @param list<string> $names */
    private static function list(array $names): string
    {
        $count = count($names);
        if ($count === 1) {
            return $names[0];
        }
        if ($count <= self::MAX_LISTED) {
            return implode(', ', array_slice($names, 0, -1)) . ' or ' . $names[$count - 1];
        }

        return 'one of ' . implode(', ', array_slice($names, 0, self::MAX_LISTED)) . ' or ' . ($count - self::MAX_LISTED) . ' more';
    }

    private static function quote(Utf16Slice $data): string
    {
        $body = '';
        $shownUnits = min($data->length, self::MAX_FOUND_UNITS);
        for ($i = 0; $i < $shownUnits; $i++) {
            $unit = $data->at($i);
            $body .= $unit >= 32 && $unit <= 126 ? chr($unit) : sprintf('[%04X]', $unit);
        }

        return '`' . $body . ($data->length > self::MAX_FOUND_UNITS ? '...' : '') . '`';
    }

    /** @return array{int, int} [start, end) of the 1-based line; the end excludes the line break. */
    private static function lineBounds(Utf16Text $text, int $line): array
    {
        $length = $text->length();
        $start = 0;
        $current = 1;
        for ($index = 0; $current < $line && $index < $length; $index++) {
            $unit = $text->at($index);
            if ($unit === self::LF || ($unit === self::CR && $index + 1 < $length && $text->at($index + 1) !== self::LF)) {
                $current++;
                $start = $index + 1;
            }
        }
        $end = $start;
        while ($end < $length && $text->at($end) !== self::LF && $text->at($end) !== self::CR) {
            $end++;
        }

        return [$start, $end];
    }

    private static function width(Utf16Text $text, int $index, int $start): int
    {
        $unit = $text->at($index);
        if ($unit === self::TAB) {
            return 4;
        }
        if ($unit >= 0xDC00 && $unit <= 0xDFFF && $index > $start) {
            $previous = $text->at($index - 1);
            if ($previous >= 0xD800 && $previous <= 0xDBFF) {
                return 0;
            }
        }

        return 1;
    }

    private static function display(Utf16Text $text, int $start, int $end): string
    {
        $bytes = '';
        for ($i = $start; $i < $end; $i++) {
            $unit = $text->at($i);
            if ($unit === self::TAB) {
                $bytes .= str_repeat("\x20\x00", 4);
            } else {
                $unit = $unit < 32 || $unit === 127 ? 0x3F : $unit;
                $bytes .= chr($unit & 0xFF) . chr($unit >> 8);
            }
        }

        return mb_convert_encoding($bytes, 'UTF-8', 'UTF-16LE');
    }

    /** @return list<string> */
    private static function snippet(Utf16Text $text, int $line, int $column, int $length, string $label, string $sourceName): array
    {
        [$start, $end] = self::lineBounds($text, $line);
        $first = max($start, min($start + $column - 1, $end));
        $last = max($first, min($first + $length, $end));
        $offset = 0;
        for ($i = $start; $i < $first; $i++) {
            $offset += self::width($text, $i, $start);
        }
        $span = 0;
        for ($i = $first; $i < $last; $i++) {
            $span += self::width($text, $i, $start);
        }
        $span = max(1, $span);
        $gutter = strlen((string) $line);
        $pad = str_repeat(' ', $gutter);
        $numbered = static fn (int $number, string $row): string => str_pad((string) $number, $gutter, ' ', STR_PAD_LEFT) . ' |' . ($row === '' ? '' : " $row");

        $lines = ["$pad--> $sourceName:$line:$column", "$pad |"];
        if ($line > 1) {
            [$previousStart, $previousEnd] = self::lineBounds($text, $line - 1);
            $lines[] = $numbered($line - 1, self::display($text, $previousStart, $previousEnd));
        }
        $lines[] = $numbered($line, self::display($text, $start, $end));
        $lines[] = "$pad | " . str_repeat(' ', $offset) . str_repeat('^', $span) . " $label";

        return $lines;
    }
}
