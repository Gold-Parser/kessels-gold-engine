<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** Result of one LalrMachine::feed() call. */
enum LalrResult
{
    case SyntaxError;
    case Accept;
    case Shift;
    case Goto;
}
