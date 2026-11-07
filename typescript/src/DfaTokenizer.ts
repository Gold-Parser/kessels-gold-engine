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
  #line = 1;
  #column = 1;

  /** @param tables compiled once per grammar (a plain Grammar is compiled here) */
  constructor(tables: FlatTables | Grammar, text: Utf16Text) {
    this.#tables = tables instanceof FlatTables ? tables : new FlatTables(tables);
    this.#text = text;
  }

  get line(): number {
    return this.#line;
  }

  get column(): number {
    return this.#column;
  }

  /** Scans the next terminal token (EOF has symbol 0 and no data). */
  nextToken(): Token {
    const line = this.#line;
    const column = this.#column;
    const text = this.#text;
    const tables = this.#tables;
    const total = text.length;
    if (this.#pos >= total) return new Token(-1, [], EOF_SYMBOL, null, line, column);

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

    if (tables.dfaAccept(dfa) >= 0) {
      return new Token(-1, [], tables.dfaAccept(dfa), this.#read(length), line, column);
    }
    if (acceptDfa >= 0) {
      return new Token(-1, [], tables.dfaAccept(acceptDfa), this.#read(acceptLength), line, column);
    }
    return new Token(-1, [], ERROR_SYMBOL, this.#read(1), line, column);
  }

  /** Skips the rest of the current line including its line break (after a CommentLine symbol). */
  skipLineComment(): void {
    const text = this.#text;
    const total = text.length;
    while (this.#pos < total && text.at(this.#pos) !== CR && text.at(this.#pos) !== LF) this.#pos++;
    if (this.#pos < total && text.at(this.#pos) === CR) this.#pos++;
    if (this.#pos < total && text.at(this.#pos) === LF) this.#pos++;
    this.#line++;
    this.#column = 1;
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
