// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { LalrMachine } from './LalrMachine.js';
import { FlatTables } from './FlatTables.js';
import { Lexer } from './Lexer.js';
import { LexStatus } from './LexStatus.js';
import { LalrResult, ParseStatus } from './enums.js';
import { ParseResult } from './ParseResult.js';
import { Utf16Text } from './Utf16Text.js';

/** Driver loop: comments, whitespace, error kinds. Stateless between parse() calls. */
export class Parser {
  #grammar;
  #tables;
  #options;

  /**
   * @param {import('./Grammar.js').Grammar} grammar
   * @param {{trimReductions?: boolean, trace?: {write(line: string): void}|null}} [options]
   */
  constructor(grammar, options = {}) {
    this.#grammar = grammar;
    this.#tables = new FlatTables(grammar);
    this.#options = { trimReductions: false, trace: null, ...options };
  }

  /** @param {Utf16Text} text @param {{trimReductions?: boolean, trace?: object|null}} [options] per-call override */
  parse(text, options = {}) {
    const { trimReductions, trace } = { ...this.#options, ...options };
    if (text.length === 0) return new ParseResult(ParseStatus.Accept);

    const symbols = this.#grammar.symbols;
    const lexer = new Lexer(this.#tables, text, trace);
    const machine = new LalrMachine(this.#tables, this.#grammar, trimReductions, trace);

    for (;;) {
      const token = lexer.next();
      if (lexer.status !== LexStatus.Ok) {
        const failures = {
          [LexStatus.LexicalError]: ParseStatus.LexicalError,
          [LexStatus.TokenError]: ParseStatus.TokenError,
          [LexStatus.CommentError]: ParseStatus.CommentError,
        };
        return new ParseResult(failures[lexer.status], token);
      }

      if (trace) {
        const value = token.data === null ? '(null)' : token.dataText;
        trace.write(`Token Read: Lalr=${machine.state} Symbol=${symbols[token.symbol].name}[${token.symbol}] Value='${value}'`);
      }
      const result = machine.feed(token);
      if (result === LalrResult.SyntaxError) {
        return new ParseResult(ParseStatus.SyntaxError, token, machine.state, machine.errorStack());
      }
      if (result === LalrResult.Accept) return new ParseResult(ParseStatus.Accept, machine.top());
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
