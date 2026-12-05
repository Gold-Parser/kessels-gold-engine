// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/// Outcome of ``LalrMachine/feed(_:)``.
public enum LalrStep: Sendable { case shift, goto_, accept, syntaxError }

/// LALR(1) action-table walker with its parse stack (C: ParseToken, made iterative).
public final class LalrMachine {
    private struct Entry {
        let token: Token
        let stateBeforeShift: Int
    }

    private let tables: FlatTables
    private let grammar: Grammar
    private let trimReductions: Bool
    private let trace: ParseTrace?
    private var stack: [Entry] = []

    // Journal for exact error reporting: while one token is fed, every pop below the stack height that
    // existed when feed() started is remembered (low = lowest height reached).
    private var journal: [Int] = []
    private var startState: Int
    private var low = 0

    /// The current LALR state.
    public private(set) var state: Int

    public init(_ tables: FlatTables, _ grammar: Grammar, trimReductions: Bool, trace: ParseTrace?) {
        self.tables = tables
        self.grammar = grammar
        self.trimReductions = trimReductions
        self.trace = trace
        self.state = grammar.initialLalrState
        self.startState = grammar.initialLalrState
    }

    /// Number of entries on the parse stack.
    public var height: Int { stack.count }

    /// Token on top of the parse stack, or nil when the stack is empty.
    public var top: Token? { stack.last?.token }

    /// LALR state stack (bottom to top, ending with the current state) as it was when the last `feed` started, i.e.
    /// before that token triggered any reductions.
    public func errorStack() -> [Int] {
        var states: [Int] = []
        for i in 0..<low {
            states.append(stack[i].stateBeforeShift)
        }
        for state in journal.reversed() {
            states.append(state)
        }
        states.append(startState)
        return states
    }

    /// Dry run: would terminal `symbol` be accepted from this state stack? Works on a copy of `states` (bottom to top);
    /// only states are needed, no tokens.
    public static func accepts(_ grammar: Grammar, _ states: [Int], _ symbol: Int) -> Bool {
        var stack = states
        for _ in 0..<10_000 { // guards against cyclic (malformed) tables
            guard let action = grammar.lalrStates[stack[stack.count - 1]].findAction(symbol) else { return false }
            if action.kind != .reduce {
                return true // shift or accept
            }
            let rule = grammar.rules[action.target]
            let count = rule.symbols.count
            if stack.count <= count {
                return false
            }
            stack.removeLast(count)
            guard let go = grammar.lalrStates[stack[stack.count - 1]].findAction(rule.head),
                  go.kind == .shift || go.kind == .goto else { return false }
            stack.append(go.target)
        }
        return false
    }

    /// Dry run: would the terminal `symbol` be accepted if the stack were cut to `cut` entries? Reductions are followed
    /// on a virtual stack; nothing is changed.
    public func acceptsAt(_ cut: Int, _ symbol: Int) -> Bool {
        let now = stack.count
        func stateAt(_ i: Int) -> Int { i < now ? stack[i].stateBeforeShift : state }
        var baseHeight = cut
        var extra: [Int] = []
        for _ in 0..<10_000 { // guards against cyclic (malformed) tables
            let topState = extra.last ?? stateAt(baseHeight)
            let cell = tables.lalrCell(topState, symbol)
            if cell == 0 {
                return false
            }
            if (cell & 7) != ActionKind.reduce.rawValue {
                return true // shift or accept
            }
            let rule = grammar.rules[cell >> 3]
            var pops = rule.symbols.count
            while pops > 0 && !extra.isEmpty {
                extra.removeLast()
                pops -= 1
            }
            if pops > baseHeight {
                return false
            }
            baseHeight -= pops
            let go = tables.lalrCell(extra.last ?? stateAt(baseHeight), rule.head)
            let goKind = go & 7
            if go == 0 || (goKind != ActionKind.shift.rawValue && goKind != ActionKind.goto.rawValue) {
                return false
            }
            extra.append(go >> 3)
        }
        return false
    }

    /// Pops the parse stack down to `cut` entries (the discarded tokens are dropped).
    public func truncate(_ cut: Int) {
        if cut < stack.count {
            state = stack[cut].stateBeforeShift
            stack.removeSubrange(cut...)
        }
    }

