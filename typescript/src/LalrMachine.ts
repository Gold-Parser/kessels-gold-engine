// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import type { FlatTables } from './FlatTables.js';
import type { Grammar } from './Grammar.js';
import type { LalrAction } from './model.js';
import { ActionKind, LalrResult, SymbolKind } from './enums.js';
import type { ParseTrace } from './ParseTrace.js';
import { Token } from './Token.js';

interface StackEntry {
  readonly token: Token;
  /** Machine state before this token was shifted. */
  readonly state: number;
}

function findAction(grammar: Grammar, state: number, symbol: number): LalrAction | null {
  for (const action of grammar.lalrStates[state].actions) if (action.entry === symbol) return action;
  return null;
}

/** LALR(1) action-table walker with its parse stack (iterative form of ParseToken()). */
export class LalrMachine {
  readonly #tables: FlatTables;
  readonly #grammar: Grammar;
  readonly #trim: boolean;
  readonly #trace: ParseTrace | null;
  readonly #stack: StackEntry[] = [];
  #state: number;
  // Journal for exact error reporting: while one token is fed, every pop below the stack height that
  // existed when feed() started is remembered (#low = lowest height reached).
  #startState: number;
  #low = 0;
  readonly #journal: number[] = [];

  constructor(tables: FlatTables, grammar: Grammar, trimReductions: boolean, trace: ParseTrace | null) {
    this.#tables = tables;
    this.#grammar = grammar;
    this.#trim = trimReductions;
    this.#trace = trace;
    this.#state = grammar.initialLalrState;
    this.#startState = this.#state;
  }

