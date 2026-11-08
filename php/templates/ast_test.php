<?php

declare(strict_types=1);

// Evaluates a Calc expression through the generated typed AST (run by run_test.sh).
use CalcAst\Ast;
use CalcAst\AstNode;
use CalcAst\AstVisitor;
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
require_once __DIR__ . '/CalcGrammar.php';
require_once __DIR__ . '/CalcAst.php';

final class Evaluator extends AstVisitor
{
    public function visit_Ast_AddExp_AddExp_Plus_MultExp(\CalcAst\Ast_AddExp_AddExp_Plus_MultExp $n): mixed
    {
        return $n->children[0]->accept($this) + $n->children[2]->accept($this);
    }

    public function visit_Ast_AddExp_AddExp_Minus_MultExp(\CalcAst\Ast_AddExp_AddExp_Minus_MultExp $n): mixed
    {
        return $n->children[0]->accept($this) - $n->children[2]->accept($this);
    }

    public function visit_Ast_AddExp_MultExp(\CalcAst\Ast_AddExp_MultExp $n): mixed
    {
        return $n->children[0]->accept($this);
    }

    public function visit_Ast_MultExp_MultExp_Times_NegateExp(\CalcAst\Ast_MultExp_MultExp_Times_NegateExp $n): mixed
    {
        return $n->children[0]->accept($this) * $n->children[2]->accept($this);
    }

    public function visit_Ast_MultExp_MultExp_Div_NegateExp(\CalcAst\Ast_MultExp_MultExp_Div_NegateExp $n): mixed
    {
        return intdiv($n->children[0]->accept($this), $n->children[2]->accept($this));
    }

    public function visit_Ast_MultExp_NegateExp(\CalcAst\Ast_MultExp_NegateExp $n): mixed
    {
        return $n->children[0]->accept($this);
    }

    public function visit_Ast_NegateExp_Minus_Value(\CalcAst\Ast_NegateExp_Minus_Value $n): mixed
    {
        return -$n->children[1]->accept($this);
    }

    public function visit_Ast_NegateExp_Value(\CalcAst\Ast_NegateExp_Value $n): mixed
    {
        return $n->children[0]->accept($this);
    }

    public function visit_Ast_Value_Number(\CalcAst\Ast_Value_Number $n): mixed
    {
        return (int) $n->children[0]->text();
    }

    public function visit_Ast_Value_Lparen_AddExp_Rparen(\CalcAst\Ast_Value_Lparen_AddExp_Rparen $n): mixed
    {
        return $n->children[1]->accept($this);
    }
}

final class Counter extends AstVisitor
{
    public int $nodes = 0;

    public function visit_default(AstNode $node): mixed
    {
        $this->nodes++;
        return parent::visit_default($node);
    }
}

$grammar = CalcGrammar::create();
$parser = new Parser($grammar);
$result = $parser->parse(Utf16Text::fromString('10 / 2 + 1 * (3 - 4) - -5'), false);
$root = Ast::build($result->token);
$counter = new Counter();
$root->accept($counter);
echo 'value: ', $root->accept(new Evaluator()), "\n";
echo 'root: ', $root->name(), ' rule ', $root->rule(), ' head ', $root->head(), "\n";
echo 'nodes: ', $counter->nodes, ' text: ', $root->text(), "\n";

// tree utilities on the generic parse tree
$top = $result->token;
echo 'terminals: ', implode(' ', array_map(static fn ($t) => $t->dataText(), iterator_to_array(Tree::terminals($top), false))), "\n";
echo 'numbers: ', implode(',', array_map(static fn ($t) => $t->dataText(), Tree::findAll($top, static fn ($t) => Tree::symbolName($grammar, $t) === 'Number'))), "\n";
echo 'named: ', count(Tree::childrenNamed($grammar, $top, 'Add Exp')), ' ', Tree::text(Tree::childNamed($grammar, $top, 'Mult Exp')), "\n";
$depth = 0;
$maxDepth = 0;
Tree::visit($top, static function ($t) use (&$depth, &$maxDepth) { $depth++; $maxDepth = max($maxDepth, $depth); return true; }, static function ($t) use (&$depth) { $depth--; });
echo 'depth: ', $maxDepth, "\n";
$entered = 0;
Tree::visit($top, static function ($t) use (&$entered, $grammar) { $entered++; return Tree::symbolName($grammar, $t) !== 'Value'; });
echo 'skip-value: ', $entered, "\n";
echo 'sexp: ', Tree::toSexp($grammar, $top), "\n";
$small = $parser->parse(Utf16Text::fromString('(1 + 2) * 3'), true)->token;
echo "pretty:\n", Tree::toSexp($grammar, $small, true), "\n";
