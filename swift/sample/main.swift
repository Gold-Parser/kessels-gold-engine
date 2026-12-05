// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// Runs the documented sample cases; output must equal docs/expected_output.txt.
import GoldEngine
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

let grammar = createSumGrammar()
let parser = Parser(grammar)

func out(_ text: String) {
    print(text, terminator: "")
}

func span(_ t: Token) -> String {
    "\(t.line):\(t.column)-\(t.endLine):\(t.endColumn) @\(t.offset)..\(t.endOffset)"
}

func lexLine(_ status: LexStatus, _ t: Token) -> String {
    let data = t.dataText.map { " '\($0)'" } ?? ""
    return "\(pascalName(status)) \(grammar.nameOf(t.symbol))\(data) \(span(t))"
}

func isEof(_ lexer: Lexer, _ t: Token) -> Bool {
    lexer.status == .ok && grammar.kindOf(t.symbol) == .eof
}

func lexWhole(_ input: String) -> [String] {
    let lexer = Lexer(grammar, Utf16Text.fromString(input))
    var lines: [String] = []
    while true {
        let t = lexer.next()!
        lines.append(lexLine(lexer.status, t))
        if isEof(lexer, t) { return lines }
    }
}

func drain(_ lexer: Lexer, _ lines: inout [String]) {
    while true {
        let t = lexer.next()
        if lexer.status == .needMore { return }
        lines.append(lexLine(lexer.status, t!))
        if isEof(lexer, t!) { return }
    }
}

func lexChunked(_ input: String, _ size: Int) throws -> [String] {
    let units = Array(input.utf16)
    let lexer = Lexer.streaming(FlatTables(grammar))
    var lines: [String] = []
    var start = 0
    while start < units.count {
        try lexer.feed(units: Array(units[start..<min(start + size, units.count)]))
        drain(lexer, &lines)
        start += size
    }
    lexer.finish()
    drain(lexer, &lines)
    return lines
}

func dumpSpans(_ sb: inout String, _ t: Token, _ depth: Int) {
    sb += String(repeating: "  ", count: depth) + grammar.nameOf(t.symbol)
    if !t.isReduction {
        sb += " '\(t.dataText ?? "")'"
    }
    sb += " \(span(t))\n"
    for child in t.children {
        dumpSpans(&sb, child, depth + 1)
    }
}

func dump(_ sb: inout String, _ token: Token, _ depth: Int) {
    sb += String(repeating: "  ", count: depth) + grammar.nameOf(token.symbol)
    if token.isReduction {
        sb += " [rule \(token.reductionRule): \(grammar.rules[token.reductionRule].description)]"
    } else {
        sb += " '\(token.dataText ?? "")'"
    }
    sb += " @\(token.line):\(token.column)\n"
    for child in token.children {
        dump(&sb, child, depth + 1)
    }
}

func parseTempFile(_ trim: ParserOptions) throws -> ParseResult {
    let path = "/tmp/kessels_gold_swift_sample_\(getpid()).txt"
    guard let file = fopen(path, "wb") else { fatalError("cannot create temp file") }
    let content = Array("40 +\r\n  2\r\n".utf8)
    fwrite(content, 1, content.count, file)
    fclose(file)
    defer { remove(path) }
    return try parser.parseFile(path, options: trim)
}

func run(_ title: String, _ parse: () throws -> ParseResult) rethrows {
    out("== \(title) ==\n")
    let result = try parse()
    var sb = "status: \(pascalName(result.status))\n"
    if result.status == .syntaxError {
        sb += "lalr state: \(result.lalrState)\n"
    }
    if result.isAccepted {
        if let token = result.token {
            dump(&sb, token, 0)
        } else {
            sb += "(no tokens)\n"
        }
    } else if let token = result.token {
        sb += "token: '\(token.dataText ?? "")' @\(token.line):\(token.column)\n"
    }
    sb += "\n"
    out(sb)
}

