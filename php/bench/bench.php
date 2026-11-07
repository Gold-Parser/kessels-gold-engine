<?php

declare(strict_types=1);

/** Tokenizer-only and full-parse throughput. Usage: php bench.php GRAMMAR_DIR FILE [rounds] */

use Kessels\GoldEngine\DfaTokenizer;
use Kessels\GoldEngine\FlatTables;
use Kessels\GoldEngine\ParseStatus;
use Kessels\GoldEngine\Parser;
use Kessels\GoldEngine\Utf16Text;

spl_autoload_register(static function (string $class): void {
    $file = dirname(__DIR__) . '/src/' . str_replace('\\', '/', substr($class, strlen('Kessels\\GoldEngine\\'))) . '.php';
    if (str_starts_with($class, 'Kessels\\GoldEngine\\') && is_file($file)) {
        require $file;
    }
});
require $argv[1] . '/CalcGrammar.php';

$rounds = (int) ($argv[3] ?? 3);
$text = Utf16Text::fromFile($argv[2]);
$grammar = CalcGrammar::create();
$mb = $text->length() / 1e6;
$parser = new Parser($grammar, true);
$source = class_exists(FlatTables::class) ? new FlatTables($grammar) : $grammar;
$bestLex = $bestParse = INF;
$tokens = 0;
for ($r = 0; $r < $rounds; $r++) {
    $t = hrtime(true);
    $tk = new DfaTokenizer($source, $text);
    $count = 0;
    while ($tk->nextToken()->symbol !== 0) {
        $count++;
    }
    $tokens = $count;
    $bestLex = min($bestLex, (hrtime(true) - $t) / 1e9);

    $t = hrtime(true);
    $result = $parser->parse($text);
    if ($result->status !== ParseStatus::Accept) {
        fwrite(STDERR, "parse failed\n");
        exit(1);
    }
    unset($result);
    $bestParse = min($bestParse, (hrtime(true) - $t) / 1e9);
}
printf("input %.1f MB, %d tokens | tokenize %.3f s (%.2f MB/s) | parse %.3f s (%.2f MB/s)\n",
    $mb, $tokens, $bestLex, $mb / $bestLex, $bestParse, $mb / $bestParse);
