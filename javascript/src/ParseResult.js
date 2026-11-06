// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { ParseStatus } from './enums.js';

/** Outcome of Parser.parse(). */
export class ParseResult {
  /**
   * @param {number} status ParseStatus
   * @param {import('./Token.js').Token|null} token root on Accept, offending/innermost token on error
   * @param {number} lalrState LALR state at a SyntaxError, otherwise -1
   */
  constructor(status, token = null, lalrState = -1) {
    this.status = status;
    this.token = token;
    this.lalrState = lalrState;
    Object.freeze(this);
  }

  get isAccepted() {
    return this.status === ParseStatus.Accept;
  }
}
