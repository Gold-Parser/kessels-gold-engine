<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 *
 * Usage: php sample/sample.php
 */

use Kessels\GoldEngine\ConsoleTrace;
use Kessels\GoldEngine\Grammar;
use Kessels\GoldEngine\LexStatus;
use Kessels\GoldEngine\Lexer;
use Kessels\GoldEngine\ParseResult;
use Kessels\GoldEngine\ParseStatus;
use Kessels\GoldEngine\Parser;
use Kessels\GoldEngine\SymbolKind;
use Kessels\GoldEngine\Sample\SumGrammar;
use Kessels\GoldEngine\Token;
use Kessels\GoldEngine\Tree;
use Kessels\GoldEngine\Utf16Text;

// Tiny PSR-4 autoloader so no composer install is needed.
spl_autoload_register(static function (string $class): void {
    $prefixes = [
        'Kessels\\GoldEngine\\Sample\\' => __DIR__ . '/',
        'Kessels\\GoldEngine\\' => dirname(__DIR__) . '/src/',
    ];
    foreach ($prefixes as $prefix => $dir) {
        if (str_starts_with($class, $prefix)) {
            $file = $dir . str_replace('\\', '/', substr($class, strlen($prefix))) . '.php';
            if (is_file($file)) {
                require $file;
            }

            return;
        }
    }
});

function dump(Grammar $grammar, Token $token, int $depth): void
{
    $indent = str_repeat('  ', $depth);
    $name = $grammar->symbols[$token->symbol]->name;
    if ($token->isReduction()) {
        $rule = $token->reductionRule;
        echo "$indent$name [rule $rule: {$grammar->rules[$rule]->description}] @{$token->line}:{$token->column}\n";
        foreach ($token->children as $child) {
            dump($grammar, $child, $depth + 1);
        }
    } else {
        echo "$indent$name '{$token->dataText()}' @{$token->line}:{$token->column}\n";
    }
}

function span(Token $token): string
{
    return "{$token->line}:{$token->column}-{$token->endLine}:{$token->endColumn} @{$token->offset}..{$token->endOffset}";
}

function lexLine(Grammar $grammar, LexStatus $status, Token $token): string
{
    $text = $token->data === null ? '' : " '{$token->dataText()}'";

    return "{$status->value} {$grammar->symbols[$token->symbol]->name}$text " . span($token);
}

function isEof(Grammar $grammar, Lexer $lexer, Token $token): bool
{
    return $lexer->status === LexStatus::Ok && $grammar->symbols[$token->symbol]->kind === SymbolKind::Eof;
}

/** @return list<string> */
function lexWhole(Grammar $grammar, string $source): array
{
    $lexer = new Lexer($grammar, Utf16Text::fromString($source));
    $lines = [];
    while (true) {
        $token = $lexer->next();
        $lines[] = lexLine($grammar, $lexer->status, $token);
        if (isEof($grammar, $lexer, $token)) {
            return $lines;
        }
    }
}

/** @return list<string> */
function lexChunked(Grammar $grammar, string $source, int $size): array
{
    $lexer = Lexer::streaming($grammar);
    $lines = [];
    $drain = static function () use ($grammar, $lexer, &$lines): void {
        while (true) {
            $token = $lexer->next();
            if ($lexer->status === LexStatus::NeedMore) {
                return;
            }
            $lines[] = lexLine($grammar, $lexer->status, $token);
            if (isEof($grammar, $lexer, $token)) {
                return;
            }
        }
    };
    foreach (str_split($source, $size) as $piece) {
        $lexer->feed($piece);
        $drain();
    }
    $lexer->finish();
    $drain();

    return $lines;
}

function dumpSpans(Grammar $grammar, Token $token, int $depth): void
{
    $text = $token->isReduction() ? '' : " '{$token->dataText()}'";
    echo str_repeat('  ', $depth), $grammar->symbols[$token->symbol]->name, $text, ' ', span($token), "\n";
    foreach ($token->children as $child) {
        dumpSpans($grammar, $child, $depth + 1);
    }
}

function report(Grammar $grammar, ParseResult $result): void
{
    echo 'status: ', $result->status->name, "\n";
    if ($result->status === ParseStatus::SyntaxError) {
        echo "lalr state: {$result->lalrState}\n";
    }
    if ($result->isAccepted()) {
        if ($result->token !== null) {
            dump($grammar, $result->token, 0);
        } else {
            echo "(no tokens)\n";
        }
    } elseif ($result->token !== null) {
        echo "token: '{$result->token->dataText()}' @{$result->token->line}:{$result->token->column}\n";
    }
    echo "\n";
}

$grammar = SumGrammar::create();
$parser = new Parser($grammar);

$run = static function (string $title, string $input, bool $trim, ?ConsoleTrace $trace = null) use ($parser, $grammar): void {
    echo "== $title ==\n";
    report($grammar, $parser->parseString($input, $trim, $trace));
};

