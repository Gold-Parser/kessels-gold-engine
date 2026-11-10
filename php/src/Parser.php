<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** Driver loop: comments, whitespace, error kinds. Stateless between parse() calls, reusable. */
final class Parser
{
    private readonly FlatTables $tables;

    /** @var array<int, true> symbol index => true, the synchronizing terminals */
    private readonly array $sync;

    /**
     * @param list<string> $syncTokens names of terminals to resynchronize on after a syntax error (e.g. [';', '}']);
     *                                 empty = stop at the first error. An unknown name or a nonterminal throws
     *                                 \InvalidArgumentException.
     * @param int $maxErrors with recovery: stop after this many errors
     */
    public function __construct(
        private readonly Grammar $grammar,
        private readonly bool $trimReductions = false,
        private readonly ?ParseTrace $trace = null,
        array $syncTokens = [],
        private readonly int $maxErrors = 100,
    ) {
        $this->tables = new FlatTables($grammar);
        $byName = [];
        foreach ($grammar->symbols as $index => $symbol) {
            if ($symbol->kind === SymbolKind::Terminal) {
                $byName[$symbol->name] = $index;
            }
        }
        $sync = [];
        foreach ($syncTokens as $name) {
            if (!isset($byName[$name])) {
                throw new \InvalidArgumentException("unknown synchronizing token: $name");
            }
            $sync[$byName[$name]] = true;
        }
        $this->sync = $sync;
    }

    /** Per-call $trimReductions / $trace override the constructor defaults when given. */
    public function parse(Utf16Text $text, ?bool $trimReductions = null, ?ParseTrace $trace = null): ParseResult
    {
        if ($text->length() === 0) {
            return new ParseResult(ParseStatus::Accept);
        }
        $trace ??= $this->trace;
        $symbols = $this->grammar->symbols;
        $sync = $this->sync;
        $recover = $sync !== [];
        $maxErrors = $this->maxErrors;
        $lexer = new Lexer($this->tables, $text, $trace);
        $machine = new LalrMachine($this->tables, $trimReductions ?? $this->trimReductions, $trace);
        /** @var list<ParseResult> $errors */
        $errors = [];
        $finish = static function (?Token $tree, bool $truncated = false) use (&$errors): ParseResult {
            $first = $errors[0];

            return new ParseResult($first->status, $first->token, $first->lalrState, $first->lalrStack, $errors, $tree, $truncated);
        };

        $skipping = false; // after a syntax error: dropping tokens until a synchronizing token
        $token = null;
        while (true) {
            if ($token === null) {
                $token = $lexer->next();
                if ($lexer->status !== LexStatus::Ok) {
                    $failure = new ParseResult(match ($lexer->status) {
                        LexStatus::LexicalError => ParseStatus::LexicalError,
                        LexStatus::TokenError => ParseStatus::TokenError,
                        default => ParseStatus::CommentError,
                    }, $token);
                    $broken = $lexer->status === LexStatus::TokenError;
                    $token = null;
                    if (!$recover || $broken) {
                        if ($errors !== []) {
                            $errors[] = $failure;

                            return $finish(null);
                        }

                        return $failure;
                    }
                    $errors[] = $failure; // lexical and comment errors: report, drop the token, go on
                    if (count($errors) >= $maxErrors) {
                        return $finish(null, true);
                    }
                    continue;
                }
            }
            $symbol = $token->symbol;
            $atEnd = $symbols[$symbol]->kind === SymbolKind::Eof;

            if ($skipping) {
                // Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts.
                if ((!isset($sync[$symbol]) && !$atEnd) || !$this->resync($machine, $symbol)) {
                    if ($atEnd) {
                        return $finish(null);
                    }
                    $token = null;
                    continue;
                }
                $skipping = false;
            }

            if ($trace !== null) {
                $value = $token->data === null ? '(null)' : $token->dataText();
                $trace->write(
                    "Token Read: Lalr={$machine->state()} Symbol={$symbols[$token->symbol]->name}[{$token->symbol}] Value='$value'"
                );
            }
            $result = $machine->feed($token);
            if ($result === LalrResult::SyntaxError) {
                $failure = new ParseResult(ParseStatus::SyntaxError, $token, $machine->state(), $machine->errorStack());
                if (!$recover) {
                    return $failure;
                }
                $errors[] = $failure;
                if (count($errors) >= $maxErrors) {
                    return $finish(null, true);
                }
                $skipping = true; // the offending token is looked at again: it may be the synchronizing token
                continue;
            }
            $token = null;
            if ($result === LalrResult::Accept) {
                $root = $machine->top();
                if ($errors !== []) {
                    return $finish($root);
                }

                return new ParseResult(ParseStatus::Accept, $root, tree: $recover ? $root : null);
            }
        }
    }

    /** Cut the stack at the deepest entry that accepts $symbol; false if no entry does. */
    private function resync(LalrMachine $machine, int $symbol): bool
    {
        for ($height = $machine->height(); $height >= 0; $height--) {
            if ($machine->acceptsAt($height, $symbol)) {
                $machine->truncate($height);

                return true;
            }
        }

        return false;
    }

    public function parseString(string $utf8, ?bool $trimReductions = null, ?ParseTrace $trace = null): ParseResult
    {
        return $this->parse(Utf16Text::fromString($utf8), $trimReductions, $trace);
    }

    public function parseFile(string $path, ?bool $trimReductions = null, ?ParseTrace $trace = null): ParseResult
    {
        return $this->parse(Utf16Text::fromFile($path), $trimReductions, $trace);
    }
}
