// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import { ActionKind, CharSet, Grammar, SymbolKind } from '../src/index.js';
import type { DfaEdge, DfaState, GrammarSymbol, LalrAction, LalrState, Rule } from '../src/index.js';

const DIGITS = CharSet.fromString('0123456789');
const PLUS = CharSet.fromString('+');
const SLASH = CharSet.fromString('/');
const STAR = CharSet.fromString('*');
const WS = new CharSet([0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0xa0, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000]);

const { Shift, Reduce, Goto, Accept } = ActionKind;

const symbol = (kind: SymbolKind, name: string): GrammarSymbol => ({ kind, name });
const rule = (head: number, symbols: number[], description: string): Rule => ({ head, symbols, description });
const edge = (characterSet: CharSet, targetState: number): DfaEdge => ({ characterSet, targetState });
const dfa = (acceptSymbol: number, edges: DfaEdge[]): DfaState => ({ acceptSymbol, edges });
const act = (entry: number, kind: ActionKind, target: number): LalrAction => ({ entry, kind, target });
const lalr = (...actions: LalrAction[]): LalrState => ({ actions });

/** Hand-built tables of the "Sum" sample grammar (see docs/DESIGN.md section 8). */
export function createSumGrammar(): Grammar {
  return new Grammar({
    caseSensitive: true,
    initialSymbol: 9,
    initialDfaState: 0,
    initialLalrState: 0,
    symbols: [
      symbol(SymbolKind.Eof, 'EOF'),
      symbol(SymbolKind.Error, 'Error'),
      symbol(SymbolKind.WhiteSpace, 'Whitespace'),
      symbol(SymbolKind.CommentLine, '//'),
      symbol(SymbolKind.CommentStart, '/*'),
      symbol(SymbolKind.CommentEnd, '*/'),
      symbol(SymbolKind.Terminal, 'Number'),
      symbol(SymbolKind.Terminal, '+'),
      symbol(SymbolKind.NonTerminal, 'Expr'),
      symbol(SymbolKind.NonTerminal, 'Program'),
    ],
    rules: [
      rule(9, [8], '<Program> ::= <Expr>'),
      rule(8, [8, 7, 6], '<Expr> ::= <Expr> + Number'),
      rule(8, [6], '<Expr> ::= Number'),
    ],
    dfaStates: [
      dfa(-1, [edge(DIGITS, 1), edge(PLUS, 2), edge(WS, 3), edge(SLASH, 4), edge(STAR, 7)]),
      dfa(6, [edge(DIGITS, 1)]),
      dfa(7, []),
      dfa(2, [edge(WS, 3)]),
      dfa(-1, [edge(SLASH, 5), edge(STAR, 6)]),
      dfa(3, []),
      dfa(4, []),
      dfa(-1, [edge(SLASH, 8)]),
      dfa(5, []),
    ],
    lalrStates: [
      lalr(act(6, Shift, 1), act(8, Goto, 2), act(9, Goto, 3)),
      lalr(act(0, Reduce, 2), act(7, Reduce, 2)),
      lalr(act(0, Reduce, 0), act(7, Shift, 4)),
      lalr(act(0, Accept, 0)),
      lalr(act(6, Shift, 5)),
      lalr(act(0, Reduce, 1), act(7, Reduce, 1)),
    ],
  });
}
