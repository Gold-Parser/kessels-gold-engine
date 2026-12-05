// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/// Kind of a grammar symbol (values match the C SYMBOL* defines).
public enum SymbolKind: Int, Sendable {
    case nonTerminal = 0, terminal = 1, whiteSpace = 2, eof = 3
    case commentStart = 4, commentEnd = 5, commentLine = 6, error = 7
}

/// Kind of an LALR action (values match the C ACTION* defines).
public enum ActionKind: Int, Sendable { case shift = 1, reduce = 2, goto = 3, accept = 4 }

/// Outcome of a parse (values match the C PARSE* defines).
public enum ParseStatus: Int, Sendable {
    case accept = 0, lexicalError = 1, tokenError = 2, syntaxError = 3, commentError = 4, memoryError = 5
}

/// Outcome of the last ``Lexer/next()`` call.
public enum LexStatus: Sendable {
    /// A terminal, or the EOF token once the input is complete.
    case ok
    /// Chunked input: call `feed` or `finish`, then `next` again.
    case needMore
    /// The token is the unrecognised character.
    case lexicalError
    /// The tables produced a non-terminal (corrupt grammar).
    case tokenError
    /// End of input inside a block comment; the token is the innermost comment start.
    case commentError
}

/// Name of an enum case with a capital first letter ("syntaxError" becomes "SyntaxError"), the spelling every other
/// language port prints.
public func pascalName(_ value: Any) -> String {
    let name = String(describing: value)
    guard let first = name.first else { return name }
    return first.uppercased() + name.dropFirst()
}
