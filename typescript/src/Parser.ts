// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { DfaTokenizer } from './DfaTokenizer.js';
import { LalrResult, ParseStatus, SymbolKind } from './enums.js';
import { FlatTables } from './FlatTables.js';
import type { Grammar } from './Grammar.js';
import { LalrMachine } from './LalrMachine.js';
import { ParseResult } from './ParseResult.js';
import type { ParseTrace } from './ParseTrace.js';
import type { Token } from './Token.js';
import { Utf16Text } from './Utf16Text.js';

export interface ParserOptions {
  /** Collapse rules with a single non-terminal on the right-hand side (default false). */
  readonly trimReductions?: boolean;
  /** Optional debug trace sink (default none = no formatting cost). */
  readonly trace?: ParseTrace | null;
}

/** Driver loop: comments, whitespace, error kinds. Stateless between parse() calls. */
export class Parser {
  readonly #grammar: Grammar;
  readonly #tables: FlatTables;
  readonly #defaults: ParserOptions;

  constructor(grammar: Grammar, options: ParserOptions = {}) {
    this.#grammar = grammar;
    this.#tables = new FlatTables(grammar);
    this.#defaults = options;
  }

  /** Parses `text`; `options` override the constructor defaults for this call. */
  parse(text: Utf16Text, options: ParserOptions = {}): ParseResult {
    const trimReductions = options.trimReductions ?? this.#defaults.trimReductions ?? false;
    const trace = options.trace ?? this.#defaults.trace ?? null;
    if (text.length === 0) return new ParseResult(ParseStatus.Accept);

    const symbols = this.#grammar.symbols;
    const tokenizer = new DfaTokenizer(this.#tables, text);
    const machine = new LalrMachine(this.#tables, this.#grammar, trimReductions, trace);
    const commentStarts: Token[] = [];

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

  parseString(text: string, options: ParserOptions = {}): ParseResult {
    return this.parse(Utf16Text.fromString(text), options);
  }

  parseFile(path: string, options: ParserOptions = {}): ParseResult {
    return this.parse(Utf16Text.fromFile(path), options);
  }
}
