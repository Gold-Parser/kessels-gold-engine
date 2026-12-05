// Benchmark: tokenizer-only and full parse of a large Calc input. Usage: bench FILE [rounds]
import GoldEngine
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

func now() -> Double {
    var ts = timespec()
    clock_gettime(CLOCK_MONOTONIC, &ts)
    return Double(ts.tv_sec) + Double(ts.tv_nsec) / 1e9
}

func fixed(_ value: Double, _ digits: Int) -> String {
    var scale = 1.0
    for _ in 0..<digits { scale *= 10 }
    let whole = Int((value * scale).rounded())
    var fraction = String(whole % Int(scale))
    fraction = String(repeating: "0", count: digits - fraction.count) + fraction
    return "\(whole / Int(scale)).\(fraction)"
}

let args = CommandLine.arguments
let rounds = args.count > 2 ? Int(args[2])! : 5
let text = try! Utf16Text.fromFile(args[1])
let grammar = CalcGrammar.create()
let mb = Double(text.length) / 1e6
let parser = Parser(grammar)
var bestLex = 1e9
var bestParse = 1e9
var tokens = 0
for _ in 0..<rounds {
    var start = now()
    let tokenizer = DfaTokenizer(TOKENIZER_ARG, text)
    var count = 0
    while tokenizer.nextToken()!.symbol != 0 {
        count += 1
    }
    tokens = count
    bestLex = min(bestLex, now() - start)

    start = now()
    let result = try! parser.parse(text, options: ParserOptions(trimReductions: true))
    if result.status != .accept {
        fatalError("parse failed")
    }
    bestParse = min(bestParse, now() - start)
}
print("input \(fixed(mb, 1)) MB, \(tokens) tokens | tokenize \(fixed(bestLex, 3)) s "
    + "(\(Int((mb / bestLex).rounded())) MB/s) | parse \(fixed(bestParse, 3)) s (\(Int((mb / bestParse).rounded())) MB/s)")
