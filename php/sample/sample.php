<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 *
 * Usage: php sample/sample.php
 */

use Kessels\GoldEngine\ConsoleTrace;
use Kessels\GoldEngine\Grammar;
use Kessels\GoldEngine\ParseResult;
use Kessels\GoldEngine\ParseStatus;
use Kessels\GoldEngine\Parser;
use Kessels\GoldEngine\Sample\SumGrammar;
use Kessels\GoldEngine\Token;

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
