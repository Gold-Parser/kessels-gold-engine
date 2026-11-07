// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { ParseStatus } from './enums.js';

/** Outcome of Parser.parse(). */
export class ParseResult {
  /**
   * @param {number} status ParseStatus
   * @param {import('./Token.js').Token|null} token root on Accept, offending/innermost token on error
   * @param {number} lalrState LALR state at a SyntaxError, otherwise -1
   * @param {readonly number[]} lalrStack SyntaxError only: LALR state stack, bottom to top, before the failing
   *   token caused any reduction (see exactExpectedSymbols)
   */
  constructor(status, token = null, lalrState = -1, lalrStack = []) {
    this.status = status;
    this.token = token;
    this.lalrState = lalrState;
    this.lalrStack = Object.freeze([...lalrStack]);
    Object.freeze(this);
  }

  get isAccepted() {
    return this.status === ParseStatus.Accept;
  }
}
