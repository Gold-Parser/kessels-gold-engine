// Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (run by run_test.sh).
// The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
import GoldEngine

let grammar = StmtsGrammar.create()
let sync = [";", "}"]
let cases: [(String, [String], Int)] = [
    ("1 + 2; 3 * 4;", sync, 100),
    ("1 + ; 2 * 3;", sync, 100),
    ("1 2; 3 + ; 4 * ; 5;", sync, 100),
    ("{ 1 + ; 2; } 3;", sync, 100),
    ("1 + 2; $ 3; 4 @ 5;", sync, 100),
    ("(1 +; 2; 3;", sync, 100),
    ("4; (1 + ; 5;", sync, 100),
    ("1 + 2", sync, 100),
    ("1; 2 + 3", sync, 100),
    ("1 +\n;\n2 * ;\n3;", sync, 100),
    ("1 2; 3 + ; 4 * ; 5;", sync, 2),
    ("1 + ; 2;", [], 100),
]
let parser = Parser(grammar)
var number = 0
for (source, syncTokens, limit) in cases {
    number += 1
    let options = ParserOptions(trimReductions: true, syncTokens: syncTokens, maxErrors: limit)
    let text = Utf16Text.fromString(source)
    let result = try! parser.parse(text, options: options)
    let label = limit != 100 ? "max_errors=2" : syncTokens.isEmpty ? "no recovery" : "sync ; }"
    print("== \(number): \(source.split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\\n"))  [\(label)] ==")
    print("status: \(pascalName(result.status))")
    print("errors: \(result.errors.count)")
    print("truncated: \(result.truncated ? "true" : "false")")
    print("tree: \(result.tree.map { Tree.toSexp(grammar, $0) } ?? "(none)")")
    if let message = Diagnostics.formatErrors(grammar, result, text, "input.txt") {
        print("diagnostics:\n\(message)")
        let errors = Diagnostics.diagnoseAll(grammar, result, "input.txt")
        print("json:\n\(Diagnostics.renderJsonList(errors))")
        print("lsp:\n\(Diagnostics.renderLspList(errors))")
    }
    print("")
}
do {
    _ = try parser.parse(Utf16Text.fromString("1;"), options: ParserOptions(syncTokens: ["nope"]))
    print("unknown sync token: accepted (wrong)")
} catch is ParserArgumentError {
    print("unknown sync token: rejected")
} catch {
    print("unknown sync token: wrong error")
}

// "did you mean": the Kw grammar has keywords next to an identifier class (see tools/pgt/make_kw_grammar.py)
let kw = KwGrammar.create()
let hintCases = [
    "if x thne y = 1;",
    "while x dp y = 1;",
    "if x THEN y = 1;",
    "if x thn y = 1;",
    "if x thenn y = 1;",
    "if x qqqq y = 1;",
    "if x then;",
    "print 1",
    "while x d y = 1;",
    "pritn 1;",
    "print if;",
    "if x then y = 1; while (x dooo",
]
number = 0
for source in hintCases {
    number += 1
    let text = Utf16Text.fromString(source)
    let result = try! Parser(kw).parse(text, options: ParserOptions(trimReductions: true))
    let diagnostic = Diagnostics.diagnose(kw, result, "input.txt")!
    print("== hint \(number): \(source) ==")
    print(Diagnostics.renderText(diagnostic, text))
    print("json:\n\(Diagnostics.renderJson(diagnostic))")
    print("lsp:\n\(Diagnostics.renderLsp(diagnostic))\n")
}
