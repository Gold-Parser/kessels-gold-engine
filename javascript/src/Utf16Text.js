// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { readFileSync } from 'node:fs';

/** Immutable view over UTF-16 code units. slice() is zero-copy (Uint16Array.subarray). */
export class Utf16Text {
  /** @type {Uint16Array} */
  #units;

  /** @param {Uint16Array} units takes ownership, do not mutate afterwards */
  constructor(units) {
    this.#units = units;
  }

  /** @param {string} text */
  static fromString(text) {
    const units = new Uint16Array(text.length);
    for (let i = 0; i < text.length; i++) units[i] = text.charCodeAt(i);
    return new Utf16Text(units);
  }

  /** Decodes bytes; BOM sniffing: EF BB BF UTF-8, FF FE UTF-16LE, FE FF UTF-16BE, otherwise UTF-8. */
  static fromBytes(bytes) {
    if (bytes.length >= 2 && bytes[0] === 0xff && bytes[1] === 0xfe) return Utf16Text.#fromUtf16(bytes, 2, true);
    if (bytes.length >= 2 && bytes[0] === 0xfe && bytes[1] === 0xff) return Utf16Text.#fromUtf16(bytes, 2, false);
    // TextDecoder strips a leading UTF-8 BOM by default.
    return Utf16Text.fromString(new TextDecoder('utf-8').decode(bytes));
  }

  /** @param {string} path */
  static fromFile(path) {
    return Utf16Text.fromBytes(readFileSync(path));
  }

  static #fromUtf16(bytes, offset, littleEndian) {
    const count = (bytes.length - offset) >> 1;
    const units = new Uint16Array(count);
    for (let i = 0; i < count; i++) {
      const a = bytes[offset + 2 * i];
      const b = bytes[offset + 2 * i + 1];
      units[i] = littleEndian ? a | (b << 8) : (a << 8) | b;
    }
    return new Utf16Text(units);
  }

  get length() {
    return this.#units.length;
  }

  /** @param {number} index @returns {number} code unit */
  at(index) {
    return this.#units[index];
  }

  /** Zero-copy view of all code units from `start` on (used to join chunks). */
  unitsFrom(start) {
    return this.#units.subarray(start);
  }

  /** Zero-copy view of `length` code units starting at `start`. */
  slice(start, length) {
    return this.#units.subarray(start, start + length);
  }

  /** Materialises a view returned by slice() as a native string. */
  static toText(view) {
    let result = '';
    for (let i = 0; i < view.length; i += 4096) {
      result += String.fromCharCode.apply(null, view.subarray(i, i + 4096));
    }
    return result;
  }
}
