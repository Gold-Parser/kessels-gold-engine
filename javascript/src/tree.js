// Tree utilities: walking, visiting, searching, text extraction and S-expressions.
//
// An add-on: nothing in the engine core imports it (import { toSexp } from 'kessels-gold-engine/tree').
// Every function is iterative, so very deep trees (long left-recursive chains) are safe.
// Identical in design in every language port; see docs/TREE.md.

/**
 * Every token of the tree, parents before children, children in order (pre-order).
 * @param {import('./Token.js').Token} root
 * @returns {Generator<import('./Token.js').Token>}
 */
export function* walk(root) {
  const stack = [root];
  while (stack.length > 0) {
    const token = stack.pop();
    yield token;
    for (let i = token.children.length - 1; i >= 0; i--) stack.push(token.children[i]);
  }
}

/**
 * Depth-first visit with callbacks. enter(token) runs before the children; returning false skips them (leave
 * still runs). leave(token) runs after the children. Either callback may be omitted.
 * @param {import('./Token.js').Token} root
 * @param {{enter?: (token: import('./Token.js').Token) => unknown, leave?: (token: import('./Token.js').Token) => unknown}} [callbacks]
 */
export function visit(root, { enter, leave } = {}) {
  const stack = [[root, false]];
  while (stack.length > 0) {
    const [token, leaving] = stack.pop();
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
export function* terminals(root) {
  for (const token of walk(root)) if (!token.isReduction) yield token;
}

/** The texts of all terminals concatenated (no separators). */
export function text(root) {
  let out = '';
  for (const token of terminals(root)) out += token.dataText ?? '';
  return out;
}

/** Name of the token's symbol (for a reduction: the rule's nonterminal). */
export function symbolName(grammar, token) {
  return grammar.symbols[token.symbol].name;
}

/** All tokens (pre-order) for which predicate(token) is true. */
export function findAll(root, predicate) {
  const found = [];
  for (const token of walk(root)) if (predicate(token)) found.push(token);
  return found;
}

/** The first token (pre-order) for which predicate(token) is true, else null. */
export function findFirst(root, predicate) {
  for (const token of walk(root)) if (predicate(token)) return token;
  return null;
}

/** The direct children whose symbol is called name. */
export function childrenNamed(grammar, token, name) {
  return token.children.filter((child) => symbolName(grammar, child) === name);
}

/** The first direct child whose symbol is called name, else null. */
export function childNamed(grammar, token, name) {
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
export function toSexp(grammar, root, { pretty = false } = {}) {
  const out = [];
  const stack = []; // frame: [token, next child index, indent, block]
  const open = (token, indent, newline) => {
    const block = pretty && token.children.some((child) => child.isReduction);
    if (newline) out.push(`\n${'  '.repeat(indent)}`);
    out.push(`(${atom(symbolName(grammar, token).replaceAll(' ', '_'))}`);
    stack.push([token, 0, indent, block]);
  };

  if (root.isReduction) open(root, 0, false);
  else out.push(atom(root.dataText ?? ''));
  while (stack.length > 0) {
    const frame = stack[stack.length - 1];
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
      out.push(`\n${'  '.repeat(indent + 1)}${atom(child.dataText ?? '')}`);
    } else {
      out.push(` ${atom(child.dataText ?? '')}`);
    }
  }
  return out.join('');
}

/** value as an S-expression atom: bare when safe, otherwise quoted and escaped (see toSexp). */
export function atom(value) {
  if (/^[!-~]+$/.test(value) && !/[()";\\]/.test(value)) return value;
  const escaped = value.replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
  return `"${escaped}"`;
}
