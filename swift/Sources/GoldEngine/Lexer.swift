// Lexer-only and chunked access to the tokenizer (comments and white space handled).
// Added on top of the Kessels engine port; the layout is identical in every language port.
// The parser itself reads its tokens through this class, so both always agree.

/// Thrown by a ``Lexer`` that is used wrongly (`feed` on a non-streaming lexer, or after `finish`).
public struct LexerUsageError: Error, CustomStringConvertible {
    public let message: String
    public var description: String { message }
}

/// Yields the significant terminals of an input: no tree, no LALR machine.
/// White space and comments (nested block comments and line comments) are skipped exactly like the parser does.
/// After EOF the EOF token is returned again on every call. A lexical error does not stop the lexer; it continues
/// behind the character.
public final class Lexer {
    private let tables: FlatTables
    private let trace: ParseTrace?
    private let streaming: Bool
    private var comments: [Token] = []
    private var tokenizer: DfaTokenizer
    private var skippingLine = false

    /// Outcome of the last ``next()``.
    public private(set) var status: LexStatus = .ok

    /// The token of the last error status, otherwise nil.
    public private(set) var errorToken: Token?

    public convenience init(_ grammar: Grammar, _ text: Utf16Text) {
        self.init(FlatTables(grammar), text)
    }

    public init(_ tables: FlatTables, _ text: Utf16Text, trace: ParseTrace? = nil) {
        self.tables = tables
        self.tokenizer = DfaTokenizer(tables, text)
        self.trace = trace
        self.streaming = false
    }

    private init(streaming tables: FlatTables, trace: ParseTrace?) {
        self.tables = tables
        self.tokenizer = DfaTokenizer(tables, Utf16Text(units: []), line: 1, column: 1, offset: 0, complete: false)
        self.trace = trace
        self.streaming = true
    }

    /// A lexer that receives its input in pieces: `feed` chunks, then `finish`. A token is only returned when it is
    /// certain that more input cannot change it, so the token stream (symbols, text, line, column, offsets) is identical
    /// for every way of cutting the input.
    public static func streaming(_ tables: FlatTables, trace: ParseTrace? = nil) -> Lexer {
        Lexer(streaming: tables, trace: trace)
    }

    public var line: Int { tokenizer.line }
    public var column: Int { tokenizer.column }
    public var offset: Int { tokenizer.offset }

    /// Appends input (streaming lexers only). Chunks may split tokens, surrogate pairs and CR LF.
    public func feed(units chunk: [UInt16]) throws {
        guard streaming else { throw LexerUsageError(message: "feed() needs a lexer created with Lexer.streaming()") }
        let old = tokenizer
        if old.isComplete { throw LexerUsageError(message: "feed() after finish()") }
        let joined = Array(old.remaining) + chunk
        tokenizer = DfaTokenizer(tables, Utf16Text(units: joined), line: old.line, column: old.column,
                                 offset: old.offset, complete: false)
    }

    /// Same as ``feed(units:)`` for a Swift string.
    public func feed(_ chunk: String) throws {
        try feed(units: Array(chunk.utf16))
    }

    /// Declares the input complete (streaming lexers only).
    public func finish() {
        if streaming {
            tokenizer.setComplete()
        }
    }

    /// The next significant token, or nil when the status is `.needMore`.
    public func next() -> Token? {
        let grammar = tables.grammar
        while true {
            if skippingLine {
                if !tokenizer.skipLineComment() {
                    status = .needMore
                    return nil
                }
                skippingLine = false
            }

            guard let token = tokenizer.nextToken() else {
                status = .needMore
                return nil
            }
            let kind = grammar.kindOf(token.symbol)

            if !comments.isEmpty {
                switch kind {
                case .commentStart:
                    comments.append(token)
                case .commentEnd:
                    comments.removeLast()
                case .eof:
                    let start = comments[comments.count - 1]
                    comments.removeAll()
                    return fail(.commentError, start)
                default:
                    break
                }
                continue
            }

            switch kind {
            case .commentStart:
                trace?.write("Parse: skipping comment.")
                comments.append(token)
            case .commentLine:
                skippingLine = true
            case .error:
                return fail(.lexicalError, token)
            case .whiteSpace:
                break
            case .nonTerminal:
                trace?.write("Error: tokenizer returned SYMBOLNONTERMINAL '\(token.dataText ?? "")'.")
                return fail(.tokenError, token)
            default:
                status = .ok
                return token
            }
        }
    }

    /// Terminals until EOF (not yielded), an error or, when streaming, the end of the fed input. Afterwards `status`
    /// tells which of those happened; iterating again continues.
    public var tokens: AnySequence<Token> {
        AnySequence { [self] in
            AnyIterator { [self] in
                guard let token = next(), status == .ok, tables.grammar.kindOf(token.symbol) != .eof else { return nil }
                return token
            }
        }
    }

    private func fail(_ failure: LexStatus, _ token: Token) -> Token {
        status = failure
        errorToken = token
        return token
    }
}
