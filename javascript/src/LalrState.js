// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
/** One LALR state (Grammar.LalrArray[]). */
export class LalrState {
  /** @param {import('./LalrAction.js').LalrAction[]} actions */
  constructor(actions) {
    this.actions = Object.freeze([...actions]);
    Object.freeze(this);
  }
}
