// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/// Grammar.SymbolArray[] item.
public struct Symbol: Sendable {
    public let kind: SymbolKind
    public let name: String

    public init(_ kind: SymbolKind, _ name: String) {
        self.kind = kind
        self.name = name
    }
}

/// Grammar.DfaArray[].Edges[] item.
public struct DfaEdge: Sendable {
    public let targetState: Int
    public let characterSet: CharSet

    public init(_ targetState: Int, _ characterSet: CharSet) {
        self.targetState = targetState
        self.characterSet = characterSet
    }
}

/// Grammar.DfaArray[] item. `acceptSymbol` is -1 when the state is not accepting.
public struct DfaState: Sendable {
    public let acceptSymbol: Int
    public let edges: [DfaEdge]

    public init(_ acceptSymbol: Int, _ edges: [DfaEdge]) {
        self.acceptSymbol = acceptSymbol
        self.edges = edges
    }

    public var isAccepting: Bool { acceptSymbol >= 0 }

    /// First edge whose character set contains `unit`, or nil.
    public func findEdge(_ unit: UInt16) -> DfaEdge? {
        for edge in edges where edge.characterSet.contains(unit) {
            return edge
        }
        return nil
    }
}

/// Grammar.RuleArray[] item.
public struct Rule: Sendable {
    public let head: Int
    public let symbols: [Int]
    public let description: String

    public init(_ head: Int, _ symbols: [Int], _ description: String) {
        self.head = head
        self.symbols = symbols
        self.description = description
    }
}

/// Grammar.LalrArray[].Actions[] item.
public struct LalrAction: Sendable {
    public let entry: Int
    public let kind: ActionKind
    public let target: Int

    public init(_ entry: Int, _ kind: ActionKind, _ target: Int) {
        self.entry = entry
        self.kind = kind
        self.target = target
    }
}

/// Grammar.LalrArray[] item.
public struct LalrState: Sendable {
    public let actions: [LalrAction]

    public init(_ actions: [LalrAction]) {
        self.actions = actions
    }

    /// First action registered for `symbol`, or nil.
    public func findAction(_ symbol: Int) -> LalrAction? {
        for action in actions where action.entry == symbol {
            return action
        }
        return nil
    }
}

/// Immutable GOLD grammar tables. `caseSensitive` is kept for parity but unused, as in C.
public final class Grammar: Sendable {
    /// Symbol index 0 is EOF by GOLD convention.
    public static let eofSymbol = 0

    /// Symbol index 1 is Error by GOLD convention.
    public static let errorSymbol = 1

    public let caseSensitive: Bool
    public let initialSymbol: Int
    public let initialDfaState: Int
    public let initialLalrState: Int
    public let symbols: [Symbol]
    public let rules: [Rule]
    public let dfaStates: [DfaState]
    public let lalrStates: [LalrState]

    public init(_ caseSensitive: Bool, _ initialSymbol: Int, _ initialDfaState: Int, _ initialLalrState: Int,
                _ symbols: [Symbol], _ rules: [Rule], _ dfaStates: [DfaState], _ lalrStates: [LalrState]) {
        self.caseSensitive = caseSensitive
        self.initialSymbol = initialSymbol
        self.initialDfaState = initialDfaState
        self.initialLalrState = initialLalrState
        self.symbols = symbols
        self.rules = rules
        self.dfaStates = dfaStates
        self.lalrStates = lalrStates
    }

    public func kindOf(_ symbol: Int) -> SymbolKind { symbols[symbol].kind }

    public func nameOf(_ symbol: Int) -> String { symbols[symbol].name }
}
