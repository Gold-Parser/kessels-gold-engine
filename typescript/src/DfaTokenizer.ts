// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import type { Grammar } from './Grammar.js';
import { FlatTables } from './FlatTables.js';
import { EOF_SYMBOL, ERROR_SYMBOL } from './enums.js';
import { Token } from './Token.js';
import type { Utf16Text } from './Utf16Text.js';

const CR = 0x0d;
const LF = 0x0a;

/** Longest-match DFA scanner; owns the cursor and the line/column counters. */
export class DfaTokenizer {
  readonly #tables: FlatTables;
  readonly #text: Utf16Text;
  #pos = 0;
  #line: number;
  #column: number;
  readonly #base: number;

  /** false means more input may follow, so a token touching the end of the text is not decided yet. */
  final: boolean;

  /**
   * @param tables compiled once per grammar (a plain Grammar is compiled here)
   * @param start position of the first unit of `text` (used when a chunked input continues); `final: false`
   *   makes nextToken() return null instead of a token that might still grow
   */
  constructor(
    tables: FlatTables | Grammar,
    text: Utf16Text,
    { line = 1, column = 1, offset = 0, final = true }: { line?: number; column?: number; offset?: number; final?: boolean } = {},
  ) {
    this.#tables = tables instanceof FlatTables ? tables : new FlatTables(tables);
    this.#text = text;
    this.#line = line;
    this.#column = column;
    this.#base = offset;
    this.final = final;
  }

  /** Absolute index (UTF-16 units) of the next unit to read. */
  get offset(): number {
    return this.#base + this.#pos;
  }

  /** The unconsumed code units (a zero-copy view). */
  get remaining(): Uint16Array {
    return this.#text.unitsFrom(this.#pos);
  }

  get line(): number {
    return this.#line;
  }

  get column(): number {
    return this.#column;
  }

  /** Scans the next terminal token (EOF has symbol 0 and no data); null when a chunked input must grow first. */
  nextToken(): Token | null {
    const line = this.#line;
    const column = this.#column;
    const offset = this.#base + this.#pos;
    const text = this.#text;
    const tables = this.#tables;
    const total = text.length;
    if (this.#pos >= total) {
      return this.final ? new Token(-1, [], EOF_SYMBOL, null, line, column, offset, line, column, offset) : null;
    }

    let dfa = tables.initialDfaState;
    let length = 0;
    let acceptDfa = -1;
    let acceptLength = 0;
    while (this.#pos + length < total) {
      if (tables.dfaAccept(dfa) >= 0) {
        acceptDfa = dfa;
        acceptLength = length;
      }
      const target = tables.dfaNext(dfa, text.at(this.#pos + length));
      if (target < 0) break;
      dfa = target;
      length++;
    }

    if (!this.final && this.#pos + length >= total) return null; // the match might still grow
    if (tables.dfaAccept(dfa) >= 0) return this.#make(tables.dfaAccept(dfa), length, line, column, offset);
    if (acceptDfa >= 0) return this.#make(tables.dfaAccept(acceptDfa), acceptLength, line, column, offset);
    return this.#make(ERROR_SYMBOL, 1, line, column, offset);
  }

  #make(symbol: number, count: number, line: number, column: number, offset: number): Token {
    const data = this.#read(count);
    return new Token(-1, [], symbol, data, line, column, offset, this.#line, this.#column, this.#base + this.#pos);
  }

  /**
   * Skips the rest of the current line including its line break (after a CommentLine symbol). Returns false when
   * a chunked input ended before the line break (or right after a CR that might be followed by an LF); the units
   * seen so far are consumed and the call is repeated after more input arrived.
   */
  skipLineComment(): boolean {
    const text = this.#text;
    const total = text.length;
    while (this.#pos < total && text.at(this.#pos) !== CR && text.at(this.#pos) !== LF) this.#pos++;
    if (!this.final && (this.#pos >= total || (text.at(this.#pos) === CR && this.#pos + 1 >= total))) return false;
    if (this.#pos < total && text.at(this.#pos) === CR) this.#pos++;
    if (this.#pos < total && text.at(this.#pos) === LF) this.#pos++;
    this.#line++;
    this.#column = 1;
    return true;
  }

  /** Consumes `count` code units, tracking line/column exactly like the C ReadString(). */
  #read(count: number): Uint16Array {
    const text = this.#text;
    const total = text.length;
    const start = this.#pos;
    for (let i = 0; i < count; i++) {
      const unit = text.at(this.#pos);
      if (unit === CR && this.#pos + 1 < total && text.at(this.#pos + 1) !== LF) {
        this.#line++;
        this.#column = 0;
      }
      if (unit === LF) {
        this.#line++;
        this.#column = 0;
      }
      this.#pos++;
      this.#column++;
    }
    return text.slice(start, count);
  }
}
