// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).
// Added on top of the engine port; the layout is identical in every language port.

private let maxFoundUnits = 40
private let maxListed = 6
private let maxSuggestUnits = 64

/// Compiler-style messages, structured diagnostics and their renderers.
public enum Diagnostics {
    /// Terminals the LALR state accepts, ascending by index with EOF last.
    public static func expectedSymbols(_ grammar: Grammar, _ lalrState: Int) -> [Int] {
        if lalrState < 0 || lalrState >= grammar.lalrStates.count {
            return []
        }
        var terminals = Set<Int>()
        var eof = Set<Int>()
        for action in grammar.lalrStates[lalrState].actions where action.kind != .goto {
            switch grammar.kindOf(action.entry) {
            case .terminal: terminals.insert(action.entry)
            case .eof: eof.insert(action.entry)
            default: break
            }
        }
        return terminals.sorted() + eof.sorted()
    }

    /// Terminals that really are acceptable next, ascending by index with EOF last. Each terminal is dry-run on a copy of
    /// the state stack as it was before the failing token triggered its reductions, so LALR lookahead merging cannot add
    /// or hide entries.
    public static func exactExpectedSymbols(_ grammar: Grammar, _ lalrStack: [Int]) -> [Int] {
        if lalrStack.isEmpty || lalrStack.contains(where: { $0 < 0 || $0 >= grammar.lalrStates.count }) {
            return []
        }
        var terminals: [Int] = []
        var eof: [Int] = []
        for symbol in 0..<grammar.symbols.count {
            switch grammar.kindOf(symbol) {
            case .terminal: terminals.append(symbol)
            case .eof: eof.append(symbol)
            default: break
            }
        }
        return (terminals + eof).filter { LalrMachine.accepts(grammar, lalrStack, $0) }
    }

    /// All errors of a parse with error recovery (`ParserOptions.syncTokens`): one `formatError` block per error,
    /// separated by blank lines, then "N error(s) found" (plus a note when `maxErrors` stopped the parse). Without
    /// recovered errors this is `formatError` of the result, so it is safe to call on any result. Nil when accepted.
    public static func formatErrors(_ grammar: Grammar, _ result: ParseResult, _ text: Utf16Text,
                                    _ sourceName: String = "<input>") -> String? {
        if result.errors.isEmpty {
            return formatError(grammar, result, text, sourceName)
        }
        let count = result.errors.count
        let blocks = result.errors.map { formatError(grammar, $0, text, sourceName) ?? "" }.joined(separator: "\n\n")
        var summary = "\(count) \(count == 1 ? "error" : "errors") found"
        if result.truncated {
            summary += " (stopped after \(count): too many errors)"
        }
        return blocks + "\n\n" + summary
    }

    /// ASCII lower case, so that every language port compares the same way.
    private static func fold(_ unit: UInt16) -> UInt16 { unit >= 65 && unit <= 90 ? unit + 32 : unit }

    /// ASCII letters, digits and _, not starting with a digit.
    private static func wordLike(_ units: [UInt16]) -> Bool {
        guard let first = units.first, !(first >= 48 && first <= 57) else { return false }
        return units.allSatisfy { ($0 >= 65 && $0 <= 90) || ($0 >= 97 && $0 <= 122) || ($0 >= 48 && $0 <= 57) || $0 == 95 }
    }

