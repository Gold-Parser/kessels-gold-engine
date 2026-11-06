// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { ParseStatus } from './enums.js';
import type { Token } from './Token.js';

/** Outcome of Parser.parse(). */
export class ParseResult {
  /**
   * @param status the outcome
   * @param token root on Accept, offending/innermost token on error, null when none
   * @param lalrState LALR state at a SyntaxError, otherwise -1
   */
  constructor(
    readonly status: ParseStatus,
    readonly token: Token | null = null,
    readonly lalrState: number = -1,
  ) {
    Object.freeze(this);
  }

  get isAccepted(): boolean {
    return this.status === ParseStatus.Accept;
  }
}