$run('A: string, trim=off', "1 + 2 /* block */ + 3 // trailing\n", false);
$run('B: string, trim=on', "1 + 2 /* block */ + 3 // trailing\n", true);

// Case C: parse from a file (UTF-8 on disk, BOM sniffing applies).
$file = tempnam(sys_get_temp_dir(), 'gold');
try {
    file_put_contents($file, "40 +\r\n  2\r\n");
    echo "== C: file with CRLF, trim=on ==\n";
    report($grammar, $parser->parseFile($file, true));
} finally {
    unlink($file);
}

$run('D: syntax error', '1 + + 2', false);
$run('E: lexical error', '1 $ 2', false);
$run('F: unterminated comment', '1 + /* never closed', false);
$run('G: empty input', '', false);
$run('H: unicode whitespace', "1\u{00A0}+\u{3000}2", false);
$run('I: trace, trim=on', '1 + 2', true, new ConsoleTrace());
$run('J: syntax error at first token', '+ 1', false);
$run('K: nested comments', '1 /* a /* b */ c */ + 2', true);
$run('L: line comment at EOF', '1 + 2 // no newline', true);
$run('M: lone CR and CRLF line breaks', "1\r+\r\n2", true);

$mixed = "40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4";
echo "== N: lexer-only token list with positions ==\n", implode("\n", lexWhole($grammar, $mixed)), "\n\n";

echo "== O: chunked lexing equals whole-text lexing ==\n";
foreach ([$mixed, '1 $ 2', '1 + /* never closed', "7 // tail\r\n+ 8"] as $index => $source) {
    $whole = lexWhole($grammar, $source);
    $same = true;
    for ($size = 1; $size <= strlen($source); $size++) {
        $same = $same && lexChunked($grammar, $source, $size) === $whole;
    }
    echo 'input ', $index + 1, ': ', count($whole), ' tokens, chunk sizes 1..', strlen($source), ' ', $same ? 'identical' : 'DIFFER', "\n";
    foreach ($whole as $line) {
        if (!str_starts_with($line, 'Ok ')) {
            echo "  problem: $line\n";
        }
    }
}
echo "\n";

echo "== P: parse tree spans ==\n";
dumpSpans($grammar, $parser->parse(Utf16Text::fromString("1 +\n 22 + 3"), true)->token, 0);
echo "\n";

$root = $parser->parse(Utf16Text::fromString("1 +\n 22 + 3"), true)->token;
$name = static fn (Token $t): string => Tree::symbolName($grammar, $t);
echo "== Q: tree utilities ==\n";
echo 'sexp: ', Tree::toSexp($grammar, $root), "\n";
echo "pretty:\n", Tree::toSexp($grammar, $root, true), "\n";
echo 'text: ', Tree::text($root), "\n";
echo 'terminals: ', implode(' | ', array_map(static fn (Token $t): string => $t->dataText(), iterator_to_array(Tree::terminals($root), false))), "\n";
echo 'walk: ', implode(' ', array_map($name, iterator_to_array(Tree::walk($root), false))), "\n";
echo 'find_all Number: ', implode(' ', array_map(static fn (Token $t): string => $t->dataText(), Tree::findAll($root, static fn (Token $t): bool => $name($t) === 'Number'))), "\n";
echo 'find_first +: ', span(Tree::findFirst($root, static fn (Token $t): bool => $name($t) === '+')), "\n";
echo 'find_first Nope: ', Tree::findFirst($root, static fn (Token $t): bool => $name($t) === 'Nope') === null ? '(none)' : 'found', "\n";
echo 'child_named Expr: ', Tree::toSexp($grammar, Tree::childNamed($grammar, $root, 'Expr')), "\n";
echo 'children_named +: ', count(Tree::childrenNamed($grammar, $root, '+')), "\n";
echo 'child_named Nope: ', Tree::childNamed($grammar, $root, 'Nope') === null ? '(none)' : 'found', "\n";
$events = [];
Tree::visit(
    $root,
    static function (Token $t) use (&$events, $name): bool {
        $events[] = '>' . $name($t);
        return $name($t) !== 'Expr';
    },
    static function (Token $t) use (&$events, $name): void {
        $events[] = '<' . $name($t);
    },
);
echo 'visit (skip Expr children): ', implode(' ', $events), "\n";
echo 'quoting: ', implode(' ', array_map(Tree::atom(...), ['a "b"\\', '', 'x;y', "tab\there"])), "\n";
$deep = $parser->parse(Utf16Text::fromString('1' . str_repeat(' + 1', 20000)), true)->token;
echo 'deep: ', iterator_count(Tree::walk($deep)), ' tokens, ', iterator_count(Tree::terminals($deep)), ' terminals, sexp ',
    strlen(Tree::toSexp($grammar, $deep)), ' chars, text ', strlen(Tree::text($deep)), " chars\n\n";
