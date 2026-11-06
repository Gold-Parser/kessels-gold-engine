// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
/** A production rule (Grammar.RuleArray[]). */
export class Rule {
  /** @param {number} head @param {number[]} symbols @param {string} description BNF text */
  constructor(head, symbols, description) {
    this.head = head;
    this.symbols = Object.freeze([...symbols]);
    this.description = description;
    Object.freeze(this);
  }
}
