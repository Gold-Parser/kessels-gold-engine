// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
module gold.engine.result;

import gold.engine.enums;
import gold.engine.token;

/// Sink for the engine's debug messages; one finished line (no newline) per call.
interface IParseTrace
{
    void write(string line);
}

/// Writes trace lines to standard output.
final class ConsoleTrace : IParseTrace
{
    void write(string line)
    {
        import std.stdio : stdout;

        stdout.write(line, "\n");
    }
}

/// Thrown for an unusable argument, e.g. an unknown synchronizing token name.
class ArgumentException : Exception
{
    this(string message, string file = __FILE__, size_t line = __LINE__)
    {
        super(message, file, line);
    }
}

/// Per-parse options. `trace` may be null (tracing off). `syncTokens` are names of terminals to resynchronize on after a
/// syntax error (error recovery, e.g. ";" and "}"); empty = stop at the first error. `maxErrors` stops a recovering
/// parse after that many errors. An unknown name (or a nonterminal) makes `Parser.parse` throw `ArgumentException`.
struct ParserOptions
{
    bool trimReductions = false;
    IParseTrace trace = null;
    string[] syncTokens = null;
    int maxErrors = 100;
}

/// Result of a parse. `token` is the root on success, the offending token on error (may be null).
/// `lalrStack` (syntax errors only) is the LALR state stack, bottom to top, before the failing token caused any
/// reduction; see `exactExpectedSymbols`.
/// With error recovery (`ParserOptions.syncTokens`) `errors` lists every error found, in input order, each as a
/// ParseResult of its own (so `formatError` works on it); status/token/lalrState/lalrStack then describe the first
/// error. `tree` is the parse tree when the input was parsed to the end (also after recovered errors), otherwise
/// null; `truncated` is true when parsing stopped because `maxErrors` was reached.
struct ParseResult
{
    ParseStatus status;
    Token token;
    int lalrState = -1;
    /// Never null-checked: empty unless the status is syntaxError.
    int[] lalrStack;
    /// Every error found with error recovery; empty without recovery.
    ParseResult[] errors;
    /// The parse tree, also after recovered errors; null when the parse could not run to the end (or without recovery).
    Token tree;
    /// Parsing stopped because `maxErrors` was reached.
    bool truncated;

    bool isAccepted() const @property
    {
        return status == ParseStatus.accept;
    }
}
