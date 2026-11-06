// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import type { CharSet } from './CharSet.js';
import type { ActionKind, SymbolKind } from './enums.js';

/** A grammar symbol (Grammar.SymbolArray[]). */
export interface GrammarSymbol {
  readonly kind: SymbolKind;
  readonly name: string;
}

/** One DFA transition (Grammar.DfaArray[].Edges[]). */
export interface DfaEdge {
  readonly characterSet: CharSet;
  readonly targetState: number;
}

/** One DFA state; acceptSymbol is -1 when the state does not accept. */
export interface DfaState {
  readonly acceptSymbol: number;
  readonly edges: readonly DfaEdge[];
}

/** A production rule (Grammar.RuleArray[]). */
export interface Rule {
  readonly head: number;
  readonly symbols: readonly number[];
  readonly description: string;
}

/** One LALR table entry (Grammar.LalrArray[].Actions[]). */
export interface LalrAction {
  readonly entry: number;
  readonly kind: ActionKind;
  readonly target: number;
}

/** One LALR state (Grammar.LalrArray[]). */
export interface LalrState {
  readonly actions: readonly LalrAction[];
}
