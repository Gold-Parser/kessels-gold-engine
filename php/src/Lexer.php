<?php

declare(strict_types=1);

/**
 * Lexer-only and chunked access to the tokenizer (comments and white space handled).
 * Added on top of the Kessels engine port; the layout is identical in every language port.
 * The parser itself reads its tokens through this class, so both always agree.
 */

namespace Kessels\GoldEngine;

use Generator;
use InvalidArgumentException;
use LogicException;

/**
 * Yields the significant terminals of an input: no tree, no LALR machine.
 *
 * White space and comments (nested block comments and line comments) are skipped exactly like the parser
 * does. Tokens are zero-copy views of the text. After EOF the EOF token is returned again on every call.
 * A lexical error does not stop the lexer; it continues behind the character.
 */
final class Lexer implements \IteratorAggregate
{
    public LexStatus $status = LexStatus::Ok;
    public ?Token $errorToken = null;

    private DfaTokenizer $tokenizer;
    private readonly FlatTables $tables;
    private bool $streaming = false;
    private bool $skippingLine = false;
    /** @var list<Token> */
    private array $comments = [];

    public function __construct(FlatTables|Grammar $tables, Utf16Text $text, private readonly ?ParseTrace $trace = null)
    {
        $this->tables = $tables instanceof FlatTables ? $tables : new FlatTables($tables);
        $this->tokenizer = new DfaTokenizer($this->tables, $text);
    }

    /**
     * A lexer that receives its input in pieces: feed() chunks, then finish().
     *
     * A token is only returned when it is certain that more input cannot change it, so the token stream
     * (symbols, text, line, column, offsets) is identical for every way of cutting the input. Tokens are
     * views into the current buffer and stay valid until the next feed().
     */
    public static function streaming(FlatTables|Grammar $tables, ?ParseTrace $trace = null): self
    {
        $lexer = new self($tables, Utf16Text::fromString(''), $trace);
        $lexer->streaming = true;
        $lexer->tokenizer = new DfaTokenizer($lexer->tables, Utf16Text::fromString(''), final: false);

        return $lexer;
    }

    /** Appends input (streaming lexers only). Chunks may split tokens, surrogate pairs and CR LF. */
    public function feed(string|Utf16Text $chunk): void
    {
        if (!$this->streaming) {
            throw new LogicException('feed() needs a lexer created with Lexer::streaming()');
        }
        $old = $this->tokenizer;
        if ($old->final) {
            throw new LogicException('feed() after finish()');
        }
        if (is_string($chunk)) {
            $chunk = Utf16Text::fromString($chunk);
        }
        $this->tokenizer = new DfaTokenizer(
            $this->tables,
            Utf16Text::fromUtf16LE($old->remainingBytes() . $chunk->bytesFrom(0)),
            $old->line(),
            $old->column(),
            $old->offset(),
            false,
        );
    }

    /** Declares the input complete (streaming lexers only). */
    public function finish(): void
    {
        if ($this->streaming) {
            $this->tokenizer->final = true;
        }
    }

    public function line(): int
    {
        return $this->tokenizer->line();
    }

    public function column(): int
    {
        return $this->tokenizer->column();
    }

    public function offset(): int
    {
        return $this->tokenizer->offset();
    }

    /** The next significant token, or null when the status is NeedMore. */
    public function next(): ?Token
    {
        $symbols = $this->tables->grammar->symbols;
        $tokenizer = $this->tokenizer;
        while (true) {
            if ($this->skippingLine) {
                if (!$tokenizer->skipLineComment()) {
                    $this->status = LexStatus::NeedMore;

                    return null;
                }
                $this->skippingLine = false;
            }
            $token = $tokenizer->nextToken();
            if ($token === null) {
                $this->status = LexStatus::NeedMore;

                return null;
            }
            $kind = $symbols[$token->symbol]->kind;

            if ($this->comments !== []) {
                if ($kind === SymbolKind::CommentStart) {
                    $this->comments[] = $token;
                } elseif ($kind === SymbolKind::CommentEnd) {
                    array_pop($this->comments);
                } elseif ($kind === SymbolKind::Eof) {
                    $token = $this->comments[array_key_last($this->comments)];
                    $this->comments = [];

                    return $this->fail(LexStatus::CommentError, $token);
                }
                continue;
            }

            switch ($kind) {
                case SymbolKind::CommentStart:
                    $this->trace?->write('Parse: skipping comment.');
                    $this->comments[] = $token;
                    continue 2;
                case SymbolKind::CommentLine:
                    $this->skippingLine = true;
                    continue 2;
                case SymbolKind::Error:
                    return $this->fail(LexStatus::LexicalError, $token);
                case SymbolKind::WhiteSpace:
                    continue 2;
                case SymbolKind::NonTerminal:
                    $this->trace?->write("Error: tokenizer returned SYMBOLNONTERMINAL '{$token->dataText()}'.");

                    return $this->fail(LexStatus::TokenError, $token);
                default:
                    $this->status = LexStatus::Ok;

                    return $token;
            }
        }
    }

    /**
     * Terminals until EOF (not yielded), an error or, when streaming, the end of the fed input. Afterwards
     * $status tells which of those happened; iterating again continues.
     *
     * @return Generator<int, Token>
     */
    public function getIterator(): Generator
    {
        $symbols = $this->tables->grammar->symbols;
        while (true) {
            $token = $this->next();
            if ($token === null || $this->status !== LexStatus::Ok || $symbols[$token->symbol]->kind === SymbolKind::Eof) {
                return;
            }
            yield $token;
        }
    }

    private function fail(LexStatus $status, Token $token): Token
    {
        $this->status = $status;
        $this->errorToken = $token;

        return $token;
    }
}
