// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { LalrResult, ParseStatus, SymbolKind } from './enums.js';
import { FlatTables } from './FlatTables.js';
import type { Grammar } from './Grammar.js';
import { LalrMachine } from './LalrMachine.js';
import { Lexer } from './Lexer.js';
import { LexStatus } from './LexStatus.js';
import { ParseResult } from './ParseResult.js';
import type { Token } from './Token.js';
import type { ParseTrace } from './ParseTrace.js';
import { Utf16Text } from './Utf16Text.js';

export interface ParserOptions {
  /** Collapse rules with a single non-terminal on the right-hand side (default false). */
  readonly trimReductions?: boolean;
  /** Optional debug trace sink (default none = no formatting cost). */
  readonly trace?: ParseTrace | null;
  /** Names of terminals to resynchronize on after a syntax error, e.g. [';', '}']; empty = stop at the first error.
   *  Only meaningful in the constructor options. An unknown name (or a nonterminal) throws. */
  readonly syncTokens?: readonly string[];
  /** With recovery: stop after this many errors (default 100). Constructor only. */
  readonly maxErrors?: number;
}

/** Driver loop: comments, whitespace, error kinds. Stateless between parse() calls. */
export class Parser {
  readonly #grammar: Grammar;
  readonly #tables: FlatTables;
  readonly #defaults: ParserOptions;
  readonly #sync: ReadonlySet<number>;

  constructor(grammar: Grammar, options: ParserOptions = {}) {
    this.#grammar = grammar;
    this.#tables = new FlatTables(grammar);
    this.#defaults = options;
    const byName = new Map<string, number>();
    grammar.symbols.forEach((s, i) => { if (s.kind === SymbolKind.Terminal) byName.set(s.name, i); });
    const names = options.syncTokens ?? [];
    const unknown = names.filter((name) => !byName.has(name));
    if (unknown.length > 0) throw new Error(`unknown synchronizing token(s): ${unknown.join(', ')}`);
    this.#sync = new Set(names.map((name) => byName.get(name) as number));
  }

  /** Parses `text`; `options` override the constructor defaults for this call. */
  parse(text: Utf16Text, options: ParserOptions = {}): ParseResult {
    const trimReductions = options.trimReductions ?? this.#defaults.trimReductions ?? false;
    const trace = options.trace ?? this.#defaults.trace ?? null;
    if (text.length === 0) return new ParseResult(ParseStatus.Accept);

    const symbols = this.#grammar.symbols;
    const sync = this.#sync;
    const recover = sync.size > 0;
    const maxErrors = this.#defaults.maxErrors ?? 100;
    const lexer = new Lexer(this.#tables, text, trace);
    const machine = new LalrMachine(this.#tables, this.#grammar, trimReductions, trace);
    const failures: Record<string, ParseStatus> = {
      [LexStatus.LexicalError]: ParseStatus.LexicalError,
      [LexStatus.TokenError]: ParseStatus.TokenError,
      [LexStatus.CommentError]: ParseStatus.CommentError,
    };
    const errors: ParseResult[] = [];
    const finish = (tree: Token | null, truncated = false): ParseResult => {
      const first = errors[0];
      return new ParseResult(first.status, first.token, first.lalrState, first.lalrStack, errors, tree, truncated);
    };
    // Cuts the stack at the deepest entry that accepts `symbol`; false if no entry does.
    const resync = (symbol: number): boolean => {
      let height = machine.height;
      while (height >= 0 && !machine.acceptsAt(height, symbol)) height--;
      if (height < 0) return false;
      machine.truncate(height);
      return true;
    };

    let skipping = false; // after a syntax error: dropping tokens until a synchronizing token
    let token: Token | null = null;
    for (;;) {
      if (token === null) {
        token = lexer.next();
        if (token === null || lexer.status !== LexStatus.Ok) {
          const failure = new ParseResult(failures[lexer.status], token);
          const broken = lexer.status === LexStatus.TokenError;
          token = null;
          if (!recover || broken) {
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

  parseString(text: string, options: ParserOptions = {}): ParseResult {
    return this.parse(Utf16Text.fromString(text), options);
  }

  parseFile(path: string, options: ParserOptions = {}): ParseResult {
    return this.parse(Utf16Text.fromFile(path), options);
  }
}
