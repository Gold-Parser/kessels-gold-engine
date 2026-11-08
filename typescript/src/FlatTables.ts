// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import type { Grammar } from './Grammar.js';
// Cache-friendly copy of the DFA and LALR tables, compiled once from a Grammar (see docs/PERFORMANCE.md).
// The public Grammar types stay the source of truth; lookups give exactly the same answers as scanning them.

/** Code units below this value use the per-state lookup row; others scan the edges. */
const ASCII_LIMIT = 256;
/** Dense LALR tables are used up to this many (state x symbol) cells; bigger grammars scan the action lists. */
const MAX_DENSE_LALR_CELLS = 4_000_000;

export class FlatTables {
  readonly #grammar: Grammar;
  readonly #dfaAscii: Int32Array;
  readonly #dfaAccept: Int32Array;
  readonly #symbolCount: number;
  readonly #lalrDense: Int32Array | null;

  constructor(grammar: Grammar) {
    this.#grammar = grammar;
    const states = grammar.dfaStates;
    this.#dfaAscii = new Int32Array(states.length * ASCII_LIMIT).fill(-1);
    this.#dfaAccept = new Int32Array(states.length);
    states.forEach((state, index) => {
      this.#dfaAccept[index] = state.acceptSymbol;
      for (const edge of state.edges) {
        // first matching edge wins, like the scan
        for (let unit = 0; unit < ASCII_LIMIT; unit++) {
          const cell = index * ASCII_LIMIT + unit;
          if (this.#dfaAscii[cell] < 0 && edge.characterSet.contains(unit)) this.#dfaAscii[cell] = edge.targetState;
        }
      }
    });

    this.#symbolCount = grammar.symbols.length;
    let lalrDense: Int32Array | null = null;
    if (grammar.lalrStates.length * this.#symbolCount <= MAX_DENSE_LALR_CELLS) {
      const dense = new Int32Array(grammar.lalrStates.length * this.#symbolCount);
      grammar.lalrStates.forEach((state, index) => {
        for (const action of state.actions) {
          const cell = index * this.#symbolCount + action.entry;
          if (dense[cell] === 0) dense[cell] = (action.target << 3) | action.kind; // first action wins
        }
      });
      lalrDense = dense;
    }
    this.#lalrDense = lalrDense;
  }

  /** The grammar these tables were compiled from. */
  get grammar(): Grammar {
    return this.#grammar;
  }

  get initialDfaState(): number {
    return this.#grammar.initialDfaState;
  }

  /** Next DFA state for a code unit, or -1. */
  dfaNext(state: number, unit: number): number {
    if (unit < ASCII_LIMIT) return this.#dfaAscii[state * ASCII_LIMIT + unit];
    for (const edge of this.#grammar.dfaStates[state].edges) {
      if (edge.characterSet.contains(unit)) return edge.targetState;
    }
    return -1;
  }

  /** Accepting symbol of a DFA state, or -1. */
  dfaAccept(state: number): number {
    return this.#dfaAccept[state];
  }

  /**
   * First action of `state` for `symbol` as `(target << 3) | kind`, or 0 when there is none
   * (same answer as scanning `LalrState.actions` in order).
   */
  lalrCell(state: number, symbol: number): number {
    if (this.#lalrDense !== null) return this.#lalrDense[state * this.#symbolCount + symbol];
    for (const action of this.#grammar.lalrStates[state].actions) {
      if (action.entry === symbol) return (action.target << 3) | action.kind;
    }
    return 0;
  }
}