    /// Remembers the state of the entry about to be popped when it lies below the lowest height so far.
    private func journalPop() {
        if stack.count <= low {
            low = stack.count - 1
            journal.append(stack[stack.count - 1].stateBeforeShift)
        }
    }

    public func feed(_ input: Token) -> LalrStep {
        startState = state
        low = stack.count
        journal.removeAll(keepingCapacity: true)
        while true {
            let cell = tables.lalrCell(state, input.symbol)
            if cell == 0 {
                trace?.write("LALR Syntax error: symbol \(input.symbol) not found in LALR table \(state).")
                return .syntaxError
            }

            let target = cell >> 3
            switch ActionKind(rawValue: cell & 7) {
            case .accept:
                trace?.write("LALR Accept: Target=\(target)")
                return .accept
            case .shift:
                return advance(input, target, shift: true)
            case .goto:
                return advance(input, target, shift: false)
            case .reduce:
                if !reduce(input, target) {
                    return .syntaxError
                }
            case nil:
                return .syntaxError
            }
        }
    }

    private func advance(_ token: Token, _ target: Int, shift: Bool) -> LalrStep {
        let previous = state
        state = target
        trace?.write("\(shift ? "LALR Shift" : "LALR Goto"): Lalr=\(state)")
        stack.append(Entry(token: token, stateBeforeShift: previous))
        return shift ? .shift : .goto_
    }

    /// Applies the goto for a non-terminal token; false when the tables have no such action.
    private func stepNonTerminal(_ token: Token) -> Bool {
        let cell = tables.lalrCell(state, token.symbol)
        let kind = cell & 7
        if cell == 0 || (kind != ActionKind.goto.rawValue && kind != ActionKind.shift.rawValue) {
            return false
        }
        _ = advance(token, cell >> 3, shift: kind == ActionKind.shift.rawValue)
        return true
    }

    private func reduce(_ input: Token, _ ruleIndex: Int) -> Bool {
        let rule = grammar.rules[ruleIndex]
        trace?.write("LALR Reduce: Lalr=\(state) TargetRule=\(describe(rule.head)) ==> \(rule.description)")
        let symbols = rule.symbols

        if trimReductions && symbols.count == 1 && grammar.kindOf(symbols[0]) == .nonTerminal {
            trace?.write("LALR TrimReduction.")
            if stack.isEmpty {
                return false
            }
            journalPop()
            let top = stack.removeLast()
            state = top.stateBeforeShift
            top.token.symbol = rule.head
            return stepNonTerminal(top.token)
        }

        let count = symbols.count
        if stack.count < count {
            return false
        }
        let reduction = Token(reduction: ruleIndex, symbol: rule.head, line: input.line, column: input.column,
                              offset: input.offset)
        var children: [Token] = []
        children.reserveCapacity(count)
        var i = count
        while i > 0 {
            journalPop()
            let popped = stack.removeLast()
            tracePop(popped, symbols[i - 1])
            children.append(popped.token)
            state = popped.stateBeforeShift
            if i == count {
                reduction.endLine = popped.token.endLine
                reduction.endColumn = popped.token.endColumn
                reduction.endOffset = popped.token.endOffset
            }
            reduction.line = popped.token.line
            reduction.column = popped.token.column
            reduction.offset = popped.token.offset
            i -= 1
        }
        children.reverse()
        reduction.children = children
        trace?.write("Calling Lalr 1: Lalr=\(state) Symbol=\(describe(rule.head))")
        if !stepNonTerminal(reduction) {
            return false
        }
        trace?.write("Calling Lalr 2: Lalr=\(state) Symbol=\(describe(input.symbol))")
        return true
    }

    private func tracePop(_ popped: Entry, _ ruleSymbol: Int) {
        guard let trace else { return }
        let value = popped.token.dataText.map { " Value='\($0)'" } ?? ""
        trace.write("  + Symbol=\(describe(popped.token.symbol)) RuleSymbol=\(describe(ruleSymbol))\(value) Lalr=\(popped.stateBeforeShift)")
    }

    private func describe(_ symbol: Int) -> String { "\(grammar.nameOf(symbol))[\(symbol)]" }
}
