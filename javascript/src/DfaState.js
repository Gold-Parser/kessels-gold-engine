// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
/** One DFA state (Grammar.DfaArray[]). acceptSymbol is -1 when the state does not accept. */
export class DfaState {
  /** @param {number} acceptSymbol @param {import('./DfaEdge.js').DfaEdge[]} edges */
  constructor(acceptSymbol, edges) {
    this.acceptSymbol = acceptSymbol;
    this.edges = Object.freeze([...edges]);
    Object.freeze(this);
  }
}
