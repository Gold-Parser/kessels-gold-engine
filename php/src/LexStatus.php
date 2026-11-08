<?php

declare(strict_types=1);

/**
 * Lexer-only and chunked access to the tokenizer; added on top of the Kessels engine port.
 */

namespace Kessels\GoldEngine;

/** Outcome of the last Lexer::next() call. */
enum LexStatus: string
{
    /** A terminal, or the EOF token once the input is complete. */
    case Ok = 'Ok';
    /** Chunked input: call feed() or finish(), then next() again. */
    case NeedMore = 'NeedMore';
    /** The token is the unrecognised character. */
    case LexicalError = 'LexicalError';
    /** The tables produced a non-terminal (corrupt grammar). */
    case TokenError = 'TokenError';
    /** End of input inside a block comment; the token is the innermost comment start. */
    case CommentError = 'CommentError';
}
