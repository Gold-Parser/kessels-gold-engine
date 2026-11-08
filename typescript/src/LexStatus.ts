// Lexer-only and chunked access to the tokenizer; added on top of the Kessels engine port.

/** Outcome of the last Lexer.next() call. */
export const LexStatus = {
  /** A terminal, or the EOF token once the input is complete. */
  Ok: 'Ok',
  /** Chunked input: call feed() or finish(), then next() again. */
  NeedMore: 'NeedMore',
  /** The token is the unrecognised character. */
  LexicalError: 'LexicalError',
  /** The tables produced a non-terminal (corrupt grammar). */
  TokenError: 'TokenError',
  /** End of input inside a block comment; the token is the innermost comment start. */
  CommentError: 'CommentError',
} as const;
export type LexStatus = (typeof LexStatus)[keyof typeof LexStatus];
