// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/** Kinds of grammar symbols (values equal the C SYMBOL* defines). @readonly @enum {number} */
export const SymbolKind = Object.freeze({
  NonTerminal: 0,
  Terminal: 1,
  WhiteSpace: 2,
  Eof: 3,
  CommentStart: 4,
  CommentEnd: 5,
  CommentLine: 6,
  Error: 7,
});

/** LALR action kinds (values equal the C ACTION* defines). @readonly @enum {number} */
export const ActionKind = Object.freeze({
  Shift: 1,
  Reduce: 2,
  Goto: 3,
  Accept: 4,
});

/** Parse outcomes (values equal the C PARSE* defines). @readonly @enum {number} */
export const ParseStatus = Object.freeze({
  Accept: 0,
  LexicalError: 1,
  TokenError: 2,
  SyntaxError: 3,
  CommentError: 4,
  MemoryError: 5,
});

/** Result of one LalrMachine.feed() call. @readonly @enum {number} */
export const LalrResult = Object.freeze({
  SyntaxError: 0,
  Accept: 1,
  Shift: 2,
  Goto: 3,
});

/** GOLD convention hard-coded by the original engine. */
export const EOF_SYMBOL = 0;
export const ERROR_SYMBOL = 1;
