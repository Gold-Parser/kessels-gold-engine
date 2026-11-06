// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
/** One LALR table entry (Grammar.LalrArray[].Actions[]). */
export class LalrAction {
  /** @param {number} entry symbol index @param {number} kind ActionKind @param {number} target */
  constructor(entry, kind, target) {
    this.entry = entry;
    this.kind = kind;
    this.target = target;
    Object.freeze(this);
  }
}
