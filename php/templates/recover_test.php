<?php

declare(strict_types=1);

// Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (see run_test.sh).
// The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
use Kessels\GoldEngine\Diagnostics;
use Kessels\GoldEngine\Parser;
use Kessels\GoldEngine\Tree;
use Kessels\GoldEngine\Utf16Text;

spl_autoload_register(static function (string $class): void {
    $prefix = 'Kessels\\GoldEngine\\';
    if (str_starts_with($class, $prefix)) {
        $file = getenv('GOLD_ENGINE_SRC') . '/' . substr($class, strlen($prefix)) . '.php';
        if (is_file($file)) {
            require_once $file;
        }
    }
});
require_once __DIR__ . '/StmtsGrammar.php';

$grammar = StmtsGrammar::create();
$sync = [';', '}'];
$cases = [
    ['1 + 2; 3 * 4;', $sync, 100],
    ['1 + ; 2 * 3;', $sync, 100],
    ['1 2; 3 + ; 4 * ; 5;', $sync, 100],
    ['{ 1 + ; 2; } 3;', $sync, 100],
    ['1 + 2; $ 3; 4 @ 5;', $sync, 100],
    ['(1 +; 2; 3;', $sync, 100],
    ['4; (1 + ; 5;', $sync, 100],
    ['1 + 2', $sync, 100],
    ['1; 2 + 3', $sync, 100],
    ["1 +\n;\n2 * ;\n3;", $sync, 100],
    ['1 2; 3 + ; 4 * ; 5;', $sync, 2],
    ['1 + ; 2;', [], 100],
];

foreach ($cases as $index => [$source, $syncTokens, $limit]) {
    $parser = new Parser($grammar, true, null, $syncTokens, $limit);
    $text = Utf16Text::fromString($source);
    $result = $parser->parse($text);
    $label = $limit !== 100 ? 'max_errors=2' : ($syncTokens === [] ? 'no recovery' : 'sync ; }');
    echo '== ', $index + 1, ': ', str_replace("\n", '\\n', $source), "  [$label] ==\n";
    echo 'status: ', $result->status->name, "\n";
    echo 'errors: ', count($result->errors), "\n";
    echo 'truncated: ', $result->truncated ? 'true' : 'false', "\n";
    echo 'tree: ', $result->tree !== null ? Tree::toSexp($grammar, $result->tree) : '(none)', "\n";
    $message = Diagnostics::formatErrors($grammar, $result, $text, 'input.txt');
    if ($message !== null) {
        echo "diagnostics:\n", $message, "\n";
        $errors = Diagnostics::diagnoseAll($grammar, $result, 'input.txt');
        echo "json:\n", Diagnostics::renderJsonList($errors), "\n";
        echo "lsp:\n", Diagnostics::renderLspList($errors), "\n";
    }
    echo "\n";
}

try {
    new Parser($grammar, false, null, ['nope']);
    echo "unknown sync token: accepted (wrong)\n";
} catch (InvalidArgumentException) {
    echo "unknown sync token: rejected\n";
}
