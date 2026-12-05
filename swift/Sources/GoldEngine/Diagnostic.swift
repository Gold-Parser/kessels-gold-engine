// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/// A position: `offset` is a UTF-16 code-unit index; `line` and `column` are 1-based.
public struct Position: Sendable, Equatable {
    public let offset: Int
    public let line: Int
    public let column: Int

    public init(offset: Int, line: Int, column: Int) {
        self.offset = offset
        self.line = line
        self.column = column
    }
}

/// Half-open range of the offending token.
public struct SourceRange: Sendable, Equatable {
    public let start: Position
    public let end: Position

    public init(start: Position, end: Position) {
        self.start = start
        self.end = end
    }
}

/// The token that was found; `text` is nil at the end of input.
public struct Found: Sendable, Equatable {
    public let symbol: String
    public let text: String?

    public init(symbol: String, text: String?) {
        self.symbol = symbol
        self.text = text
    }
}

/// A suggestion: `kind` is "did-you-mean"; `replacement` would replace the diagnostic's range.
public struct Hint: Sendable, Equatable {
    public let kind: String
    public let message: String
    public let replacement: String

    public init(kind: String, message: String, replacement: String) {
        self.kind = kind
        self.message = message
        self.replacement = replacement
    }
}

/// Structured error (see docs/DIAGNOSTICS.md): the data step of `Diagnostics.formatError`. `range`, `found` and `label`
/// are nil without a token; `expected` holds terminal names (EOF is "EOF") and is empty unless the error is a syntax
/// error. `hints` are suggestions such as "did you mean". `code` is syntax-error, lexical-error, tokenizer-error,
/// comment-error or memory-error. Render it with `Diagnostics.renderText`, `renderJson` or `renderLsp`.
public struct Diagnostic: Sendable, Equatable {
    public let severity: String
    public let code: String
    public let message: String
    public let label: String?
    public let source: String
    public let range: SourceRange?
    public let found: Found?
    public let expected: [String]
    public let hints: [Hint]

    public init(severity: String, code: String, message: String, label: String?, source: String, range: SourceRange?,
                found: Found?, expected: [String], hints: [Hint]) {
        self.severity = severity
        self.code = code
        self.message = message
        self.label = label
        self.source = source
        self.range = range
        self.found = found
        self.expected = expected
        self.hints = hints
    }
}
