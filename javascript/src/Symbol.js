// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
/** A grammar symbol (Grammar.SymbolArray[]). */
export class GrammarSymbol {
  /** @param {number} kind SymbolKind @param {string} name */
  constructor(kind, name) {
    this.kind = kind;
    this.name = name;
    Object.freeze(this);
  }
}
