// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { Utf16Text } from './Utf16Text.js';

/** Parse tree node: a terminal (reductionRule -1) or a reduction with children. */
export class Token {
  /**
   * @param {number} reductionRule index into Grammar.rules, -1 for terminals
   * @param {Token[]} children
   * @param {number} symbol index into Grammar.symbols
   * @param {Uint16Array|null} data zero-copy view into the input, null when absent
   * @param {number} line
   * @param {number} column
   */
  constructor(reductionRule, children, symbol, data, line, column) {
    this.reductionRule = reductionRule;
    this.children = children;
    this.symbol = symbol;
    this.data = data;
    this.line = line;
    this.column = column;
  }

  get isReduction() {
    return this.reductionRule >= 0;
  }

  /** Data as a native string ('' when absent). */
  get dataText() {
    return this.data === null ? '' : Utf16Text.toText(this.data);
  }
}