    /// Optimal-string-alignment (Damerau-Levenshtein) distance of two unit sequences, ASCII case-insensitive:
    /// insertions, deletions, substitutions and swaps of two neighbouring units each cost 1.
    public static func editDistance(_ left: [UInt16], _ right: [UInt16]) -> Int {
        let a = left.map(fold)
        let b = right.map(fold)
        var previous2 = [Int](repeating: 0, count: b.count + 1)
        var previous = Array(0...b.count)
        if a.isEmpty { return b.count }
        for i in 1...a.count {
            var row = [Int](repeating: 0, count: b.count + 1)
            row[0] = i
            if !b.isEmpty {
                for j in 1...b.count {
                    let cost = a[i - 1] == b[j - 1] ? 0 : 1
                    row[j] = min(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + cost)
                    if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                        row[j] = min(row[j], previous2[j - 2] + 1)
                    }
                }
            }
            previous2 = previous
            previous = row
        }
        return previous[b.count]
    }

    /// Does the grammar's DFA read exactly `units` as one token of `symbol`? True for a keyword spelled as its
    /// terminal's name, false for a class such as Number whose name is not text it matches.
    public static func lexesAs(_ grammar: Grammar, _ symbol: Int, _ units: [UInt16]) -> Bool {
        var state = grammar.initialDfaState
        for unit in units {
            guard let edge = grammar.dfaStates[state].findEdge(unit) else { return false }
            state = edge.targetState
        }
        return grammar.dfaStates[state].acceptSymbol == symbol
    }

    /// The expected keyword closest to a misspelled word, or nil. Candidates are the expected terminals whose name is a
    /// word that the grammar's own DFA reads back as that terminal (so `then`, not `Number`); the found text must be a
    /// word of 2 to 64 units that is not itself a keyword spelled correctly. The distance must not exceed
    /// max(1, max(found length, candidate length) / 3); the nearest wins, the first in index order on a tie.
    public static func didYouMean(_ grammar: Grammar, _ foundSymbol: Int, _ found: [UInt16], _ expected: [Int]) -> Hint? {
        if found.count < 2 || found.count > maxSuggestUnits || !wordLike(found) {
            return nil
        }
        if Array(grammar.nameOf(foundSymbol).utf16) == found {
            return nil // a keyword spelled correctly, just in the wrong place
        }

        var bestDistance = -1
        var bestName: String?
        for symbol in expected {
            if grammar.kindOf(symbol) != .terminal || symbol == foundSymbol {
                continue
            }
            let name = grammar.nameOf(symbol)
            let candidate = Array(name.utf16)
            if candidate.count < 2 || !wordLike(candidate) || !lexesAs(grammar, symbol, candidate) {
                continue
            }
            let distance = editDistance(found, candidate)
            if (distance == 0 && candidate == found) || distance > max(1, max(found.count, candidate.count) / 3) {
                continue
            }
            if bestName == nil || distance < bestDistance {
                bestDistance = distance
                bestName = name
            }
        }
        guard let bestName else { return nil }
        return Hint(kind: "did-you-mean", message: "did you mean `\(bestName)`?", replacement: bestName)
    }

    /// Data step of `formatError`: a `Diagnostic` for a failed parse, nil when it was accepted.
    public static func diagnose(_ grammar: Grammar, _ result: ParseResult, _ sourceName: String = "<input>") -> Diagnostic? {
        if result.status == .accept {
            return nil
        }
        if result.status == .memoryError {
            return Diagnostic(severity: "error", code: "memory-error", message: "out of memory", label: nil,
                              source: sourceName, range: nil, found: nil, expected: [], hints: [])
        }

        let token = result.token
        let data = token?.data.map { Array($0) }
        let shown = data.map(quote)
        let message: String
        let label: String
        let code: String
        var expectedNames: [String] = []
        var hints: [Hint] = []
        switch result.status {
        case .syntaxError:
            let found = shown ?? "end of input"
            let expected = result.lalrStack.isEmpty
                ? expectedSymbols(grammar, result.lalrState)
                : exactExpectedSymbols(grammar, result.lalrStack)
            let names = expected.map { symbolDescription(grammar, $0) }
            expectedNames = expected.map { grammar.nameOf($0) }
            if let token, let data, let hint = didYouMean(grammar, token.symbol, data, expected) {
                hints = [hint]
            }
            message = names.isEmpty ? "unexpected \(found)" : "expected \(list(names)), found \(found)"
            label = names.count == 1 ? "expected \(names[0]) here" : (shown != nil ? "unexpected token" : "unexpected end of input")
            code = "syntax-error"
        case .lexicalError:
            message = "unexpected character \(shown ?? "end of input")"
            label = "not recognised"
            code = "lexical-error"
        case .tokenError:
            message = "invalid token \(shown ?? "end of input")"
            label = "invalid token"
            code = "tokenizer-error"
        default:
            message = "unterminated comment"
            label = "comment starts here"
            code = "comment-error"
        }

        guard let token else {
            return Diagnostic(severity: "error", code: code, message: message, label: nil, source: sourceName,
                              range: nil, found: nil, expected: expectedNames, hints: [])
        }
        let range = SourceRange(start: Position(offset: token.offset, line: token.line, column: token.column),
                                end: Position(offset: token.endOffset, line: token.endLine, column: token.endColumn))
        return Diagnostic(severity: "error", code: code, message: message, label: label, source: sourceName,
                          range: range,
                          found: Found(symbol: grammar.nameOf(token.symbol), text: data.map { String(decoding: $0, as: UTF16.self) }),
                          expected: expectedNames, hints: hints)
    }

    /// Every error of a parse: the recovered errors in input order, or the single error, or an empty list.
    public static func diagnoseAll(_ grammar: Grammar, _ result: ParseResult, _ sourceName: String = "<input>") -> [Diagnostic] {
        let results = result.errors.isEmpty ? [result] : result.errors
        return results.compactMap { diagnose(grammar, $0, sourceName) }
    }

    /// Render step: the compiler-style message of a diagnostic; `text` is the parsed input.
    public static func renderText(_ diagnostic: Diagnostic, _ text: Utf16Text) -> String {
        let head = "\(diagnostic.severity): \(diagnostic.message)"
        guard let range = diagnostic.range else { return head }
        var lines = [head]
        lines += snippet(text.units, range.start.line, range.start.column, range.end.offset - range.start.offset,
                         diagnostic.label ?? "", diagnostic.source)
        let pad = String(repeating: " ", count: String(range.start.line).count)
        for hint in diagnostic.hints {
            lines.append("\(pad) = help: \(hint.message)")
        }
        return lines.joined(separator: "\n")
    }

    /// Multi-line message for a failed parse, nil when it was accepted: `renderText(diagnose(...))`.
    public static func formatError(_ grammar: Grammar, _ result: ParseResult, _ text: Utf16Text,
                                   _ sourceName: String = "<input>") -> String? {
        guard let diagnostic = diagnose(grammar, result, sourceName) else { return nil }
        return renderText(diagnostic, text)
    }

    // ---- JSON and LSP: one writer, so the output is byte-identical in every language ----

    private indirect enum JSON {
        case null
        case number(Int)
        case string(String)
        case object([(String, JSON)])
        case array([JSON])

        static func text(_ value: String?) -> JSON { value.map { .string($0) } ?? .null }
    }

    private static func escape(_ out: inout String, _ text: String) {
        out += "\""
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x22: out += "\\\""
            case 0x5C: out += "\\\\"
            case 8: out += "\\b"
            case 9: out += "\\t"
            case 10: out += "\\n"
            case 12: out += "\\f"
            case 13: out += "\\r"
            case 0..<0x20:
                let hex = String(scalar.value, radix: 16)
                out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
            default: out.unicodeScalars.append(scalar)
            }
        }
        out += "\""
    }

    private static func dump(_ out: inout String, _ value: JSON, _ pretty: Bool, _ level: Int) {
        switch value {
        case .null:
            out += "null"
        case .number(let number):
            out += String(number)
        case .string(let text):
            escape(&out, text)
        case .object(let entries):
            dumpContainer(&out, "{", "}", entries.count, pretty, level) { out, index in
                escape(&out, entries[index].0)
                out += pretty ? ": " : ":"
                dump(&out, entries[index].1, pretty, level + 1)
            }
        case .array(let items):
            dumpContainer(&out, "[", "]", items.count, pretty, level) { out, index in
                dump(&out, items[index], pretty, level + 1)
            }
        }
    }

    private static func dumpContainer(_ out: inout String, _ open: String, _ close: String, _ count: Int, _ pretty: Bool,
                                      _ level: Int, _ item: (inout String, Int) -> Void) {
        out += open
        if count == 0 {
            out += close
            return
        }
        for index in 0..<count {
            if index > 0 {
                out += ","
            }
            if pretty {
                out += "\n" + String(repeating: " ", count: 2 * (level + 1))
            }
            item(&out, index)
        }
        if pretty {
            out += "\n" + String(repeating: " ", count: 2 * level)
        }
        out += close
    }

    private static func dumpValue(_ value: JSON, _ pretty: Bool) -> String {
        var out = ""
        dump(&out, value, pretty, 0)
        return out
    }

    private static func positionObject(_ p: Position) -> JSON {
        .object([("offset", .number(p.offset)), ("line", .number(p.line)), ("column", .number(p.column))])
    }

    private static func foundObject(_ f: Found?) -> JSON {
        guard let f else { return .null }
        return .object([("symbol", .string(f.symbol)), ("text", .text(f.text))])
    }

    private static func hintsList(_ d: Diagnostic) -> JSON {
        .array(d.hints.map { .object([("kind", .string($0.kind)), ("message", .string($0.message)),
                                      ("replacement", .string($0.replacement))]) })
    }

    private static func jsonObject(_ d: Diagnostic) -> JSON {
        let range: JSON = d.range.map { .object([("start", positionObject($0.start)), ("end", positionObject($0.end))]) } ?? .null
        return .object([
            ("severity", .string(d.severity)), ("code", .string(d.code)), ("message", .string(d.message)),
            ("label", .text(d.label)), ("source", .string(d.source)), ("range", range), ("found", foundObject(d.found)),
            ("expected", .array(d.expected.map { .string($0) })), ("hints", hintsList(d)),
        ])
    }

    private static func lspObject(_ d: Diagnostic, _ tool: String) -> JSON {
        func point(_ line: Int, _ character: Int) -> JSON { .object([("line", .number(line)), ("character", .number(character))]) }
        var start = point(0, 0)
        var end = point(0, 0)
        if let r = d.range {
            start = point(r.start.line - 1, r.start.column - 1)
            end = point(r.end.line - 1, r.end.column - 1)
        }
        return .object([
            ("range", .object([("start", start), ("end", end)])),
            ("severity", .number(1)), ("code", .string(d.code)), ("source", .string(tool)), ("message", .string(d.message)),
            ("data", .object([
                ("file", .string(d.source)), ("label", .text(d.label)), ("found", foundObject(d.found)),
                ("expected", .array(d.expected.map { .string($0) })), ("hints", hintsList(d)),
            ])),
        ])
    }

    /// One diagnostic as a JSON object: severity code message label source range found expected hints.
    public static func renderJson(_ diagnostic: Diagnostic, pretty: Bool = false) -> String {
        dumpValue(jsonObject(diagnostic), pretty)
    }

    /// A JSON array of `renderJson` objects (`[]` for none).
    public static func renderJsonList(_ diagnostics: [Diagnostic], pretty: Bool = false) -> String {
        dumpValue(.array(diagnostics.map(jsonObject)), pretty)
    }

    /// One diagnostic as a Language Server Protocol Diagnostic object (0-based range, severity 1 = Error).
    public static func renderLsp(_ diagnostic: Diagnostic, pretty: Bool = false, tool: String = "kessels-gold") -> String {
        dumpValue(lspObject(diagnostic, tool), pretty)
    }

    /// The `diagnostics` array of textDocument/publishDiagnostics.
    public static func renderLspList(_ diagnostics: [Diagnostic], pretty: Bool = false, tool: String = "kessels-gold") -> String {
        dumpValue(.array(diagnostics.map { lspObject($0, tool) }), pretty)
    }

    private static func symbolDescription(_ grammar: Grammar, _ symbol: Int) -> String {
        grammar.kindOf(symbol) == .eof ? "end of input" : "`\(grammar.nameOf(symbol))`"
    }

    private static func list(_ names: [String]) -> String {
        if names.count == 1 {
            return names[0]
        }
        if names.count <= maxListed {
            return names.dropLast().joined(separator: ", ") + " or " + names[names.count - 1]
        }
        return "one of " + names.prefix(maxListed).joined(separator: ", ") + " or \(names.count - maxListed) more"
    }

    private static func hex4(_ unit: UInt16) -> String {
        let hex = String(unit, radix: 16, uppercase: true)
        return String(repeating: "0", count: max(0, 4 - hex.count)) + hex
    }

    private static func quote(_ data: [UInt16]) -> String {
        var body = ""
        for unit in data.prefix(maxFoundUnits) {
            if unit >= 32 && unit <= 126 {
                body.unicodeScalars.append(Unicode.Scalar(UInt8(unit)))
            } else {
                body += "[\(hex4(unit))]"
            }
        }
        return "`" + body + (data.count > maxFoundUnits ? "..." : "") + "`"
    }

    /// [start, end) of the 1-based line; the end excludes the line break.
    private static func lineBounds(_ units: [UInt16], _ line: Int) -> (Int, Int) {
        var start = 0
        var current = 1
        var index = 0
        while current < line && index < units.count {
            let unit = units[index]
            if unit == 10 || (unit == 13 && index + 1 < units.count && units[index + 1] != 10) {
                current += 1
                start = index + 1
            }
            index += 1
        }
        var end = start
        while end < units.count && units[end] != 10 && units[end] != 13 {
            end += 1
        }
        return (start, end)
    }

    private static func isHigh(_ u: UInt16) -> Bool { u >= 0xD800 && u <= 0xDBFF }
    private static func isLow(_ u: UInt16) -> Bool { u >= 0xDC00 && u <= 0xDFFF }

    private static func width(_ units: [UInt16], _ index: Int, _ start: Int) -> Int {
        let unit = units[index]
        if unit == 9 {
            return 4
        }
        return isLow(unit) && index > start && isHigh(units[index - 1]) ? 0 : 1
    }

    private static func display(_ units: [UInt16], _ start: Int, _ end: Int) -> String {
        var shown: [UInt16] = []
        for i in start..<end {
            let unit = units[i]
            if unit == 9 {
                shown += [32, 32, 32, 32]
            } else {
                shown.append(unit < 32 || unit == 127 ? 63 : unit)
            }
        }
        return String(decoding: shown, as: UTF16.self)
    }

    private static func numbered(_ number: Int, _ gutter: Int, _ row: String) -> String {
        let digits = String(number)
        return String(repeating: " ", count: max(0, gutter - digits.count)) + digits + " |" + (row.isEmpty ? "" : " " + row)
    }

    private static func snippet(_ units: [UInt16], _ line: Int, _ column: Int, _ length: Int, _ label: String,
                                _ sourceName: String) -> [String] {
        let (start, end) = lineBounds(units, line)
        let first = max(start, min(start + column - 1, end))
        let last = max(first, min(first + length, end))
        var offset = 0
        for i in start..<first {
            offset += width(units, i, start)
        }
        var span = 0
        for i in first..<last {
            span += width(units, i, start)
        }
        span = max(1, span)
        let gutter = String(line).count
        let pad = String(repeating: " ", count: gutter)

        var lines = ["\(pad)--> \(sourceName):\(line):\(column)", "\(pad) |"]
        if line > 1 {
            let (previousStart, previousEnd) = lineBounds(units, line - 1)
            lines.append(numbered(line - 1, gutter, display(units, previousStart, previousEnd)))
        }
        lines.append(numbered(line, gutter, display(units, start, end)))
        lines.append("\(pad) | " + String(repeating: " ", count: offset) + String(repeating: "^", count: span) + " " + label)
        return lines
    }
}
