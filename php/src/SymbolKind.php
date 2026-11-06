<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** Kinds of grammar symbols (values equal the C SYMBOL* defines). */
enum SymbolKind: int
{
    case NonTerminal = 0;
    case Terminal = 1;
    case WhiteSpace = 2;
    case Eof = 3;
    case CommentStart = 4;
    case CommentEnd = 5;
    case CommentLine = 6;
    case Error = 7;
}
