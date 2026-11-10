// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { ActionKind, LalrResult, SymbolKind } from './enums.js';
import { Token } from './Token.js';

function findAction(grammar, state, symbol) {
  for (const action of grammar.lalrStates[state].actions) if (action.entry === symbol) return action;
  return null;
}

/** LALR(1) action-table walker with its parse stack (iterative form of ParseToken()). */
export class LalrMachine {
  #grammar;
  #trim;
  #tables;
  #trace;
  #state;
  /** @type {{token: Token, state: number}[]} */
  #stack = [];
  // Journal for exact error reporting: while one token is fed, every pop below the stack height that
  // existed when feed() started is remembered (#low = lowest height reached).
  #startState;
  #low = 0;
  /** @type {number[]} */
  #journal = [];

  /**
   * @param {import('./FlatTables.js').FlatTables} tables compiled lookup tables of the grammar
   * @param {import('./Grammar.js').Grammar} grammar
   * @param {boolean} trimReductions
   * @param {{write(line: string): void}|null} trace
   */
  constructor(tables, grammar, trimReductions, trace) {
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
   * @returns {number[]}
   */
  errorStack() {
    const states = [];
    for (let i = 0; i < this.#low; i++) states.push(this.#stack[i].state);
    for (let i = this.#journal.length - 1; i >= 0; i--) states.push(this.#journal[i]);
    states.push(this.#startState);
    return states;
  }

  /**
   * Dry run: would terminal `symbol` be accepted from this state stack? Works on a copy of `states`
   * (bottom to top); only states are needed, no tokens.
   * @param {import('./Grammar.js').Grammar} grammar
   * @param {readonly number[]} states
   * @param {number} symbol
   * @returns {boolean}
   */
  static accepts(grammar, states, symbol) {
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

  get state() {
    return this.#state;
  }

  /** Number of entries on the parse stack. */
  get height() {
    return this.#stack.length;
  }

  /**
   * Dry run: would terminal `symbol` be accepted if the stack were cut to `height` entries? Reductions are
   * followed on a virtual stack; nothing is changed.
   * @param {number} height
   * @param {number} symbol
   * @returns {boolean}
   */
  acceptsAt(height, symbol) {
    const stack = this.#stack;
    const tables = this.#tables;
    const rules = this.#grammar.rules;
    const countNow = stack.length;
    const stateAt = (i) => (i < countNow ? stack[i].state : this.#state);
    let base = height;
    const extra = [];
    for (let guard = 0; guard < 10000; guard++) { // guards against cyclic (malformed) tables
      const top = extra.length > 0 ? extra[extra.length - 1] : stateAt(base);
      const cell = tables.lalrCell(top, symbol);
      if (cell === 0) return false;
      if ((cell & 7) !== ActionKind.Reduce) return true; // shift or accept
      const rule = rules[cell >> 3];
      let pops = rule.symbols.length;
      while (pops > 0 && extra.length > 0) {
        extra.pop();
        pops--;
      }
      if (pops > base) return false;
      base -= pops;
      const go = tables.lalrCell(extra.length > 0 ? extra[extra.length - 1] : stateAt(base), rule.head);
      const goKind = go & 7;
      if (go === 0 || (goKind !== ActionKind.Shift && goKind !== ActionKind.Goto)) return false;
      extra.push(go >> 3);
    }
    return false;
  }

  /** Pops the parse stack down to `height` entries (the discarded tokens are dropped). */
  truncate(height) {
    if (height < this.#stack.length) {
      this.#state = this.#stack[height].state;
      this.#stack.length = height;
    }
  }

  /** Top of the parse stack, or null when empty. */
  top() {
    return this.#stack.length === 0 ? null : this.#stack[this.#stack.length - 1].token;
  }

  /** Feeds one terminal; performs all resulting reductions. @returns {number} LalrResult */
  feed(input) {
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
      switch (kind) {
        case ActionKind.Accept:
          trace?.write(`LALR Accept: Target=${target}`);
          return LalrResult.Accept;
        case ActionKind.Shift:
        case ActionKind.Goto:
          return this.#step(input, target, kind === ActionKind.Shift);
        default:
          break;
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
        if (popped === null) return LalrResult.SyntaxError;
        this.#state = popped.state;
        popped.token.symbol = rule.head;
        if (this.#stepNonTerminal(popped.token) === LalrResult.SyntaxError) return LalrResult.SyntaxError;
        continue;
      }

      const count = rule.symbols.length;
      const reduction = new Token(target, new Array(count), rule.head, null, input.line, input.column,
        input.offset, input.line, input.column, input.offset);
      for (let i = count; i > 0; i--) {
        const popped = this.#pop();
        if (popped === null) return LalrResult.SyntaxError;
        const t = popped.token;
        if (trace) this.#tracePop(t, rule.symbols[i - 1], popped.state);
        reduction.children[i - 1] = t;
        this.#state = popped.state;
        if (i === count) {
          reduction.endLine = t.endLine;
          reduction.endColumn = t.endColumn;
          reduction.endOffset = t.endOffset;
        }
        reduction.line = t.line;
        reduction.column = t.column;
        reduction.offset = t.offset;
      }
      trace?.write(`Calling Lalr 1: Lalr=${this.#state} Symbol=${head}[${rule.head}]`);
      if (this.#stepNonTerminal(reduction) === LalrResult.SyntaxError) return LalrResult.SyntaxError;
      trace?.write(
        `Calling Lalr 2: Lalr=${this.#state} Symbol=${grammar.symbols[input.symbol].name}[${input.symbol}]`,
      );
    }
  }

  #pop() {
    const height = this.#stack.length;
    if (height === 0) return null;
    if (height <= this.#low) {
      this.#low = height - 1;
      this.#journal.push(this.#stack[height - 1].state);
    }
    return this.#stack.pop();
  }

  /** Executes a Shift/Goto action for `token` and pushes it with the previous state. */
  #step(token, target, shift) {
    const previous = this.#state;
    this.#state = target;
    this.#trace?.write(`LALR ${shift ? 'Shift' : 'Goto'}: Lalr=${this.#state}`);
    this.#stack.push({ token, state: previous });
    return shift ? LalrResult.Shift : LalrResult.Goto;
  }

  /** Goto for a freshly reduced (or trimmed) non-terminal; anything else means corrupt tables. */
  #stepNonTerminal(token) {
    const cell = this.#tables.lalrCell(this.#state, token.symbol);
    const kind = cell & 7;
    if (cell === 0 || (kind !== ActionKind.Goto && kind !== ActionKind.Shift)) return LalrResult.SyntaxError;
    return this.#step(token, cell >> 3, kind === ActionKind.Shift);
  }

  #tracePop(token, ruleSymbol, state) {
    const symbols = this.#grammar.symbols;
    let line = `  + Symbol=${symbols[token.symbol].name}[${token.symbol}] RuleSymbol=${symbols[ruleSymbol].name}[${ruleSymbol}]`;
    if (token.data !== null) line += ` Value='${token.dataText}'`;
    this.#trace.write(`${line} Lalr=${state}`);
  }
}
