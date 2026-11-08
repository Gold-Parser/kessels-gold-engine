// Tree utilities: walking, visiting, searching, text extraction and S-expressions.
//
// An add-on: nothing in the engine core imports it (import { toSexp } from './tree.js').
// Every function is iterative, so very deep trees (long left-recursive chains) are safe.
// Identical in design in every language port; see docs/TREE.md.

import type { Grammar } from './Grammar.js';
import type { Token } from './Token.js';

export type Predicate = (token: Token) => boolean;

/** Every token of the tree, parents before children, children in order (pre-order). */
export function* walk(root: Token): Generator<Token> {
  const stack: Token[] = [root];
  while (stack.length > 0) {
    const token = stack.pop()!;
    yield token;
    for (let i = token.children.length - 1; i >= 0; i--) stack.push(token.children[i]);
  }
}

/**
 * Depth-first visit with callbacks. enter(token) runs before the children; returning false skips them (leave
 * still runs). leave(token) runs after the children. Either callback may be omitted.
 */
export function visit(root: Token, { enter, leave }: { enter?: (token: Token) => unknown; leave?: (token: Token) => unknown } = {}): void {
  const stack: Array<[Token, boolean]> = [[root, false]];
  while (stack.length > 0) {
    const [token, leaving] = stack.pop()!;
    if (leaving) {
      if (leave) leave(token);
      continue;
    }
    const descend = !enter || enter(token) !== false;
    stack.push([token, true]);
    if (descend) for (let i = token.children.length - 1; i >= 0; i--) stack.push([token.children[i], false]);
  }
}

/** The terminals of the tree in source order. */
export function* terminals(root: Token): Generator<Token> {
  for (const token of walk(root)) if (!token.isReduction) yield token;
}

/** The texts of all terminals concatenated (no separators). */
export function text(root: Token): string {
  let out = '';
  for (const token of terminals(root)) out += token.dataText;
  return out;
}

/** Name of the token's symbol (for a reduction: the rule's nonterminal). */
export function symbolName(grammar: Grammar, token: Token): string {
  return grammar.symbols[token.symbol].name;
}

/** All tokens (pre-order) for which predicate(token) is true. */
export function findAll(root: Token, predicate: Predicate): Token[] {
  const found: Token[] = [];
  for (const token of walk(root)) if (predicate(token)) found.push(token);
  return found;
}

/** The first token (pre-order) for which predicate(token) is true, else null. */
export function findFirst(root: Token, predicate: Predicate): Token | null {
  for (const token of walk(root)) if (predicate(token)) return token;
  return null;
}

/** The direct children whose symbol is called name. */
export function childrenNamed(grammar: Grammar, token: Token, name: string): Token[] {
  return token.children.filter((child) => symbolName(grammar, child) === name);
}

/** The first direct child whose symbol is called name, else null. */
export function childNamed(grammar: Grammar, token: Token, name: string): Token | null {
  return token.children.find((child) => symbolName(grammar, child) === name) ?? null;
}

/**
 * The tree as an S-expression. A reduction is "(Name child ...)" with spaces in the name written as "_"; a
 * terminal is its text. Text is written bare when it is non-empty and made of the characters "!".."~" except
 * ( ) " ; \ ; otherwise it is double-quoted with \", \\, \n, \r and \t escapes.
 *
 * pretty: true puts every child of a reduction that has a reduction child on its own line, indented two spaces
 * per level; a reduction whose children are all terminals stays on one line.
 */
export function toSexp(grammar: Grammar, root: Token, { pretty = false }: { pretty?: boolean } = {}): string {
  const out: string[] = [];
  const stack: Array<[Token, number, number, boolean]> = []; // frame: [token, next child index, indent, block]
  const open = (token: Token, indent: number, newline: boolean): void => {
    const block = pretty && token.children.some((child) => child.isReduction);
    if (newline) out.push(`\n${'  '.repeat(indent)}`);
    out.push(`(${atom(symbolName(grammar, token).replaceAll(' ', '_'))}`);
    stack.push([token, 0, indent, block]);
  };

  if (root.isReduction) open(root, 0, false);
  else out.push(atom(root.dataText));
  while (stack.length > 0) {
    const frame = stack[stack.length - 1]!;
    const [token, index, indent, block] = frame;
    if (index >= token.children.length) {
      out.push(')');
      stack.pop();
      continue;
    }
    frame[1]++;
    const child = token.children[index];
    if (child.isReduction) {
      if (!block) out.push(' ');
      open(child, indent + 1, block);
    } else if (block) {
      out.push(`\n${'  '.repeat(indent + 1)}${atom(child.dataText)}`);
    } else {
      out.push(` ${atom(child.dataText)}`);
    }
  }
  return out.join('');
}

/** value as an S-expression atom: bare when safe, otherwise quoted and escaped (see toSexp). */
export function atom(value: string): string {
  if (/^[!-~]+$/.test(value) && !/[()";\\]/.test(value)) return value;
  const escaped = value.replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
  return `"${escaped}"`;
}
