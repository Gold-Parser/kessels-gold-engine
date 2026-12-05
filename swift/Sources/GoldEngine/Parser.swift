// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/// Parser driver (C: Parse). Stateless between calls, so one instance can be reused.
public final class Parser {
    private let grammar: Grammar
    private let tables: FlatTables

    public init(_ grammar: Grammar) {
        self.grammar = grammar
        self.tables = FlatTables(grammar)
    }

    public func parseString(_ text: String, options: ParserOptions = ParserOptions()) throws -> ParseResult {
        try parse(Utf16Text.fromString(text), options: options)
    }

    public func parseFile(_ path: String, options: ParserOptions = ParserOptions()) throws -> ParseResult {
        try parse(Utf16Text.fromFile(path), options: options)
    }

    public func parse(_ text: Utf16Text, options: ParserOptions = ParserOptions()) throws -> ParseResult {
        if text.length == 0 {
            return ParseResult(.accept, nil)
        }

        let trace = options.trace
        let sync = try resolveSyncTokens(options)
        let recover = sync != nil
        let maxErrors = options.maxErrors
        let lexer = Lexer(tables, text, trace: trace)
        let machine = LalrMachine(tables, grammar, trimReductions: options.trimReductions, trace: trace)
        var errors: [ParseResult] = []

        func finish(_ tree: Token?, truncated: Bool = false) -> ParseResult {
            var result = errors[0]
            result.errors = errors
            result.tree = tree
            result.truncated = truncated
            return result
        }

        // Cuts the stack at the deepest entry that accepts `symbol`; false if no entry does.
        func resync(_ symbol: Int) -> Bool {
            var height = machine.height
            while height >= 0 && !machine.acceptsAt(height, symbol) {
                height -= 1
            }
            if height < 0 {
                return false
            }
            machine.truncate(height)
            return true
        }

        var skipping = false // after a syntax error: dropping tokens until a synchronizing token
        var pending: Token?
        while true {
            if pending == nil {
                let read = lexer.next()!
                pending = read
                if lexer.status != .ok {
                    let failStatus: ParseStatus
                    switch lexer.status {
                    case .lexicalError: failStatus = .lexicalError
                    case .tokenError: failStatus = .tokenError
                    default: failStatus = .commentError
                    }
                    let failure = ParseResult(failStatus, read)
                    let broken = lexer.status == .tokenError
                    pending = nil
                    if !recover || broken {
                        if !errors.isEmpty {
                            errors.append(failure)
                            return finish(nil)
                        }
                        return failure
                    }
                    errors.append(failure) // lexical and comment errors: report, drop the token, go on
                    if errors.count >= maxErrors {
                        return finish(nil, truncated: true)
                    }
                    continue
                }
            }
            let token = pending!
            let symbol = token.symbol
            let atEnd = grammar.kindOf(symbol) == .eof

            if skipping {
                // Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts.
                if (!sync![symbol] && !atEnd) || !resync(symbol) {
                    if atEnd {
                        return finish(nil)
                    }
                    pending = nil
                    continue
                }
                skipping = false
            }

            trace?.write("Token Read: Lalr=\(machine.state) Symbol=\(grammar.nameOf(symbol))[\(symbol)] Value='\(token.dataText ?? "(null)")'")
            let step = machine.feed(token)
            if step == .syntaxError {
                let failure = ParseResult(.syntaxError, token, lalrState: machine.state, lalrStack: machine.errorStack())
                if !recover {
                    return failure
                }
                errors.append(failure)
                if errors.count >= maxErrors {
                    return finish(nil, truncated: true)
                }
                skipping = true // the offending token is looked at again: it may be the synchronizing token
                continue
            }
            pending = nil
            if step == .accept {
                let root = machine.top
                if !errors.isEmpty {
                    return finish(root)
                }
                var result = ParseResult(.accept, root)
                result.tree = recover ? root : nil
                return result
            }
        }
    }

    /// Flags of the synchronizing terminals, or nil when recovery is off. Unknown names throw.
    private func resolveSyncTokens(_ options: ParserOptions) throws -> [Bool]? {
        if options.syncTokens.isEmpty {
            return nil
        }
        var flags = [Bool](repeating: false, count: grammar.symbols.count)
        for name in options.syncTokens {
            var index = -1
            for i in 0..<grammar.symbols.count where grammar.kindOf(i) == .terminal && grammar.nameOf(i) == name {
                index = i
                break
            }
            if index < 0 {
                throw ParserArgumentError(message: "unknown synchronizing token: \(name)")
            }
            flags[index] = true
        }
        return flags
    }
}
