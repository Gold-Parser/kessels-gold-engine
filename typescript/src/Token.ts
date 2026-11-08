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
   * @param reductionRule index into Grammar.rules, -1 for terminals
   * @param children reduction children (empty for terminals)
   * @param symbol index into Grammar.symbols (mutable: trim-reductions retargets it)
   * @param data zero-copy view into the input, null when absent
   */
  constructor(
    readonly reductionRule: number,
    readonly children: Token[],
    public symbol: number,
    readonly data: Uint16Array | null,
    public line: number,
    public column: number,
    public offset = 0,
    public endLine = 0,
    public endColumn = 0,
    public endOffset = 0,
  ) {}

  get isReduction(): boolean {
    return this.reductionRule >= 0;
  }

  /** Data as a native string ('' when absent). */
  get dataText(): string {
    return this.data === null ? '' : Utf16Text.toText(this.data);
  }
}
