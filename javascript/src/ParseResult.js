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
   * @param {readonly ParseResult[]} errors error recovery (Parser option syncTokens): every error found, in input order, each a
   *   ParseResult of its own (so formatError works on it); status/token/lalrState/lalrStack then describe the first one
   * @param {import('./Token.js').Token|null} tree root token when the input was parsed to the end (also after recovered
   *   errors), otherwise null; null without recovery
   * @param {boolean} truncated parsing stopped because maxErrors was reached
   */
  constructor(status, token = null, lalrState = -1, lalrStack = [], errors = [], tree = null, truncated = false) {
    this.status = status;
    this.token = token;
    this.lalrState = lalrState;
    this.lalrStack = Object.freeze([...lalrStack]);
    this.errors = Object.freeze([...errors]);
    this.tree = tree;
    this.truncated = truncated;
    Object.freeze(this);
  }

  get isAccepted() {
    return this.status === ParseStatus.Accept;
  }
}