func treeCases(_ trim: ParserOptions) throws {
    let root = try parser.parseString("1 +\n 22 + 3", options: trim).token!
    func name(_ t: Token) -> String { Tree.symbolName(grammar, t) }
    out("== Q: tree utilities ==\n")
    out("sexp: \(Tree.toSexp(grammar, root))\n")
    out("pretty:\n\(Tree.toSexp(grammar, root, pretty: true))\n")
    out("text: \(Tree.text(root))\n")
    out("terminals: \(Tree.terminals(root).map { $0.dataText ?? "" }.joined(separator: " | "))\n")
    out("walk: \(Tree.walk(root).map(name).joined(separator: " "))\n")
    out("find_all Number: \(Tree.findAll(root) { name($0) == "Number" }.map { $0.dataText ?? "" }.joined(separator: " "))\n")
    out("find_first +: \(span(Tree.findFirst(root) { name($0) == "+" }!))\n")
    out("find_first Nope: \(Tree.findFirst(root) { name($0) == "Nope" } == nil ? "(none)" : "found")\n")
    out("child_named Expr: \(Tree.toSexp(grammar, Tree.childNamed(grammar, root, "Expr")!))\n")
    out("children_named +: \(Tree.childrenNamed(grammar, root, "+").count)\n")
    out("child_named Nope: \(Tree.childNamed(grammar, root, "Nope") == nil ? "(none)" : "found")\n")
    var events: [String] = []
    Tree.visit(root, enter: { events.append(">" + name($0)); return name($0) != "Expr" }, leave: { events.append("<" + name($0)) })
    out("visit (skip Expr children): \(events.joined(separator: " "))\n")
    out("quoting: \(Tree.atom("a \"b\"\\")) \(Tree.atom("")) \(Tree.atom("x;y")) \(Tree.atom("tab\there"))\n")
    let deep = try parser.parseString("1" + String(repeating: " + 1", count: 20_000), options: trim).token!
    out("deep: \(Tree.walk(deep).reduce(0) { n, _ in n + 1 }) tokens, \(Tree.terminals(deep).count) terminals, "
        + "sexp \(Tree.toSexp(grammar, deep).utf16.count) chars, text \(Tree.text(deep).utf16.count) chars\n\n")
}

func lexerCases(_ trim: ParserOptions) throws {
    let mixed = "40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4"
    out("== N: lexer-only token list with positions ==\n")
    out(lexWhole(mixed).joined(separator: "\n") + "\n\n")

    out("== O: chunked lexing equals whole-text lexing ==\n")
    let sources = [mixed, "1 $ 2", "1 + /* never closed", "7 // tail\r\n+ 8"]
    for (index, input) in sources.enumerated() {
        let whole = lexWhole(input)
        let length = input.utf16.count
        var same = true
        for size in 1...length {
            let chunked = try lexChunked(input, size)
            same = same && chunked == whole
        }
        out("input \(index + 1): \(whole.count) tokens, chunk sizes 1..\(length) \(same ? "identical" : "DIFFER")\n")
        for line in whole where !line.hasPrefix("Ok ") {
            out("  problem: \(line)\n")
        }
    }
    out("\n")

    out("== P: parse tree spans ==\n")
    var sb = ""
    dumpSpans(&sb, try parser.parseString("1 +\n 22 + 3", options: trim).token!, 0)
    out(sb + "\n")

    try treeCases(trim)
}

let noTrim = ParserOptions()
let trim = ParserOptions(trimReductions: true)
let source = "1 + 2 /* block */ + 3 // trailing\n"

do {
    try run("A: string, trim=off") { try parser.parseString(source, options: noTrim) }
    try run("B: string, trim=on") { try parser.parseString(source, options: trim) }
    try run("C: file with CRLF, trim=on") { try parseTempFile(trim) }
    try run("D: syntax error") { try parser.parseString("1 + + 2", options: noTrim) }
    try run("E: lexical error") { try parser.parseString("1 $ 2", options: noTrim) }
    try run("F: unterminated comment") { try parser.parseString("1 + /* never closed", options: noTrim) }
    try run("G: empty input") { try parser.parseString("", options: noTrim) }
    try run("H: unicode whitespace") { try parser.parseString("1\u{00A0}+\u{3000}2", options: noTrim) }
    try run("I: trace, trim=on") { try parser.parseString("1 + 2", options: ParserOptions(trimReductions: true, trace: ConsoleTrace())) }
    try run("J: syntax error at first token") { try parser.parseString("+ 1", options: noTrim) }
    try run("K: nested comments") { try parser.parseString("1 /* a /* b */ c */ + 2", options: trim) }
    try run("L: line comment at EOF") { try parser.parseString("1 + 2 // no newline", options: trim) }
    try run("M: lone CR and CRLF line breaks") { try parser.parseString("1\r+\r\n2", options: trim) }
    try lexerCases(trim)
} catch {
    print("error: \(error)")
    exit(1)
}
