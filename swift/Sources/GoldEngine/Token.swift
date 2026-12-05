// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/// Parser output node: a terminal (`reductionRule == -1`) or a reduction with children.
/// `line`/`column` are 1-based and mark the first unit. `offset`/`endOffset` are UTF-16 code-unit indexes from the
/// start of the input (end exclusive); `endLine`/`endColumn` is the position just after the last unit. A reduction
/// spans its first to its last child (an empty reduction sits at the lookahead).
public final class Token {
    public static let terminalRule = -1

    public let reductionRule: Int
    public internal(set) var children: [Token]

    /// Symbol index (a trimmed reduction changes it to the head of the rule that trimmed it).
    public internal(set) var symbol: Int

    /// Zero-copy view into the input text; nil for reductions and EOF.
    public let data: ArraySlice<UInt16>?

    public internal(set) var line: Int
    public internal(set) var column: Int

    /// UTF-16 code-unit index of the first unit.
    public internal(set) var offset: Int

    /// Line of the position just after the last unit.
    public internal(set) var endLine: Int

    /// Column of the position just after the last unit.
    public internal(set) var endColumn: Int

    /// UTF-16 code-unit index just after the last unit.
    public internal(set) var endOffset: Int

    /// A terminal; the end position defaults to the start.
    public init(terminal symbol: Int, data: ArraySlice<UInt16>?, line: Int, column: Int, offset: Int = 0,
                endLine: Int? = nil, endColumn: Int? = nil, endOffset: Int = 0) {
        self.reductionRule = Token.terminalRule
        self.children = []
        self.symbol = symbol
        self.data = data
        self.line = line
        self.column = column
        self.offset = offset
        self.endLine = endLine ?? line
        self.endColumn = endColumn ?? column
        self.endOffset = endOffset
    }

    /// A reduction that initially sits at the lookahead (an empty reduction keeps that position).
    init(reduction rule: Int, symbol: Int, line: Int, column: Int, offset: Int) {
        self.reductionRule = rule
        self.children = []
        self.symbol = symbol
        self.data = nil
        self.line = line
        self.column = column
        self.offset = offset
        self.endLine = line
        self.endColumn = column
        self.endOffset = offset
    }

    /// Frees a deep tree iteratively: the default recursive release of `children` would overflow the stack on
    /// trees that are hundreds of thousands of levels deep.
    deinit {
        guard !children.isEmpty else { return }
        var pending = children
        children = []
        while var node = pending.popLast() {
            if isKnownUniquelyReferenced(&node) && !node.children.isEmpty {
                pending.append(contentsOf: node.children)
                node.children = []
            }
        }
    }

    public var isReduction: Bool { reductionRule >= 0 }

    /// The data as a `String` (a lone surrogate becomes U+FFFD); nil when there is no data.
    public var dataText: String? {
        guard let data else { return nil }
        return String(decoding: data, as: UTF16.self)
    }
}
