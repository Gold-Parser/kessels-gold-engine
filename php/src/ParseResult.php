<?php

declare(strict_types=1);

/**
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
 */

namespace Kessels\GoldEngine;

/** Outcome of Parser::parse(). */
final readonly class ParseResult
{
    /**
     * @param ?Token $token root on Accept, offending/innermost token on error
     * @param int $lalrState LALR state at a SyntaxError, otherwise -1
     */
    public function __construct(
        public ParseStatus $status,
        public ?Token $token = null,
        public int $lalrState = -1,
    ) {
    }

    public function isAccepted(): bool
    {
        return $this->status === ParseStatus::Accept;
    }
}
