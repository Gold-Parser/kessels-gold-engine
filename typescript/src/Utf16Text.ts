// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { readFileSync } from 'node:fs';

/** Immutable view over UTF-16 code units. slice() is zero-copy (Uint16Array.subarray). */
export class Utf16Text {
  readonly #units: Uint16Array;

  /** @param units takes ownership, do not mutate afterwards */
  constructor(units: Uint16Array) {
    this.#units = units;
  }

  static fromString(text: string): Utf16Text {
    const units = new Uint16Array(text.length);
    for (let i = 0; i < text.length; i++) units[i] = text.charCodeAt(i);
    return new Utf16Text(units);
  }

  /** Decodes bytes; BOM sniffing: EF BB BF UTF-8, FF FE UTF-16LE, FE FF UTF-16BE, otherwise UTF-8. */
  static fromBytes(bytes: Uint8Array): Utf16Text {
    if (bytes.length >= 2 && bytes[0] === 0xff && bytes[1] === 0xfe) return Utf16Text.#fromUtf16(bytes, true);
    if (bytes.length >= 2 && bytes[0] === 0xfe && bytes[1] === 0xff) return Utf16Text.#fromUtf16(bytes, false);
    // TextDecoder strips a leading UTF-8 BOM by default.
    return Utf16Text.fromString(new TextDecoder('utf-8').decode(bytes));
  }

  static fromFile(path: string): Utf16Text {
    return Utf16Text.fromBytes(readFileSync(path));
  }

  static #fromUtf16(bytes: Uint8Array, littleEndian: boolean): Utf16Text {
    const offset = 2; // skip the BOM
    const count = (bytes.length - offset) >> 1;
    const units = new Uint16Array(count);
    for (let i = 0; i < count; i++) {
      const a = bytes[offset + 2 * i];
      const b = bytes[offset + 2 * i + 1];
      units[i] = littleEndian ? a | (b << 8) : (a << 8) | b;
    }
    return new Utf16Text(units);
  }

  get length(): number {
    return this.#units.length;
  }

  /** The UTF-16 code unit at `index`. */
  at(index: number): number {
    return this.#units[index];
  }

  /** Zero-copy view of all code units from `start` on (used to join chunks). */
  unitsFrom(start: number): Uint16Array {
    return this.#units.subarray(start);
  }

  /** Zero-copy view of `length` code units starting at `start`. */
  slice(start: number, length: number): Uint16Array {
    return this.#units.subarray(start, start + length);
  }

  /** Materialises a view returned by slice() as a native string. */
  static toText(view: Uint16Array): string {
    let result = '';
    for (let i = 0; i < view.length; i += 4096) {
      result += String.fromCharCode(...view.subarray(i, i + 4096));
    }
    return result;
  }
}
