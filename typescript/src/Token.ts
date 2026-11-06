// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { Utf16Text } from './Utf16Text.js';

/** Parse tree node: a terminal (reductionRule -1) or a reduction with children. */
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
  ) {}

  get isReduction(): boolean {
    return this.reductionRule >= 0;
  }

  /** Data as a native string ('' when absent). */
  get dataText(): string {
    return this.data === null ? '' : Utf16Text.toText(this.data);
  }
}
