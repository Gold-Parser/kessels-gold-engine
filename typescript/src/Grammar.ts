// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import type { DfaState, GrammarSymbol, LalrState, Rule } from './model.js';

/** Plain table data accepted by the Grammar constructor. */
export interface GrammarTables {
  /** Kept for parity; the engine does not use it. */
  readonly caseSensitive: boolean;
  readonly initialSymbol: number;
  readonly initialDfaState: number;
  readonly initialLalrState: number;
  readonly symbols: readonly GrammarSymbol[];
  readonly rules: readonly Rule[];
  readonly dfaStates: readonly DfaState[];
  readonly lalrStates: readonly LalrState[];
}

/** Immutable compiled grammar tables. Passed to Parser (no global state). */
export class Grammar implements GrammarTables {
  readonly caseSensitive: boolean;
  readonly initialSymbol: number;
  readonly initialDfaState: number;
  readonly initialLalrState: number;
  readonly symbols: readonly GrammarSymbol[];
  readonly rules: readonly Rule[];
  readonly dfaStates: readonly DfaState[];
  readonly lalrStates: readonly LalrState[];

  constructor(tables: GrammarTables) {
    this.caseSensitive = tables.caseSensitive;
    this.initialSymbol = tables.initialSymbol;
    this.initialDfaState = tables.initialDfaState;
    this.initialLalrState = tables.initialLalrState;
    this.symbols = Object.freeze([...tables.symbols]);
    this.rules = Object.freeze([...tables.rules]);
    this.dfaStates = Object.freeze([...tables.dfaStates]);
    this.lalrStates = Object.freeze([...tables.lalrStates]);
    Object.freeze(this);
  }
}
