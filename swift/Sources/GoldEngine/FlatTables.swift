// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/// Cache-friendly copy of the DFA and LALR tables, compiled once from a ``Grammar`` (see docs/PERFORMANCE.md).
/// The public Grammar types stay the source of truth; lookups give exactly the same answers as scanning them.
public final class FlatTables {
    /// Code units below this value use the per-state lookup row; others scan the edges.
    private static let asciiLimit = 256

    /// Dense LALR tables are used up to this many (state x symbol) cells; bigger grammars scan the action lists.
    private static let maxDenseLalrCells = 4_000_000

    /// The grammar these tables were compiled from.
    public let grammar: Grammar
    private let dfaAscii: [Int32]
    private let dfaAcceptTable: [Int32]
    private let symbolCount: Int
    private let lalrDense: [Int32]?

    public init(_ grammar: Grammar) {
        self.grammar = grammar
        let limit = FlatTables.asciiLimit
        let dfaCount = grammar.dfaStates.count
        var ascii = [Int32](repeating: -1, count: dfaCount * limit)
        var accept = [Int32](repeating: -1, count: dfaCount)
        for state in 0..<dfaCount {
            accept[state] = Int32(grammar.dfaStates[state].acceptSymbol)
            for edge in grammar.dfaStates[state].edges {
                // first matching edge wins, like the scan
                for unit in 0..<limit {
                    let cell = state * limit + unit
                    if ascii[cell] < 0 && edge.characterSet.contains(UInt16(unit)) {
                        ascii[cell] = Int32(edge.targetState)
                    }
                }
            }
        }
        dfaAscii = ascii
        dfaAcceptTable = accept

        symbolCount = grammar.symbols.count
        let lalrCount = grammar.lalrStates.count
        if lalrCount * symbolCount <= FlatTables.maxDenseLalrCells {
            var dense = [Int32](repeating: 0, count: lalrCount * symbolCount)
            for state in 0..<lalrCount {
                for action in grammar.lalrStates[state].actions {
                    let cell = state * symbolCount + action.entry
                    if dense[cell] == 0 {
                        dense[cell] = FlatTables.encode(action) // first action wins
                    }
                }
            }
            lalrDense = dense
        } else {
            lalrDense = nil
        }
    }

    public var initialDfaState: Int { grammar.initialDfaState }

    /// Next DFA state for a code unit, or -1.
    @inline(__always)
    public func dfaNext(_ state: Int, _ unit: UInt16) -> Int {
        if unit < 256 {
            return Int(dfaAscii[state * 256 + Int(unit)])
        }
        return grammar.dfaStates[state].findEdge(unit)?.targetState ?? -1
    }

    /// Accepting symbol of a DFA state, or -1.
    @inline(__always)
    public func dfaAccept(_ state: Int) -> Int { Int(dfaAcceptTable[state]) }

    /// First action of `state` for `symbol` as `(target << 3) | kind`, or 0 when there is none (same answer as scanning
    /// `LalrState.actions` in order).
    @inline(__always)
    public func lalrCell(_ state: Int, _ symbol: Int) -> Int {
        if let dense = lalrDense {
            return Int(dense[state * symbolCount + symbol])
        }
        guard let action = grammar.lalrStates[state].findAction(symbol) else { return 0 }
        return Int(FlatTables.encode(action))
    }

    private static func encode(_ action: LalrAction) -> Int32 {
        Int32((action.target << 3) | action.kind.rawValue)
    }
}
