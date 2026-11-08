// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { Utf16Text } from './Utf16Text.js';

/**
 * Parse tree node: a terminal (reductionRule -1) or a reduction with children.
 *
 * line/column are 1-based and mark the first unit. offset/endOffset are UTF-16 code-unit indexes from the start
 * of the input (end exclusive); endLine/endColumn is the position just after the last unit. A reduction spans
 * its first to its last child (an empty reduction sits at the lookahead).
 */
export class Token {
  /**
   * @param {number} reductionRule index into Grammar.rules, -1 for terminals
   * @param {Token[]} children
   * @param {number} symbol index into Grammar.symbols
   * @param {Uint16Array|null} data zero-copy view into the input, null when absent
   * @param {number} line
   * @param {number} column
   * @param {number} offset
   * @param {number} endLine
   * @param {number} endColumn
   * @param {number} endOffset
   */
  constructor(reductionRule, children, symbol, data, line, column, offset = 0, endLine = 0, endColumn = 0, endOffset = 0) {
    this.reductionRule = reductionRule;
    this.children = children;
    this.symbol = symbol;
    this.data = data;
    this.line = line;
    this.column = column;
    this.offset = offset;
    this.endLine = endLine;
    this.endColumn = endColumn;
    this.endOffset = endOffset;
  }

  get isReduction() {
    return this.reductionRule >= 0;
  }

  /** Data as a native string ('' when absent). */
  get dataText() {
    return this.data === null ? '' : Utf16Text.toText(this.data);
  }
}
