// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { ActionKind, LalrResult, SymbolKind } from './enums.js';
import { Token } from './Token.js';

/** LALR(1) action-table walker with its parse stack (iterative form of ParseToken()). */
export class LalrMachine {
  #grammar;
  #trim;
  #trace;
  #state;
  /** @type {{token: Token, state: number}[]} */
  #stack = [];

  /**
   * @param {import('./Grammar.js').Grammar} grammar
   * @param {boolean} trimReductions
   * @param {{write(line: string): void}|null} trace
   */
  constructor(grammar, trimReductions, trace) {
    this.#grammar = grammar;
    this.#trim = trimReductions;
    this.#trace = trace;
    this.#state = grammar.initialLalrState;
  }

  get state() {
    return this.#state;
  }

  /** Top of the parse stack, or null when empty. */
  top() {
    return this.#stack.length === 0 ? null : this.#stack[this.#stack.length - 1].token;
  }

  /** Feeds one terminal; performs all resulting reductions. @returns {number} LalrResult */
  feed(input) {
    const grammar = this.#grammar;
    const trace = this.#trace;
    for (;;) {
      const action = this.#find(input.symbol);
      if (action === null) {
        trace?.write(`LALR Syntax error: symbol ${input.symbol} not found in LALR table ${this.#state}.`);
        return LalrResult.SyntaxError;
      }
      switch (action.kind) {
        case ActionKind.Accept:
          trace?.write(`LALR Accept: Target=${action.target}`);
          return LalrResult.Accept;
        case ActionKind.Shift:
        case ActionKind.Goto:
          return this.#step(input, action);
        default:
          break;
      }
      const rule = grammar.rules[action.target];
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
      const reduction = new Token(action.target, new Array(count), rule.head, null, input.line, input.column);
      for (let i = count; i > 0; i--) {
        const popped = this.#pop();
        if (popped === null) return LalrResult.SyntaxError;
        const t = popped.token;
        if (trace) this.#tracePop(t, rule.symbols[i - 1], popped.state);
        reduction.children[i - 1] = t;
        this.#state = popped.state;
        reduction.line = t.line;
        reduction.column = t.column;
      }
      trace?.write(`Calling Lalr 1: Lalr=${this.#state} Symbol=${head}[${rule.head}]`);
      if (this.#stepNonTerminal(reduction) === LalrResult.SyntaxError) return LalrResult.SyntaxError;
      trace?.write(
        `Calling Lalr 2: Lalr=${this.#state} Symbol=${grammar.symbols[input.symbol].name}[${input.symbol}]`,
      );
    }
  }

  #find(symbol) {
    const actions = this.#grammar.lalrStates[this.#state].actions;
    for (let i = 0; i < actions.length; i++) if (actions[i].entry === symbol) return actions[i];
    return null;
  }

  #pop() {
    return this.#stack.pop() ?? null;
  }

  /** Executes a Shift/Goto action for `token` and pushes it with the previous state. */
  #step(token, action) {
    const previous = this.#state;
    this.#state = action.target;
    const shift = action.kind === ActionKind.Shift;
    this.#trace?.write(`LALR ${shift ? 'Shift' : 'Goto'}: Lalr=${this.#state}`);
    this.#stack.push({ token, state: previous });
    return shift ? LalrResult.Shift : LalrResult.Goto;
  }

  /** Goto for a freshly reduced (or trimmed) non-terminal; anything else means corrupt tables. */
  #stepNonTerminal(token) {
    const action = this.#find(token.symbol);
    if (action === null || (action.kind !== ActionKind.Goto && action.kind !== ActionKind.Shift)) {
      return LalrResult.SyntaxError;
    }
    return this.#step(token, action);
  }

  #tracePop(token, ruleSymbol, state) {
    const symbols = this.#grammar.symbols;
    let line = `  + Symbol=${symbols[token.symbol].name}[${token.symbol}] RuleSymbol=${symbols[ruleSymbol].name}[${ruleSymbol}]`;
    if (token.data !== null) line += ` Value='${token.dataText}'`;
    this.#trace.write(`${line} Lalr=${state}`);
  }
}
