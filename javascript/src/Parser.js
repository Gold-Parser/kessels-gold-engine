// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { LalrMachine } from './LalrMachine.js';
import { FlatTables } from './FlatTables.js';
import { Lexer } from './Lexer.js';
import { LexStatus } from './LexStatus.js';
import { LalrResult, ParseStatus, SymbolKind } from './enums.js';
import { ParseResult } from './ParseResult.js';
import { Utf16Text } from './Utf16Text.js';

/** Driver loop: comments, whitespace, error kinds. Stateless between parse() calls. */
export class Parser {
  #grammar;
  #tables;
  #options;
  #sync;

  /**
   * @param {import('./Grammar.js').Grammar} grammar
   * @param {{trimReductions?: boolean, trace?: {write(line: string): void}|null, syncTokens?: readonly string[],
   *   maxErrors?: number}} [options] syncTokens: names of terminals to resynchronize on after a syntax error
   *   (empty = stop at the first error); maxErrors (default 100): with recovery, stop after this many errors
   * @throws {Error} when a sync token is not a terminal of the grammar
   */
  constructor(grammar, options = {}) {
    this.#grammar = grammar;
    this.#tables = new FlatTables(grammar);
    this.#options = { trimReductions: false, trace: null, syncTokens: [], maxErrors: 100, ...options };
    const byName = new Map();
    grammar.symbols.forEach((s, i) => { if (s.kind === SymbolKind.Terminal) byName.set(s.name, i); });
    const unknown = this.#options.syncTokens.filter((name) => !byName.has(name));
    if (unknown.length > 0) throw new Error(`unknown synchronizing token(s): ${unknown.join(', ')}`);
    this.#sync = new Set(this.#options.syncTokens.map((name) => byName.get(name)));
  }

  /** @param {Utf16Text} text @param {{trimReductions?: boolean, trace?: object|null}} [options] per-call override */
  parse(text, options = {}) {
    const { trimReductions, trace } = { ...this.#options, ...options };
    if (text.length === 0) return new ParseResult(ParseStatus.Accept);

    const symbols = this.#grammar.symbols;
    const sync = this.#sync;
    const recover = sync.size > 0;
    const maxErrors = this.#options.maxErrors;
    const lexer = new Lexer(this.#tables, text, trace);
    const machine = new LalrMachine(this.#tables, this.#grammar, trimReductions, trace);
    const failures = {
      [LexStatus.LexicalError]: ParseStatus.LexicalError,
      [LexStatus.TokenError]: ParseStatus.TokenError,
      [LexStatus.CommentError]: ParseStatus.CommentError,
    };
    const errors = [];
    const finish = (tree, truncated = false) => {
      const first = errors[0];
      return new ParseResult(first.status, first.token, first.lalrState, first.lalrStack, errors, tree, truncated);
    };
    // Cuts the stack at the deepest entry that accepts `symbol`; false if no entry does.
    const resync = (symbol) => {
      let height = machine.height;
      while (height >= 0 && !machine.acceptsAt(height, symbol)) height--;
      if (height < 0) return false;
      machine.truncate(height);
      return true;
    };

    let skipping = false; // after a syntax error: dropping tokens until a synchronizing token
    let token = null;
    for (;;) {
      if (token === null) {
        token = lexer.next();
        if (lexer.status !== LexStatus.Ok) {
          const failure = new ParseResult(failures[lexer.status], token);
          token = null;
          if (!recover || lexer.status === LexStatus.TokenError) {
            if (errors.length > 0) {
              errors.push(failure);
              return finish(null);
            }
            return failure;
          }
          errors.push(failure); // lexical and comment errors: report, drop the token, go on
          if (errors.length >= maxErrors) return finish(null, true);
          continue;
        }
      }
      const symbol = token.symbol;

      if (skipping) {
        // Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts.
        const atEnd = symbols[symbol].kind === SymbolKind.Eof;
        if ((!sync.has(symbol) && !atEnd) || !resync(symbol)) {
          if (atEnd) return finish(null);
          token = null;
          continue;
        }
        skipping = false;
      }

      if (trace) {
        const value = token.data === null ? '(null)' : token.dataText;
        trace.write(`Token Read: Lalr=${machine.state} Symbol=${symbols[symbol].name}[${symbol}] Value='${value}'`);
      }
      const result = machine.feed(token);
      if (result === LalrResult.SyntaxError) {
        const failure = new ParseResult(ParseStatus.SyntaxError, token, machine.state, machine.errorStack());
        if (!recover) return failure;
        errors.push(failure);
        if (errors.length >= maxErrors) return finish(null, true);
        skipping = true; // the offending token is looked at again: it may be the synchronizing token
        continue;
      }
      token = null;
      if (result === LalrResult.Accept) {
        const root = machine.top();
        if (errors.length > 0) return finish(root);
        return new ParseResult(ParseStatus.Accept, root, -1, [], [], recover ? root : null);
      }
    }
  }

  /** @param {string} text */
  parseString(text, options = {}) {
    return this.parse(Utf16Text.fromString(text), options);
  }

  /** @param {string} path */
  parseFile(path, options = {}) {
    return this.parse(Utf16Text.fromFile(path), options);
  }
}