  /**
   * LALR state stack (bottom to top, ending with the current state) as it was when the last feed()
   * started, i.e. before that token triggered any reductions.
   */
  errorStack(): number[] {
    const states: number[] = [];
    for (let i = 0; i < this.#low; i++) states.push(this.#stack[i].state);
    for (let i = this.#journal.length - 1; i >= 0; i--) states.push(this.#journal[i]);
    states.push(this.#startState);
    return states;
  }

  /**
   * Dry run: would terminal `symbol` be accepted from this state stack? Works on a copy of `states`
   * (bottom to top); only states are needed, no tokens.
   */
  static accepts(grammar: Grammar, states: readonly number[], symbol: number): boolean {
    const stack = [...states];
    for (let guard = 0; guard < 10000; guard++) { // guards against cyclic (malformed) tables
      const action = findAction(grammar, stack[stack.length - 1], symbol);
      if (action === null) return false;
      if (action.kind !== ActionKind.Reduce) return true; // shift or accept
      const rule = grammar.rules[action.target];
      const count = rule.symbols.length;
      if (stack.length <= count) return false;
      stack.length -= count;
      const go = findAction(grammar, stack[stack.length - 1], rule.head);
      if (go === null || (go.kind !== ActionKind.Shift && go.kind !== ActionKind.Goto)) return false;
      stack.push(go.target);
    }
    return false;
  }

  get state(): number {
    return this.#state;
  }

  /** Top of the parse stack, or null when empty. */
  top(): Token | null {
    return this.#stack.length === 0 ? null : this.#stack[this.#stack.length - 1].token;
  }

  /** Feeds one terminal; performs all resulting reductions. */
  feed(input: Token): LalrResult {
    const grammar = this.#grammar;
    const trace = this.#trace;
    this.#startState = this.#state;
    this.#low = this.#stack.length;
    if (this.#journal.length !== 0) this.#journal.length = 0;
    for (;;) {
      const cell = this.#tables.lalrCell(this.#state, input.symbol);
      if (cell === 0) {
        trace?.write(`LALR Syntax error: symbol ${input.symbol} not found in LALR table ${this.#state}.`);
        return LalrResult.SyntaxError;
      }
      const kind = cell & 7;
      const target = cell >> 3;
      if (kind === ActionKind.Accept) {
        trace?.write(`LALR Accept: Target=${target}`);
        return LalrResult.Accept;
      }
      if (kind === ActionKind.Shift || kind === ActionKind.Goto) {
        return this.#step(input, target, kind === ActionKind.Shift);
      }

      const rule = grammar.rules[target];
      const head = grammar.symbols[rule.head].name;
      trace?.write(`LALR Reduce: Lalr=${this.#state} TargetRule=${head}[${rule.head}] ==> ${rule.description}`);

      if (
        this.#trim &&
        rule.symbols.length === 1 &&
        grammar.symbols[rule.symbols[0]].kind === SymbolKind.NonTerminal
      ) {
        trace?.write('LALR TrimReduction.');
        const popped = this.#pop();
        if (popped === undefined) return LalrResult.SyntaxError;
        this.#state = popped.state;
        popped.token.symbol = rule.head;
        if (this.#stepNonTerminal(popped.token) === LalrResult.SyntaxError) return LalrResult.SyntaxError;
        continue;
      }

      const count = rule.symbols.length;
      const children = new Array<Token>(count);
      const reduction = new Token(target, children, rule.head, null, input.line, input.column,
        input.offset, input.line, input.column, input.offset);
      for (let i = count; i > 0; i--) {
        const popped = this.#pop();
        if (popped === undefined) return LalrResult.SyntaxError;
        const token = popped.token;
        if (trace) this.#tracePop(trace, token, rule.symbols[i - 1], popped.state);
        children[i - 1] = token;
        this.#state = popped.state;
        if (i === count) {
          reduction.endLine = token.endLine;
          reduction.endColumn = token.endColumn;
          reduction.endOffset = token.endOffset;
        }
        reduction.line = token.line;
        reduction.column = token.column;
        reduction.offset = token.offset;
      }
      trace?.write(`Calling Lalr 1: Lalr=${this.#state} Symbol=${head}[${rule.head}]`);
      if (this.#stepNonTerminal(reduction) === LalrResult.SyntaxError) return LalrResult.SyntaxError;
      trace?.write(
        `Calling Lalr 2: Lalr=${this.#state} Symbol=${grammar.symbols[input.symbol].name}[${input.symbol}]`,
      );
    }
  }

  #pop(): StackEntry | undefined {
    const height = this.#stack.length;
    if (height === 0) return undefined;
    if (height <= this.#low) {
      this.#low = height - 1;
      this.#journal.push(this.#stack[height - 1].state);
    }
    return this.#stack.pop();
  }

  /** Executes a Shift/Goto action for `token` and pushes it with the previous state. */
  #step(token: Token, target: number, shift: boolean): LalrResult {
    const previous = this.#state;
    this.#state = target;
    this.#trace?.write(`LALR ${shift ? 'Shift' : 'Goto'}: Lalr=${this.#state}`);
    this.#stack.push({ token, state: previous });
    return shift ? LalrResult.Shift : LalrResult.Goto;
  }

  /** Goto for a freshly reduced (or trimmed) non-terminal; anything else means corrupt tables. */
  #stepNonTerminal(token: Token): LalrResult {
    const cell = this.#tables.lalrCell(this.#state, token.symbol);
    const kind = cell & 7;
    if (cell === 0 || (kind !== ActionKind.Goto && kind !== ActionKind.Shift)) return LalrResult.SyntaxError;
    return this.#step(token, cell >> 3, kind === ActionKind.Shift);
  }

  #tracePop(trace: ParseTrace, token: Token, ruleSymbol: number, state: number): void {
    const symbols = this.#grammar.symbols;
    let line = `  + Symbol=${symbols[token.symbol].name}[${token.symbol}] RuleSymbol=${symbols[ruleSymbol].name}[${ruleSymbol}]`;
    if (token.data !== null) line += ` Value='${token.dataText}'`;
    trace.write(`${line} Lalr=${state}`);
  }
}
