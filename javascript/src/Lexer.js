// Lexer-only and chunked access to the tokenizer (comments and white space handled).
// Added on top of the Kessels engine port; the layout is identical in every language port.
// The parser itself reads its tokens through this class, so both always agree.
import { SymbolKind } from './enums.js';
import { DfaTokenizer } from './DfaTokenizer.js';
import { FlatTables } from './FlatTables.js';
import { LexStatus } from './LexStatus.js';
import { Utf16Text } from './Utf16Text.js';

/**
 * Yields the significant terminals of an input: no tree, no LALR machine.
 *
 * White space and comments (nested block comments and line comments) are skipped exactly like the parser
 * does. Tokens are zero-copy views of the text. After EOF the EOF token is returned again on every call.
 * A lexical error does not stop the lexer; it continues behind the character.
 */
export class Lexer {
  #tables;
  #trace;
  #tokenizer;
  #streaming = false;
  #skippingLine = false;
  /** @type {import('./Token.js').Token[]} */
  #comments = [];

  /** Outcome of the last next() call (see LexStatus). */
  status = LexStatus.Ok;
  /** The token of the last error status, otherwise null. */
  errorToken = null;

  /**
   * @param {import('./FlatTables.js').FlatTables|import('./Grammar.js').Grammar} tables
   * @param {Utf16Text} text
   * @param {import('./ParseTrace.js').ParseTrace|null} [trace]
   */
  constructor(tables, text, trace = null) {
    this.#tables = tables instanceof FlatTables ? tables : new FlatTables(tables);
    this.#trace = trace;
    this.#tokenizer = new DfaTokenizer(this.#tables, text);
  }

  /**
   * A lexer that receives its input in pieces: feed() chunks, then finish().
   *
   * A token is only returned when it is certain that more input cannot change it, so the token stream (symbols,
   * text, line, column, offsets) is identical for every way of cutting the input. Tokens are views into the
   * current buffer and stay valid until the next feed().
   */
  static streaming(tables, trace = null) {
    const lexer = new Lexer(tables, Utf16Text.fromString(''), trace);
    lexer.#streaming = true;
    lexer.#tokenizer = new DfaTokenizer(lexer.#tables, Utf16Text.fromString(''), { final: false });
    return lexer;
  }

  /**
   * Appends input (streaming lexers only). Chunks may split tokens, surrogate pairs and CR LF.
   * @param {string|Utf16Text} chunk
   */
  feed(chunk) {
    if (!this.#streaming) throw new Error('feed() needs a lexer created with Lexer.streaming()');
    const old = this.#tokenizer;
    if (old.final) throw new Error('feed() after finish()');
    const text = typeof chunk === 'string' ? Utf16Text.fromString(chunk) : chunk;
    const rest = old.remaining;
    const joined = new Uint16Array(rest.length + text.length);
    joined.set(rest, 0);
    joined.set(text.unitsFrom(0), rest.length);
    this.#tokenizer = new DfaTokenizer(this.#tables, new Utf16Text(joined), {
      line: old.line,
      column: old.column,
      offset: old.offset,
      final: false,
    });
  }

  /** Declares the input complete (streaming lexers only). */
  finish() {
    if (this.#streaming) this.#tokenizer.final = true;
  }

  get line() {
    return this.#tokenizer.line;
  }

  get column() {
    return this.#tokenizer.column;
  }

  get offset() {
    return this.#tokenizer.offset;
  }

  /** The next significant token, or null when the status is LexStatus.NeedMore. */
  next() {
    const symbols = this.#tables.grammar.symbols;
    const tokenizer = this.#tokenizer;
    for (;;) {
      if (this.#skippingLine) {
        if (!tokenizer.skipLineComment()) {
          this.status = LexStatus.NeedMore;
          return null;
        }
        this.#skippingLine = false;
      }
      let token = tokenizer.nextToken();
      if (token === null) {
        this.status = LexStatus.NeedMore;
        return null;
      }
      const kind = symbols[token.symbol].kind;

      if (this.#comments.length > 0) {
        if (kind === SymbolKind.CommentStart) this.#comments.push(token);
        else if (kind === SymbolKind.CommentEnd) this.#comments.pop();
        else if (kind === SymbolKind.Eof) {
          token = this.#comments[this.#comments.length - 1];
          this.#comments = [];
          return this.#fail(LexStatus.CommentError, token);
        }
        continue;
      }

      switch (kind) {
        case SymbolKind.CommentStart:
          this.#trace?.write('Parse: skipping comment.');
          this.#comments.push(token);
          continue;
        case SymbolKind.CommentLine:
          this.#skippingLine = true;
          continue;
        case SymbolKind.Error:
          return this.#fail(LexStatus.LexicalError, token);
        case SymbolKind.WhiteSpace:
          continue;
        case SymbolKind.NonTerminal:
          this.#trace?.write(`Error: tokenizer returned SYMBOLNONTERMINAL '${token.dataText}'.`);
          return this.#fail(LexStatus.TokenError, token);
        default:
          this.status = LexStatus.Ok;
          return token;
      }
    }
  }

  /**
   * Terminals until EOF (not yielded), an error or, when streaming, the end of the fed input. Afterwards
   * `status` tells which of those happened; iterating again continues.
   */
  *[Symbol.iterator]() {
    const symbols = this.#tables.grammar.symbols;
    for (;;) {
      const token = this.next();
      if (token === null || this.status !== LexStatus.Ok || symbols[token.symbol].kind === SymbolKind.Eof) return;
      yield token;
    }
  }

  #fail(status, token) {
    this.status = status;
    this.errorToken = token;
    return token;
  }
}
