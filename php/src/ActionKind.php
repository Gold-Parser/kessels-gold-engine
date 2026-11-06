<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** LALR action kinds (values equal the C ACTION* defines). */
enum ActionKind: int
{
    case Shift = 1;
    case Reduce = 2;
    case Goto = 3;
    case Accept = 4;
}
