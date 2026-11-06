// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
/** Immutable compiled grammar tables. Passed to Parser (no global state). */
export class Grammar {
  /**
   * @param {object} t
   * @param {boolean} t.caseSensitive kept for parity; the engine does not use it
   * @param {number} t.initialSymbol
   * @param {number} t.initialDfaState
   * @param {number} t.initialLalrState
   * @param {import('./Symbol.js').GrammarSymbol[]} t.symbols
   * @param {import('./Rule.js').Rule[]} t.rules
   * @param {import('./DfaState.js').DfaState[]} t.dfaStates
   * @param {import('./LalrState.js').LalrState[]} t.lalrStates
   */
  constructor(t) {
    this.caseSensitive = t.caseSensitive;
    this.initialSymbol = t.initialSymbol;
    this.initialDfaState = t.initialDfaState;
    this.initialLalrState = t.initialLalrState;
    this.symbols = Object.freeze([...t.symbols]);
    this.rules = Object.freeze([...t.rules]);
    this.dfaStates = Object.freeze([...t.dfaStates]);
    this.lalrStates = Object.freeze([...t.lalrStates]);
    Object.freeze(this);
  }
}
