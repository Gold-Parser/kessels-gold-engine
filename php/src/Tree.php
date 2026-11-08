<?php

declare(strict_types=1);

/**
 * Tree utilities: walking, visiting, searching, text extraction and S-expressions.
 *
 * An add-on: nothing in the engine core uses it. Every method is iterative, so very deep trees (long
 * left-recursive chains) are safe. Identical in design in every language port; see docs/TREE.md.
 */

namespace Kessels\GoldEngine;

use Closure;
use Generator;

final class Tree
{
    /**
     * Every token of the tree, parents before children, children in order (pre-order).
     *
     * @return Generator<int, Token>
     */
    public static function walk(Token $root): Generator
    {
        $stack = [$root];
        while ($stack !== []) {
            $token = array_pop($stack);
            yield $token;
            for ($i = count($token->children) - 1; $i >= 0; $i--) {
                $stack[] = $token->children[$i];
            }
        }
    }

    /**
     * Depth-first visit with callbacks. enter($token) runs before the children; returning false skips them
     * (leave still runs). leave($token) runs after the children. Either callback may be null.
     *
     * @param (Closure(Token): mixed)|null $enter
     * @param (Closure(Token): mixed)|null $leave
     */
    public static function visit(Token $root, ?Closure $enter = null, ?Closure $leave = null): void
    {
        $stack = [[$root, false]];
        while ($stack !== []) {
            [$token, $leaving] = array_pop($stack);
            if ($leaving) {
                if ($leave !== null) {
                    $leave($token);
                }
                continue;
            }
            $descend = $enter === null || $enter($token) !== false;
            $stack[] = [$token, true];
            if ($descend) {
                for ($i = count($token->children) - 1; $i >= 0; $i--) {
                    $stack[] = [$token->children[$i], false];
                }
            }
        }
    }

    /**
     * The terminals of the tree in source order.
     *
     * @return Generator<int, Token>
     */
    public static function terminals(Token $root): Generator
    {
        foreach (self::walk($root) as $token) {
            if (!$token->isReduction()) {
                yield $token;
            }
        }
    }

    /** The texts of all terminals concatenated (no separators). */
    public static function text(Token $root): string
    {
        $out = '';
        foreach (self::terminals($root) as $token) {
            $out .= $token->dataText();
        }
        return $out;
    }

    /** Name of the token's symbol (for a reduction: the rule's nonterminal). */
    public static function symbolName(Grammar $grammar, Token $token): string
    {
        return $grammar->symbols[$token->symbol]->name;
    }

    /**
     * All tokens (pre-order) for which $predicate is true.
     *
     * @param Closure(Token): bool $predicate
     * @return list<Token>
     */
    public static function findAll(Token $root, Closure $predicate): array
    {
        $found = [];
        foreach (self::walk($root) as $token) {
            if ($predicate($token)) {
                $found[] = $token;
            }
        }
        return $found;
    }

    /**
     * The first token (pre-order) for which $predicate is true, else null.
     *
     * @param Closure(Token): bool $predicate
     */
    public static function findFirst(Token $root, Closure $predicate): ?Token
    {
        foreach (self::walk($root) as $token) {
            if ($predicate($token)) {
                return $token;
            }
        }
        return null;
    }

    /**
     * The direct children whose symbol is called $name.
     *
     * @return list<Token>
     */
    public static function childrenNamed(Grammar $grammar, Token $token, string $name): array
    {
        return array_values(array_filter(
            $token->children,
            static fn (Token $child): bool => self::symbolName($grammar, $child) === $name,
        ));
    }

    /** The first direct child whose symbol is called $name, else null. */
    public static function childNamed(Grammar $grammar, Token $token, string $name): ?Token
    {
        foreach ($token->children as $child) {
            if (self::symbolName($grammar, $child) === $name) {
                return $child;
            }
        }
        return null;
    }

    /**
     * The tree as an S-expression. A reduction is "(Name child ...)" with spaces in the name written as "_";
     * a terminal is its text. Text is written bare when it is non-empty and made of the characters "!".."~"
     * except ( ) " ; \ ; otherwise it is double-quoted with \", \\, \n, \r and \t escapes.
     *
     * $pretty puts every child of a reduction that has a reduction child on its own line, indented two
     * spaces per level; a reduction whose children are all terminals stays on one line.
     */
    public static function toSexp(Grammar $grammar, Token $root, bool $pretty = false): string
    {
        $out = [];
        $stack = []; // frame: [token, next child index, indent, block]
        $open = static function (Token $token, int $indent, bool $newline) use (&$out, &$stack, $grammar, $pretty): void {
            $block = false;
            if ($pretty) {
                foreach ($token->children as $child) {
                    if ($child->isReduction()) {
                        $block = true;
                        break;
                    }
                }
            }
            if ($newline) {
                $out[] = "\n" . str_repeat('  ', $indent);
            }
            $out[] = '(' . self::atom(str_replace(' ', '_', self::symbolName($grammar, $token)));
            $stack[] = [$token, 0, $indent, $block];
        };

        if ($root->isReduction()) {
            $open($root, 0, false);
        } else {
            $out[] = self::atom($root->dataText());
        }
        while ($stack !== []) {
            $top = count($stack) - 1;
            [$token, $index, $indent, $block] = $stack[$top];
            if ($index >= count($token->children)) {
                $out[] = ')';
                array_pop($stack);
                continue;
            }
            $stack[$top][1]++;
            $child = $token->children[$index];
            if ($child->isReduction()) {
                if (!$block) {
                    $out[] = ' ';
                }
                $open($child, $indent + 1, $block);
            } elseif ($block) {
                $out[] = "\n" . str_repeat('  ', $indent + 1) . self::atom($child->dataText());
            } else {
                $out[] = ' ' . self::atom($child->dataText());
            }
        }
        return implode('', $out);
    }

    /** $value as an S-expression atom: bare when safe, otherwise quoted and escaped (see toSexp). */
    public static function atom(string $value): string
    {
        if ($value !== '' && preg_match('/^[!-~]+$/D', $value) === 1 && strpbrk($value, "()\";\\") === false) {
            return $value;
        }
        return '"' . strtr($value, ['\\' => '\\\\', '"' => '\\"', "\n" => '\\n', "\r" => '\\r', "\t" => '\\t']) . '"';
    }
}
