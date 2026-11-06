// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import {
  ActionKind, CharSet, DfaEdge, DfaState, Grammar, GrammarSymbol, LalrAction, LalrState, Rule, SymbolKind,
} from '../src/index.js';

const DIGITS = CharSet.fromString('0123456789');
const PLUS = CharSet.fromString('+');
const SLASH = CharSet.fromString('/');
const STAR = CharSet.fromString('*');
const WS = new CharSet([0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0xa0, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000]);

const { Shift, Reduce, Goto, Accept } = ActionKind;

/** Hand-built tables of the "Sum" sample grammar (see docs/DESIGN.md section 8). */
export function createSumGrammar() {
  return new Grammar({
    caseSensitive: true,
    initialSymbol: 9,
    initialDfaState: 0,
    initialLalrState: 0,
    symbols: [
      new GrammarSymbol(SymbolKind.Eof, 'EOF'),
      new GrammarSymbol(SymbolKind.Error, 'Error'),
      new GrammarSymbol(SymbolKind.WhiteSpace, 'Whitespace'),
      new GrammarSymbol(SymbolKind.CommentLine, '//'),
      new GrammarSymbol(SymbolKind.CommentStart, '/*'),
      new GrammarSymbol(SymbolKind.CommentEnd, '*/'),
      new GrammarSymbol(SymbolKind.Terminal, 'Number'),
      new GrammarSymbol(SymbolKind.Terminal, '+'),
      new GrammarSymbol(SymbolKind.NonTerminal, 'Expr'),
      new GrammarSymbol(SymbolKind.NonTerminal, 'Program'),
    ],
    rules: [
      new Rule(9, [8], '<Program> ::= <Expr>'),
      new Rule(8, [8, 7, 6], '<Expr> ::= <Expr> + Number'),
      new Rule(8, [6], '<Expr> ::= Number'),
    ],
    dfaStates: [
      new DfaState(-1, [new DfaEdge(DIGITS, 1), new DfaEdge(PLUS, 2), new DfaEdge(WS, 3), new DfaEdge(SLASH, 4), new DfaEdge(STAR, 7)]),
      new DfaState(6, [new DfaEdge(DIGITS, 1)]),
      new DfaState(7, []),
      new DfaState(2, [new DfaEdge(WS, 3)]),
      new DfaState(-1, [new DfaEdge(SLASH, 5), new DfaEdge(STAR, 6)]),
      new DfaState(3, []),
      new DfaState(4, []),
      new DfaState(-1, [new DfaEdge(SLASH, 8)]),
      new DfaState(5, []),
    ],
    lalrStates: [
      new LalrState([new LalrAction(6, Shift, 1), new LalrAction(8, Goto, 2), new LalrAction(9, Goto, 3)]),
      new LalrState([new LalrAction(0, Reduce, 2), new LalrAction(7, Reduce, 2)]),
      new LalrState([new LalrAction(0, Reduce, 0), new LalrAction(7, Shift, 4)]),
      new LalrState([new LalrAction(0, Accept, 0)]),
      new LalrState([new LalrAction(6, Shift, 5)]),
      new LalrState([new LalrAction(0, Reduce, 1), new LalrAction(7, Reduce, 1)]),
    ],
  });
}
