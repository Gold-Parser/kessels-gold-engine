// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
/** One DFA transition (Grammar.DfaArray[].Edges[]). */
export class DfaEdge {
  /** @param {import('./CharSet.js').CharSet} characterSet @param {number} targetState */
  constructor(characterSet, targetState) {
    this.characterSet = characterSet;
    this.targetState = targetState;
    Object.freeze(this);
  }
}
