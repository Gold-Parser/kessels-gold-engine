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

    public function __construct(
        private readonly Grammar $grammar,
        private readonly bool $trimReductions = false,
        private readonly ?ParseTrace $trace = null,
    ) {
        $this->tables = new FlatTables($grammar);
    }

    /** Per-call $trimReductions / $trace override the constructor defaults when given. */
    public function parse(Utf16Text $text, ?bool $trimReductions = null, ?ParseTrace $trace = null): ParseResult
    {
        if ($text->length() === 0) {
            return new ParseResult(ParseStatus::Accept);
        }
        $trace ??= $this->trace;
        $symbols = $this->grammar->symbols;
        $lexer = new Lexer($this->tables, $text, $trace);
        $machine = new LalrMachine($this->tables, $trimReductions ?? $this->trimReductions, $trace);

        while (true) {
            $token = $lexer->next();
            if ($lexer->status !== LexStatus::Ok) {
                return new ParseResult(match ($lexer->status) {
                    LexStatus::LexicalError => ParseStatus::LexicalError,
                    LexStatus::TokenError => ParseStatus::TokenError,
                    default => ParseStatus::CommentError,
                }, $token);
            }

            if ($trace !== null) {
                $value = $token->data === null ? '(null)' : $token->dataText();
                $trace->write(
                    "Token Read: Lalr={$machine->state()} Symbol={$symbols[$token->symbol]->name}[{$token->symbol}] Value='$value'"
                );
            }
            $result = $machine->feed($token);
            if ($result === LalrResult::SyntaxError) {
                return new ParseResult(ParseStatus::SyntaxError, $token, $machine->state(), $machine->errorStack());
            }
            if ($result === LalrResult::Accept) {
                return new ParseResult(ParseStatus::Accept, $machine->top());
            }
        }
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
