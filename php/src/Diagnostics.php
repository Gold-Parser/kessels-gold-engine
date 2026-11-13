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

    private const MAX_SUGGEST_UNITS = 64;

    /** ASCII lower case, so that every language port compares the same way. */
    private static function fold(int $unit): int
    {
        return $unit >= 65 && $unit <= 90 ? $unit + 32 : $unit;
    }

    /** ASCII letters, digits and _, not starting with a digit. @param list<int> $units */
    private static function wordLike(array $units): bool
    {
        if ($units === [] || ($units[0] >= 48 && $units[0] <= 57)) {
            return false;
        }
        foreach ($units as $u) {
            if (!(($u >= 65 && $u <= 90) || ($u >= 97 && $u <= 122) || ($u >= 48 && $u <= 57) || $u === 95)) {
                return false;
            }
        }

        return true;
    }

    /**
     * Optimal-string-alignment (Damerau-Levenshtein) distance of two unit lists, ASCII case-insensitive: insertions,
     * deletions, substitutions and swaps of two neighbouring units each cost 1.
     *
     * @param list<int> $left
     * @param list<int> $right
     */
    public static function editDistance(array $left, array $right): int
    {
        $a = array_map(self::fold(...), $left);
        $b = array_map(self::fold(...), $right);
        $n = count($a);
        $m = count($b);
        $previous2 = [];
        $previous = range(0, $m);
        for ($i = 1; $i <= $n; $i++) {
            $row = [$i];
            for ($j = 1; $j <= $m; $j++) {
                $cost = $a[$i - 1] === $b[$j - 1] ? 0 : 1;
                $row[$j] = min($previous[$j] + 1, $row[$j - 1] + 1, $previous[$j - 1] + $cost);
                if ($i > 1 && $j > 1 && $a[$i - 1] === $b[$j - 2] && $a[$i - 2] === $b[$j - 1]) {
                    $row[$j] = min($row[$j], $previous2[$j - 2] + 1);
                }
            }
            $previous2 = $previous;
            $previous = $row;
        }

        return $previous[$m];
    }

    /**
     * Does the grammar's DFA read exactly $units as one token of $symbol? True for a keyword spelled as its terminal's
     * name, false for a class such as Number whose name is not text it matches.
     *
     * @param list<int> $units
     */
    public static function lexesAs(Grammar $grammar, int $symbol, array $units): bool
    {
        $state = $grammar->initialDfaState;
        foreach ($units as $unit) {
            $next = null;
            foreach ($grammar->dfaStates[$state]->edges as $edge) {
                if ($edge->characterSet->contains($unit)) {
                    $next = $edge->targetState;
                    break;
                }
            }
            if ($next === null) {
                return false;
            }
            $state = $next;
        }

        return $grammar->dfaStates[$state]->acceptSymbol === $symbol;
    }

    /**
     * The expected keyword closest to a misspelled word, or null. Candidates are the expected terminals whose name is
     * a word that the grammar's own DFA reads back as that terminal (so then, not Number); the found text must be a
     * word of 2 to 64 units that is not itself a keyword spelled correctly. The distance must not exceed
     * max(1, max(found length, candidate length) / 3); the nearest wins, the first in index order on a tie.
     *
     * @param list<int> $found
     * @param list<int> $expected
     */
    public static function didYouMean(Grammar $grammar, int $foundSymbol, array $found, array $expected): ?Hint
    {
        $count = count($found);
        if ($count < 2 || $count > self::MAX_SUGGEST_UNITS || !self::wordLike($found)) {
            return null;
        }
        if (array_values(unpack('C*', $grammar->symbols[$foundSymbol]->name) ?: []) === $found) {
            return null; // a keyword spelled correctly, just in the wrong place
        }
        $best = null;
        foreach ($expected as $symbol) {
            $entry = $grammar->symbols[$symbol];
            if ($entry->kind !== SymbolKind::Terminal || $symbol === $foundSymbol || !mb_check_encoding($entry->name, 'ASCII')) {
                continue;
            }
            $units = array_values(unpack('C*', $entry->name) ?: []);
            if (count($units) < 2 || !self::wordLike($units) || !self::lexesAs($grammar, $symbol, $units)) {
                continue;
            }
            $distance = self::editDistance($found, $units);
            if (($distance === 0 && $units === $found) || $distance > max(1, intdiv(max($count, count($units)), 3))) {
                continue;
            }
            if ($best === null || $distance < $best[0]) {
                $best = [$distance, $entry->name];
            }
        }

        return $best === null ? null : new Hint('did-you-mean', "did you mean `{$best[1]}`?", $best[1]);
    }

    /**
     * Data step of formatError(): a Diagnostic for a failed parse, null when it was accepted. Needs no source text.
     */
    public static function diagnose(Grammar $grammar, ParseResult $result, string $sourceName = '<input>'): ?Diagnostic
    {
        $status = $result->status;
        if ($status === ParseStatus::Accept) {
            return null;
        }
        if ($status === ParseStatus::MemoryError) {
            return new Diagnostic('error', 'memory-error', 'out of memory', null, $sourceName, null, null, []);
        }
        $token = $result->token;
        $data = $token?->data;
        $shown = $data !== null ? self::quote($data) : null;
        $expectedNames = [];
        $hints = [];
        switch ($status) {
            case ParseStatus::SyntaxError:
                $found = $shown ?? 'end of input';
                $expected = $result->lalrStack !== []
                    ? self::exactExpectedSymbols($grammar, $result->lalrStack)
                    : self::expectedSymbols($grammar, $result->lalrState);
                $names = array_map(static fn (int $s): string => self::symbolName($grammar, $s), $expected);
                $expectedNames = array_map(static fn (int $s): string => $grammar->symbols[$s]->name, $expected);
                if ($token !== null && $data !== null) {
                    $units = [];
                    for ($i = 0; $i < $data->length; $i++) {
                        $units[] = $data->at($i);
                    }
                    $hint = self::didYouMean($grammar, $token->symbol, $units, $expected);
                    $hints = $hint === null ? [] : [$hint];
                }
                $message = $names === [] ? "unexpected $found" : 'expected ' . self::list($names) . ", found $found";
                $label = count($names) === 1
                    ? "expected {$names[0]} here"
                    : ($shown !== null ? 'unexpected token' : 'unexpected end of input');
                $code = 'syntax-error';
                break;
            case ParseStatus::LexicalError:
                [$message, $label, $code] = ['unexpected character ' . ($shown ?? 'end of input'), 'not recognised', 'lexical-error'];
                break;
            case ParseStatus::TokenError:
                [$message, $label, $code] = ['invalid token ' . ($shown ?? 'end of input'), 'invalid token', 'tokenizer-error'];
                break;
            default: // CommentError
                [$message, $label, $code] = ['unterminated comment', 'comment starts here', 'comment-error'];
        }
        if ($token === null) {
            return new Diagnostic('error', $code, $message, null, $sourceName, null, null, $expectedNames);
        }
        $where = new Range(
            new Position($token->offset, $token->line, $token->column),
            new Position($token->endOffset, $token->endLine, $token->endColumn),
        );
        $text = $data !== null ? self::unitsToString($data) : null;

        return new Diagnostic(
            'error',
            $code,
            $message,
            $label,
            $sourceName,
            $where,
            new Found($grammar->symbols[$token->symbol]->name, $text),
            $expectedNames,
            $hints,
        );
    }

    /**
     * Every error of a parse: the recovered errors in input order, or the single error, or [] for an accepted parse.
     *
     * @return list<Diagnostic>
     */
    public static function diagnoseAll(Grammar $grammar, ParseResult $result, string $sourceName = '<input>'): array
    {
        $out = [];
        foreach ($result->errors === [] ? [$result] : $result->errors as $r) {
            $d = self::diagnose($grammar, $r, $sourceName);
            if ($d !== null) {
                $out[] = $d;
            }
        }

        return $out;
    }

    /** Render step: the compiler-style message of a diagnostic; $text is the parsed input. */
    public static function renderText(Diagnostic $diagnostic, Utf16Text $text): string
    {
        $head = "{$diagnostic->severity}: {$diagnostic->message}";
        $where = $diagnostic->range;
        if ($where === null) {
            return $head;
        }
        $length = $where->end->offset - $where->start->offset;

        $lines = [$head, ...self::snippet(
            $text,
            $where->start->line,
            $where->start->column,
            $length,
            $diagnostic->label ?? '',
            $diagnostic->source,
        )];
        $pad = str_repeat(' ', strlen((string) $where->start->line));
        foreach ($diagnostic->hints as $hint) {
            $lines[] = "$pad = help: {$hint->message}";
        }

        return implode("\n", $lines);
    }

    /** Multi-line message for a failed parse, null when the parse was accepted: renderText(diagnose(...), $text). */
    public static function formatError(Grammar $grammar, ParseResult $result, Utf16Text $text, string $sourceName = '<input>'): ?string
    {
        $diagnostic = self::diagnose($grammar, $result, $sourceName);

        return $diagnostic === null ? null : self::renderText($diagnostic, $text);
    }

    /** UTF-8 text of UTF-16 units; a lone surrogate becomes U+FFFD. */
    private static function unitsToString(Utf16Slice $data): string
    {
        $out = '';
        $n = $data->length;
        for ($i = 0; $i < $n; $i++) {
            $u = $data->at($i);
            if ($u >= 0xD800 && $u <= 0xDBFF && $i + 1 < $n && ($lo = $data->at($i + 1)) >= 0xDC00 && $lo <= 0xDFFF) {
                $u = 0x10000 + (($u - 0xD800) << 10) + ($lo - 0xDC00);
                $i++;
            } elseif ($u >= 0xD800 && $u <= 0xDFFF) {
                $u = 0xFFFD;
            }
            $out .= mb_chr($u, 'UTF-8');
        }

        return $out;
    }

    // ---- JSON and LSP: one writer, so the output is byte-identical in every language ----

    private static function escape(string $text): string
    {
        $out = '"';
        $n = strlen($text);
        for ($i = 0; $i < $n; $i++) {
            $c = $text[$i];
            $o = ord($c);
            $out .= match (true) {
                $c === '"' => '\\"',
                $c === '\\' => '\\\\',
                $o === 8 => '\\b',
                $o === 9 => '\\t',
                $o === 10 => '\\n',
                $o === 12 => '\\f',
                $o === 13 => '\\r',
                $o < 0x20 => sprintf('\\u%04x', $o),
                default => $c,
            };
        }

        return $out . '"';
    }

    /** Values: null, int, string, list (array_is_list) and associative array (insertion-ordered). */
    private static function dump(mixed $value, bool $pretty, int $level = 0): string
    {
        if ($value === null) {
            return 'null';
        }
        if (is_int($value)) {
            return (string) $value;
        }
        if (is_string($value)) {
            return self::escape($value);
        }
        $isList = array_is_list($value);
        if ($value === []) {
            return '[]';
        }
        $items = [];
        foreach ($value as $k => $v) {
            $item = self::dump($v, $pretty, $level + 1);
            $items[] = $isList ? $item : self::escape((string) $k) . ':' . ($pretty ? ' ' : '') . $item;
        }
        [$open, $close] = $isList ? ['[', ']'] : ['{', '}'];
        if (!$pretty) {
            return $open . implode(',', $items) . $close;
        }
        $inner = str_repeat('  ', $level + 1);

        return $open . "\n" . $inner . implode(",\n" . $inner, $items) . "\n" . str_repeat('  ', $level) . $close;
    }

    /** @return array<string, int> */
    private static function positionArray(Position $p): array
    {
        return ['offset' => $p->offset, 'line' => $p->line, 'column' => $p->column];
    }

    /** @return ?array<string, ?string> */
    private static function foundArray(?Found $f): ?array
    {
        return $f === null ? null : ['symbol' => $f->symbol, 'text' => $f->text];
    }

    /** @return list<array<string, string>> */
    private static function hintsArray(Diagnostic $d): array
    {
        return array_map(
            static fn (Hint $h): array => ['kind' => $h->kind, 'message' => $h->message, 'replacement' => $h->replacement],
            $d->hints,
        );
    }

    /** @return array<string, mixed> */
    private static function jsonObject(Diagnostic $d): array
    {
        $where = $d->range === null ? null
            : ['start' => self::positionArray($d->range->start), 'end' => self::positionArray($d->range->end)];

        return [
            'severity' => $d->severity, 'code' => $d->code, 'message' => $d->message, 'label' => $d->label,
            'source' => $d->source, 'range' => $where, 'found' => self::foundArray($d->found),
            'expected' => array_values($d->expected), 'hints' => self::hintsArray($d),
        ];
    }

    /** @return array<string, mixed> */
    private static function lspObject(Diagnostic $d, string $tool): array
    {
        if ($d->range === null) {
            $start = $end = ['line' => 0, 'character' => 0];
        } else {
            $start = ['line' => $d->range->start->line - 1, 'character' => $d->range->start->column - 1];
            $end = ['line' => $d->range->end->line - 1, 'character' => $d->range->end->column - 1];
        }

        return [
            'range' => ['start' => $start, 'end' => $end], 'severity' => 1, 'code' => $d->code, 'source' => $tool,
            'message' => $d->message,
            'data' => ['file' => $d->source, 'label' => $d->label, 'found' => self::foundArray($d->found),
                'expected' => array_values($d->expected), 'hints' => self::hintsArray($d)],
        ];
    }

    /** One diagnostic as a JSON object: severity code message label source range found expected. */
    public static function renderJson(Diagnostic $diagnostic, bool $pretty = false): string
    {
        return self::dump(self::jsonObject($diagnostic), $pretty);
    }

    /** @param list<Diagnostic> $diagnostics */
    public static function renderJsonList(array $diagnostics, bool $pretty = false): string
    {
        return self::dump(array_map(self::jsonObject(...), $diagnostics), $pretty);
    }

    /** One diagnostic as a Language Server Protocol Diagnostic object (0-based range, severity 1 = Error). */
    public static function renderLsp(Diagnostic $diagnostic, bool $pretty = false, string $tool = 'kessels-gold'): string
    {
        return self::dump(self::lspObject($diagnostic, $tool), $pretty);
    }

    /** @param list<Diagnostic> $diagnostics */
    public static function renderLspList(array $diagnostics, bool $pretty = false, string $tool = 'kessels-gold'): string
    {
        return self::dump(array_map(static fn (Diagnostic $d): array => self::lspObject($d, $tool), $diagnostics), $pretty);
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
