// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/// Longest-match DFA scanner (C: RetrieveToken / ReadString) that also tracks line and column.
public final class DfaTokenizer {
    private let tables: FlatTables
    private let text: Utf16Text
    private let base: Int
    private var position = 0
    private var complete: Bool

    public private(set) var line: Int
    public private(set) var column: Int

    /// Compiles the flat tables itself; prefer the other initializer when scanning many texts.
    public convenience init(_ grammar: Grammar, _ text: Utf16Text) {
        self.init(FlatTables(grammar), text)
    }

    /// Continues a chunked input: `line`, `column` and `offset` give the position of the first unit of `text`. With
    /// `complete` false more input may follow, so a token touching the end of the text is not decided yet and
    /// ``nextToken()`` returns nil.
    public init(_ tables: FlatTables, _ text: Utf16Text, line: Int = 1, column: Int = 1, offset: Int = 0,
                complete: Bool = true) {
        self.tables = tables
        self.text = text
        self.line = line
        self.column = column
        self.base = offset
        self.complete = complete
    }

    /// Absolute index (UTF-16 units) of the next unit to read.
    public var offset: Int { base + position }

    /// True once no more input follows.
    public var isComplete: Bool { complete }

    /// Declares that no more input follows (see the initializer).
    public func setComplete() { complete = true }

    /// The units that have not been consumed yet (a zero-copy view).
    public var remaining: ArraySlice<UInt16> { text.slice(position, text.length - position) }

    /// Scans the next terminal. EOF has symbol 0 and no data; unknown input yields a 1-unit Error token.
    /// Returns nil when a chunked input must grow before the token can be decided.
    public func nextToken() -> Token? {
        let startLine = line
        let startColumn = column
        let units = text.units
        let length = units.count
        if position >= length {
            return complete
                ? Token(terminal: Grammar.eofSymbol, data: nil, line: startLine, column: startColumn, offset: offset,
                        endLine: startLine, endColumn: startColumn, endOffset: offset)
                : nil
        }

        var dfa = tables.initialDfaState
        var scanned = 0
        var acceptDfa = -1
        var acceptLength = 0
        while position + scanned < length {
            if tables.dfaAccept(dfa) >= 0 {
                acceptDfa = dfa
                acceptLength = scanned
            }
            let next = tables.dfaNext(dfa, units[position + scanned])
            if next < 0 {
                break
            }
            dfa = next
            scanned += 1
        }

        if !complete && position + scanned >= length {
            return nil // the match might still grow
        }
        if tables.dfaAccept(dfa) >= 0 {
            return read(tables.dfaAccept(dfa), scanned, startLine, startColumn)
        }
        if acceptDfa >= 0 {
            return read(tables.dfaAccept(acceptDfa), acceptLength, startLine, startColumn)
        }
        return read(Grammar.errorSymbol, 1, startLine, startColumn)
    }

    /// Skips the rest of the current line including its terminator (after a line-comment symbol). Returns false when a
    /// chunked input ended before the line break (or right after a CR that might be followed by an LF); the units seen so
    /// far are consumed and the call is repeated after more input arrived.
    public func skipLineComment() -> Bool {
        let units = text.units
        let length = units.count
        while position < length && units[position] != 13 && units[position] != 10 {
            position += 1
        }
        if !complete && (position >= length || (units[position] == 13 && position + 1 >= length)) {
            return false
        }
        if position < length && units[position] == 13 {
            position += 1
        }
        if position < length && units[position] == 10 {
            position += 1
        }
        line += 1
        column = 1
        return true
    }

    private func read(_ symbol: Int, _ count: Int, _ startLine: Int, _ startColumn: Int) -> Token {
        let units = text.units
        let length = units.count
        let start = position
        for _ in 0..<count {
            let unit = units[position]
            if unit == 13 && position + 1 < length && units[position + 1] != 10 {
                line += 1
                column = 0
            }
            if unit == 10 {
                line += 1
                column = 0
            }
            position += 1
            column += 1
        }
        return Token(terminal: symbol, data: text.slice(start, count), line: startLine, column: startColumn,
                     offset: base + start, endLine: line, endColumn: column, endOffset: base + position)
    }
}
