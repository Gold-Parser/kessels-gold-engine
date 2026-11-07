// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { LalrMachine } from './LalrMachine.js';
import { FlatTables } from './FlatTables.js';
import { DfaTokenizer } from './DfaTokenizer.js';
import { LalrResult, ParseStatus, SymbolKind } from './enums.js';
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
    const tokenizer = new DfaTokenizer(this.#tables, text);
    const machine = new LalrMachine(this.#tables, this.#grammar, trimReductions, trace);
    const commentStarts = [];

    for (;;) {
      const token = tokenizer.nextToken();
      const kind = symbols[token.symbol].kind;

      if (commentStarts.length > 0) {
        if (kind === SymbolKind.CommentStart) commentStarts.push(token);
        else if (kind === SymbolKind.CommentEnd) commentStarts.pop();
        else if (kind === SymbolKind.Eof) {
          return new ParseResult(ParseStatus.CommentError, commentStarts[commentStarts.length - 1]);
        }
        continue;
      }

      switch (kind) {
        case SymbolKind.CommentStart:
          trace?.write('Parse: skipping comment.');
          commentStarts.push(token);
          continue;
        case SymbolKind.CommentLine:
          tokenizer.skipLineComment();
          continue;
        case SymbolKind.Error:
          return new ParseResult(ParseStatus.LexicalError, token);
        case SymbolKind.WhiteSpace:
          continue;
        case SymbolKind.NonTerminal:
          trace?.write(`Error: tokenizer returned SYMBOLNONTERMINAL '${token.dataText}'.`);
          return new ParseResult(ParseStatus.TokenError, token);
        default:
          break;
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
