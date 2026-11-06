// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>Kind of a grammar symbol (values match the C SYMBOL* defines).</summary>
public enum SymbolKind
{
    NonTerminal = 0, Terminal = 1, WhiteSpace = 2, Eof = 3,
    CommentStart = 4, CommentEnd = 5, CommentLine = 6, Error = 7,
}

/// <summary>Kind of an LALR action (values match the C ACTION* defines).</summary>
public enum ActionKind { Shift = 1, Reduce = 2, Goto = 3, Accept = 4 }

/// <summary>Outcome of a parse (values match the C PARSE* defines).</summary>
public enum ParseStatus
{
    Accept = 0, LexicalError = 1, TokenError = 2, SyntaxError = 3, CommentError = 4, MemoryError = 5,
}
