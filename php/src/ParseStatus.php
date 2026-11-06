<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** Parse outcomes (values equal the C PARSE* defines). */
enum ParseStatus: int
{
    case Accept = 0;
    case LexicalError = 1;
    case TokenError = 2;
    case SyntaxError = 3;
    case CommentError = 4;
    case MemoryError = 5;
}
