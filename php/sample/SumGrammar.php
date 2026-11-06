<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine\Sample;

use Kessels\GoldEngine\ActionKind;
use Kessels\GoldEngine\CharSet;
use Kessels\GoldEngine\DfaEdge;
use Kessels\GoldEngine\DfaState;
use Kessels\GoldEngine\Grammar;
use Kessels\GoldEngine\LalrAction;
use Kessels\GoldEngine\LalrState;
use Kessels\GoldEngine\Rule;
use Kessels\GoldEngine\Symbol;
use Kessels\GoldEngine\SymbolKind;

/** Hand-built tables of the "Sum" sample grammar (see docs/DESIGN.md section 8). */
final class SumGrammar
{
    public static function create(): Grammar
    {
        $digits = CharSet::fromString('0123456789');
        $plus = CharSet::fromString('+');
        $slash = CharSet::fromString('/');
        $star = CharSet::fromString('*');
        $ws = new CharSet([0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000]);
        $shift = ActionKind::Shift;
        $reduce = ActionKind::Reduce;
        $goto = ActionKind::Goto;

        return new Grammar(
            true,
            9,
            0,
            0,
            [
                new Symbol(SymbolKind::Eof, 'EOF'),
                new Symbol(SymbolKind::Error, 'Error'),
                new Symbol(SymbolKind::WhiteSpace, 'Whitespace'),
                new Symbol(SymbolKind::CommentLine, '//'),
                new Symbol(SymbolKind::CommentStart, '/*'),
                new Symbol(SymbolKind::CommentEnd, '*/'),
                new Symbol(SymbolKind::Terminal, 'Number'),
                new Symbol(SymbolKind::Terminal, '+'),
                new Symbol(SymbolKind::NonTerminal, 'Expr'),
                new Symbol(SymbolKind::NonTerminal, 'Program'),
            ],
            [
                new Rule(9, [8], '<Program> ::= <Expr>'),
                new Rule(8, [8, 7, 6], '<Expr> ::= <Expr> + Number'),
                new Rule(8, [6], '<Expr> ::= Number'),
            ],
            [
                new DfaState(-1, [new DfaEdge($digits, 1), new DfaEdge($plus, 2), new DfaEdge($ws, 3), new DfaEdge($slash, 4), new DfaEdge($star, 7)]),
                new DfaState(6, [new DfaEdge($digits, 1)]),
                new DfaState(7, []),
                new DfaState(2, [new DfaEdge($ws, 3)]),
                new DfaState(-1, [new DfaEdge($slash, 5), new DfaEdge($star, 6)]),
                new DfaState(3, []),
                new DfaState(4, []),
                new DfaState(-1, [new DfaEdge($slash, 8)]),
                new DfaState(5, []),
            ],
            [
                new LalrState([new LalrAction(6, $shift, 1), new LalrAction(8, $goto, 2), new LalrAction(9, $goto, 3)]),
                new LalrState([new LalrAction(0, $reduce, 2), new LalrAction(7, $reduce, 2)]),
                new LalrState([new LalrAction(0, $reduce, 0), new LalrAction(7, $shift, 4)]),
                new LalrState([new LalrAction(0, ActionKind::Accept, 0)]),
                new LalrState([new LalrAction(6, $shift, 5)]),
                new LalrState([new LalrAction(0, $reduce, 1), new LalrAction(7, $reduce, 1)]),
            ],
        );
    }
}
