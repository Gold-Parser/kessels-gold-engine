// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/** Below this size a linear scan beats binary search (same threshold as the C code). */
const LINEAR_LIMIT = 11;

/** Sorted set of UTF-16 code units. */
export class CharSet {
  /** @type {Uint16Array} */
  #units;

  /** @param {ArrayLike<number>} sortedUnits code units in ascending order */
  constructor(sortedUnits) {
    this.#units = Uint16Array.from(sortedUnits);
    Object.freeze(this);
  }

  /** Builds a set from the UTF-16 code units of `text` (sorted, de-duplicated). */
  static fromString(text) {
    const units = new Set();
    for (let i = 0; i < text.length; i++) units.add(text.charCodeAt(i));
    return new CharSet([...units].sort((a, b) => a - b));
  }

  get size() {
    return this.#units.length;
  }

  /** @param {number} unit UTF-16 code unit */
  contains(unit) {
    const set = this.#units;
    const count = set.length;
    if (count < LINEAR_LIMIT) {
      for (let i = 0; i < count; i++) if (set[i] === unit) return true;
      return false;
    }
    let low = 0;
    let high = count - 1;
    while (low <= high) {
      const mid = (low + high) >>> 1;
      const value = set[mid];
      if (value === unit) return true;
      if (value < unit) low = mid + 1;
      else high = mid - 1;
    }
    return false;
  }
}
