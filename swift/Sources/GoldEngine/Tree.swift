// Tree utilities: walking, visiting, searching, text extraction and S-expressions.
//
// An add-on: nothing in the engine core uses it. Every function is iterative, so very deep trees (long
// left-recursive chains) are safe. Identical in design in every language port; see docs/TREE.md.

/// Static helpers over parse trees.
public enum Tree {
    /// Every token of the tree, parents before children, children in order (pre-order).
    public static func walk(_ root: Token) -> AnySequence<Token> {
        AnySequence<Token> {
            var stack = [root]
            return AnyIterator<Token> {
                guard let token = stack.popLast() else { return nil }
                for child in token.children.reversed() {
                    stack.append(child)
                }
                return token
            }
        }
    }

    /// Depth-first visit with callbacks. `enter` runs before the children; returning false skips them (`leave` still
    /// runs). `leave` runs after the children. Either may be nil.
    public static func visit(_ root: Token, enter: ((Token) -> Bool)? = nil, leave: ((Token) -> Void)? = nil) {
        var stack: [(Token, Bool)] = [(root, false)]
        while let (token, leaving) = stack.popLast() {
            if leaving {
                leave?(token)
                continue
            }
            let descend = enter?(token) ?? true
            stack.append((token, true))
            if descend {
                for child in token.children.reversed() {
                    stack.append((child, false))
                }
            }
        }
    }

    /// The terminals of the tree in source order.
    public static func terminals(_ root: Token) -> [Token] {
        walk(root).filter { !$0.isReduction }
    }

    /// The texts of all terminals concatenated (no separators).
    public static func text(_ root: Token) -> String {
        var result = ""
        for token in terminals(root) {
            result += token.dataText ?? ""
        }
        return result
    }

    /// Name of the token's symbol (for a reduction: the rule's nonterminal).
    public static func symbolName(_ grammar: Grammar, _ token: Token) -> String {
        grammar.nameOf(token.symbol)
    }

    /// All tokens (pre-order) for which the predicate is true.
    public static func findAll(_ root: Token, _ predicate: (Token) -> Bool) -> [Token] {
        walk(root).filter(predicate)
    }

    /// The first token (pre-order) for which the predicate is true, else nil.
    public static func findFirst(_ root: Token, _ predicate: (Token) -> Bool) -> Token? {
        for token in walk(root) where predicate(token) {
            return token
        }
        return nil
    }

    /// The direct children whose symbol is called `name`.
    public static func childrenNamed(_ grammar: Grammar, _ token: Token, _ name: String) -> [Token] {
        token.children.filter { symbolName(grammar, $0) == name }
    }

    /// The first direct child whose symbol is called `name`, else nil.
    public static func childNamed(_ grammar: Grammar, _ token: Token, _ name: String) -> Token? {
        token.children.first { symbolName(grammar, $0) == name }
    }

    private struct Frame {
        let token: Token
        let indent: Int
        let block: Bool
        var next = 0
    }

    /// The tree as an S-expression. A reduction is `(Name child ...)` with spaces in the name written as `_`; a
    /// terminal is its text. Text is written bare when it is non-empty and made of the characters `!`..`~` except
    /// `( ) " ; \`; otherwise it is double-quoted with `\"`, `\\`, `\n`, `\r` and `\t` escapes.
    /// `pretty` puts every child of a reduction that has a reduction child on its own line, indented two spaces per
    /// level; a reduction whose children are all terminals stays on one line.
    public static func toSexp(_ grammar: Grammar, _ root: Token, pretty: Bool = false) -> String {
        var sb = ""
        var stack: [Frame] = []

        func spaces(_ count: Int) -> String { String(repeating: " ", count: count) }

        func open(_ token: Token, _ indent: Int, _ newline: Bool) {
            let block = pretty && token.children.contains { $0.isReduction }
            if newline {
                sb += "\n" + spaces(indent * 2)
            }
            sb += "("
            sb += atom(symbolName(grammar, token).replacingSpaces())
            stack.append(Frame(token: token, indent: indent, block: block))
        }

        if root.isReduction {
            open(root, 0, false)
        } else {
            sb += atom(root.dataText ?? "")
        }
        while !stack.isEmpty {
            let index = stack.count - 1
            let frame = stack[index]
            if frame.next >= frame.token.children.count {
                sb += ")"
                stack.removeLast()
                continue
            }
            stack[index].next += 1
            let child = frame.token.children[frame.next]
            if child.isReduction {
                if !frame.block {
                    sb += " "
                }
                open(child, frame.indent + 1, frame.block)
            } else if frame.block {
                sb += "\n" + spaces((frame.indent + 1) * 2) + atom(child.dataText ?? "")
            } else {
                sb += " " + atom(child.dataText ?? "")
            }
        }
        return sb
    }

    /// `value` as an S-expression atom: bare when safe, otherwise quoted and escaped.
    public static func atom(_ value: String) -> String {
        var bare = !value.isEmpty
        for c in value.utf16 {
            // ( ) " ; \
            if c < 33 || c > 126 || c == 40 || c == 41 || c == 34 || c == 59 || c == 92 {
                bare = false
                break
            }
        }
        if bare {
            return value
        }
        var out = "\""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\\": out += "\\\\"
            case "\"": out += "\\\""
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out + "\""
    }
}

private extension String {
    func replacingSpaces() -> String {
        String(map { $0 == " " ? "_" : $0 })
    }
}
