// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/// Sink for the engine's debug messages; one finished line (no newline) per call.
public protocol ParseTrace: AnyObject {
    func write(_ line: String)
}

/// Writes trace lines to standard output.
public final class ConsoleTrace: ParseTrace {
    public init() {}

    public func write(_ line: String) {
        print(line)
    }
}

/// Thrown by ``Parser`` for an unusable option, e.g. an unknown synchronizing token name.
public struct ParserArgumentError: Error, CustomStringConvertible {
    public let message: String
    public var description: String { message }
}

/// Per-parse options. `trace` may be nil (tracing off). `syncTokens` are names of terminals to resynchronize on after a
/// syntax error (error recovery, e.g. ";" and "}"); empty = stop at the first error. `maxErrors` stops a recovering
/// parse after that many errors. An unknown name (or a nonterminal) makes `Parser.parse` throw `ParserArgumentError`.
public struct ParserOptions {
    public var trimReductions: Bool
    public var trace: ParseTrace?
    public var syncTokens: [String]
    public var maxErrors: Int

    public init(trimReductions: Bool = false, trace: ParseTrace? = nil, syncTokens: [String] = [], maxErrors: Int = 100) {
        self.trimReductions = trimReductions
        self.trace = trace
        self.syncTokens = syncTokens
        self.maxErrors = maxErrors
    }
}

/// Result of a parse. `token` is the root on success, the offending token on error (may be nil).
/// `lalrStack` (syntax errors only) is the LALR state stack, bottom to top, before the failing token caused any
/// reduction; see `Diagnostics.exactExpectedSymbols`.
/// With error recovery (`ParserOptions.syncTokens`) `errors` lists every error found, in input order, each as a
/// ParseResult of its own (so `Diagnostics.formatError` works on it); status/token/lalrState/lalrStack then describe the
/// first error. `tree` is the parse tree when the input was parsed to the end (also after recovered errors), otherwise
/// nil; `truncated` is true when parsing stopped because `maxErrors` was reached.
public struct ParseResult {
    public var status: ParseStatus
    public var token: Token?
    public var lalrState: Int
    /// Never nil; empty unless the status is `.syntaxError`.
    public var lalrStack: [Int]
    /// Every error found with error recovery; empty without recovery.
    public var errors: [ParseResult]
    /// The parse tree, also after recovered errors; nil when the parse could not run to the end (or without recovery).
    public var tree: Token?
    /// Parsing stopped because `maxErrors` was reached.
    public var truncated: Bool

    public init(_ status: ParseStatus, _ token: Token?, lalrState: Int = -1, lalrStack: [Int] = []) {
        self.status = status
        self.token = token
        self.lalrState = lalrState
        self.lalrStack = lalrStack
        self.errors = []
        self.tree = nil
        self.truncated = false
    }

    public var isAccepted: Bool { status == .accept }
}
