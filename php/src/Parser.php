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
        $tokenizer = new DfaTokenizer($this->tables, $text);
        $machine = new LalrMachine($this->tables, $trimReductions ?? $this->trimReductions, $trace);
        /** @var list<Token> $commentStarts */
        $commentStarts = [];

        while (true) {
            $token = $tokenizer->nextToken();
            $kind = $symbols[$token->symbol]->kind;

            if ($commentStarts !== []) {
                if ($kind === SymbolKind::CommentStart) {
                    $commentStarts[] = $token;
                } elseif ($kind === SymbolKind::CommentEnd) {
                    array_pop($commentStarts);
                } elseif ($kind === SymbolKind::Eof) {
                    return new ParseResult(ParseStatus::CommentError, $commentStarts[array_key_last($commentStarts)]);
                }
                continue;
            }

            switch ($kind) {
                case SymbolKind::CommentStart:
                    $trace?->write('Parse: skipping comment.');
                    $commentStarts[] = $token;
                    continue 2;
                case SymbolKind::CommentLine:
                    $tokenizer->skipLineComment();
                    continue 2;
                case SymbolKind::Error:
                    return new ParseResult(ParseStatus::LexicalError, $token);
                case SymbolKind::WhiteSpace:
                    continue 2;
                case SymbolKind::NonTerminal:
                    $trace?->write("Error: tokenizer returned SYMBOLNONTERMINAL '{$token->dataText()}'.");

                    return new ParseResult(ParseStatus::TokenError, $token);
                default:
                    break;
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
