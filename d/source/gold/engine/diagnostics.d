// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).
// Added on top of the engine port; the layout is identical in every language port.
module gold.engine.diagnostics;

import std.algorithm.comparison : max, min;
import std.algorithm.sorting : sort;
import std.array : Appender, appender, join;
import std.conv : to;
import std.format : format;
import std.typecons : Nullable, nullable;

import gold.engine.diagnostic;
import gold.engine.enums;
import gold.engine.grammar;
import gold.engine.lalr;
import gold.engine.result;
import gold.engine.text;
import gold.engine.token;

private enum maxFoundUnits = 40;
private enum maxListed = 6;
private enum maxSuggestUnits = 64;

/// Terminals the LALR state accepts, ascending by index with EOF last.
int[] expectedSymbols(const Grammar grammar, int lalrState)
{
    if (lalrState < 0 || lalrState >= grammar.lalrStates.length)
    {
        return [];
    }

    int[] terminals;
    int[] eof;
    foreach (ref action; grammar.lalrStates[lalrState].actions)
    {
        if (action.kind == ActionKind.goto_)
        {
            continue;
        }

        auto kind = grammar.kindOf(action.entry);
        if (kind == SymbolKind.terminal)
        {
            insertSorted(terminals, action.entry);
        }
        else if (kind == SymbolKind.eof)
        {
            insertSorted(eof, action.entry);
        }
    }
    return terminals ~ eof;
}

private void insertSorted(ref int[] set, int value)
{
    size_t i = 0;
    while (i < set.length && set[i] < value)
    {
        i++;
    }
    if (i < set.length && set[i] == value)
    {
        return;
    }
    set = set[0 .. i] ~ value ~ set[i .. $];
}

/// Terminals that really are acceptable next, ascending by index with EOF last. Each terminal is dry-run on a copy
/// of the state stack as it was before the failing token triggered its reductions, so LALR lookahead merging cannot
/// add or hide entries.
int[] exactExpectedSymbols(const Grammar grammar, const(int)[] lalrStack)
{
    if (lalrStack.length == 0)
    {
        return [];
    }
    foreach (s; lalrStack)
    {
        if (s < 0 || s >= grammar.lalrStates.length)
        {
            return [];
        }
    }

    int[] terminals;
    int[] eof;
    foreach (symbol; 0 .. cast(int) grammar.symbols.length)
    {
        auto kind = grammar.kindOf(symbol);
        if (kind == SymbolKind.terminal)
        {
            terminals ~= symbol;
        }
        else if (kind == SymbolKind.eof)
        {
            eof ~= symbol;
        }
    }

    int[] result;
    foreach (symbol; terminals ~ eof)
    {
        if (LalrMachine.accepts(grammar, lalrStack, symbol))
        {
            result ~= symbol;
        }
    }
    return result;
}

/// All errors of a parse with error recovery (`ParserOptions.syncTokens`): one `formatError` block per error,
/// separated by blank lines, then "N error(s) found" (plus a note when `maxErrors` stopped the parse). Without
/// recovered errors this is `formatError` of the result, so it is safe to call on any result. Null when accepted.
string formatErrors(const Grammar grammar, ParseResult result, Utf16Text text, string sourceName = "<input>")
{
    if (result.errors.length == 0)
    {
        return formatError(grammar, result, text, sourceName);
    }
    size_t count = result.errors.length;
    string[] blocks;
    foreach (error; result.errors)
    {
        blocks ~= formatError(grammar, error, text, sourceName);
    }
    string summary = format("%d %s found", count, count == 1 ? "error" : "errors");
    if (result.truncated)
    {
        summary ~= format(" (stopped after %d: too many errors)", count);
    }
    return blocks.join("\n\n") ~ "\n\n" ~ summary;
}

/// ASCII lower case, so that every language port compares the same way.
private int fold(int unit)
{
    return unit >= 65 && unit <= 90 ? unit + 32 : unit;
}

/// ASCII letters, digits and _, not starting with a digit.
private bool wordLike(const(int)[] units)
{
    if (units.length == 0 || (units[0] >= 48 && units[0] <= 57))
    {
        return false;
    }
    foreach (u; units)
    {
        bool ok = (u >= 65 && u <= 90) || (u >= 97 && u <= 122) || (u >= 48 && u <= 57) || u == 95;
        if (!ok)
        {
            return false;
        }
    }
    return true;
}

private int[] unitsOf(const(wchar)[] text)
{
    auto units = new int[text.length];
    foreach (i, c; text)
    {
        units[i] = c;
    }
    return units;
}

/// The UTF-16 units of a UTF-8 name.
private int[] unitsOfName(string name)
{
    import std.utf : toUTF16;

    return unitsOf(name.toUTF16);
}

/// Optimal-string-alignment (Damerau-Levenshtein) distance of two unit sequences, ASCII case-insensitive:
/// insertions, deletions, substitutions and swaps of two neighbouring units each cost 1.
int editDistance(const(int)[] left, const(int)[] right)
{
    auto a = new int[left.length];
    auto b = new int[right.length];
    foreach (i, u; left)
    {
        a[i] = fold(u);
    }
    foreach (i, u; right)
    {
        b[i] = fold(u);
    }

    auto previous2 = new int[b.length + 1];
    auto previous = new int[b.length + 1];
    foreach (j; 0 .. b.length + 1)
    {
        previous[j] = cast(int) j;
    }
    foreach (i; 1 .. a.length + 1)
    {
        auto row = new int[b.length + 1];
        row[0] = cast(int) i;
        foreach (j; 1 .. b.length + 1)
        {
            int cost = a[i - 1] == b[j - 1] ? 0 : 1;
            row[j] = min(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + cost);
            if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1])
            {
                row[j] = min(row[j], previous2[j - 2] + 1);
            }
        }

        previous2 = previous;
        previous = row;
    }
    return previous[b.length];
}

/// Does the grammar's DFA read exactly `units` as one token of `symbol`? True for a keyword spelled as its
/// terminal's name, false for a class such as Number whose name is not text it matches.
bool lexesAs(const Grammar grammar, int symbol, const(int)[] units)
{
    int state = grammar.initialDfaState;
    foreach (unit; units)
    {
        const edge = grammar.dfaStates[state].findEdge(cast(wchar) unit);
        if (edge is null)
        {
            return false;
        }
        state = edge.targetState;
    }
    return grammar.dfaStates[state].acceptSymbol == symbol;
}

/// The expected keyword closest to a misspelled word, or an empty Nullable. Candidates are the expected terminals
/// whose name is a word that the grammar's own DFA reads back as that terminal (so `then`, not `Number`); the found
/// text must be a word of 2 to 64 units that is not itself a keyword spelled correctly. The distance must not
/// exceed max(1, max(found length, candidate length) / 3); the nearest wins, the first in index order on a tie.
Nullable!Hint didYouMean(const Grammar grammar, int foundSymbol, const(wchar)[] found, const(int)[] expected)
{
    Nullable!Hint none;
    int[] word = unitsOf(found);
    if (word.length < 2 || word.length > maxSuggestUnits || !wordLike(word))
    {
        return none;
    }

    if (unitsOfName(grammar.nameOf(foundSymbol)) == word)
    {
        return none; // a keyword spelled correctly, just in the wrong place
    }

    int bestDistance = -1;
    string bestName = null;
    foreach (symbol; expected)
    {
        if (grammar.kindOf(symbol) != SymbolKind.terminal || symbol == foundSymbol)
        {
            continue;
        }

        string name = grammar.nameOf(symbol);
        int[] candidate = unitsOfName(name);
        if (candidate.length < 2 || !wordLike(candidate) || !lexesAs(grammar, symbol, candidate))
        {
            continue;
        }

        int distance = editDistance(word, candidate);
        if ((distance == 0 && candidate == word) || distance > max(1, cast(int)(max(word.length, candidate.length) / 3)))
        {
            continue;
        }

        if (bestName is null || distance < bestDistance)
        {
            bestDistance = distance;
            bestName = name;
        }
    }

    if (bestName is null)
    {
        return none;
    }
    return Nullable!Hint(Hint("did-you-mean", "did you mean `" ~ bestName ~ "`?", bestName));
}

/// Data step of `formatError`: a `Diagnostic` for a failed parse; the Nullable is empty when it was accepted.
Nullable!Diagnostic diagnose(const Grammar grammar, ParseResult result, string sourceName = "<input>")
{
    Nullable!Diagnostic none;
    if (result.status == ParseStatus.accept)
    {
        return none;
    }

    Diagnostic d;
    d.severity = "error";
    d.source = sourceName;
    if (result.status == ParseStatus.memoryError)
    {
        d.code = "memory-error";
        d.message = "out of memory";
        return nullable(d);
    }

    Token token = result.token;
    bool hasData = token !is null && token.hasData;
    wstring data = hasData ? token.data : null;
    string shown = hasData ? quote(data) : null;
    string message;
    string label;
    string code;
    string[] expectedNames;
    Hint[] hints;
    final switch (result.status)
    {
        case ParseStatus.syntaxError:
            string found = hasData ? shown : "end of input";
            int[] expected = result.lalrStack.length > 0
                ? exactExpectedSymbols(grammar, result.lalrStack)
                : expectedSymbols(grammar, result.lalrState);
            string[] names;
            foreach (s; expected)
            {
                names ~= symbolDescription(grammar, s);
                expectedNames ~= grammar.nameOf(s);
            }
            if (token !is null && hasData)
            {
                auto hint = didYouMean(grammar, token.symbol, data, expected);
                if (!hint.isNull)
                {
                    hints = [hint.get];
                }
            }

            message = names.length == 0 ? "unexpected " ~ found : "expected " ~ listNames(names) ~ ", found " ~ found;
            label = names.length == 1 ? "expected " ~ names[0] ~ " here" : hasData ? "unexpected token" : "unexpected end of input";
            code = "syntax-error";
            break;
        case ParseStatus.lexicalError:
            message = "unexpected character " ~ (hasData ? shown : "end of input");
            label = "not recognised";
            code = "lexical-error";
            break;
        case ParseStatus.tokenError:
            message = "invalid token " ~ (hasData ? shown : "end of input");
            label = "invalid token";
            code = "tokenizer-error";
            break;
        case ParseStatus.commentError:
            message = "unterminated comment";
            label = "comment starts here";
            code = "comment-error";
            break;
        case ParseStatus.accept:
        case ParseStatus.memoryError:
            assert(0);
    }

    d.code = code;
    d.message = message;
    d.expected = expectedNames;
    if (token is null)
    {
        return nullable(d);
    }

    d.label = label;
    d.range = SourceRange(Position(token.offset, token.line, token.column),
        Position(token.endOffset, token.endLine, token.endColumn));
    Found found;
    found.symbol = grammar.nameOf(token.symbol);
    if (hasData)
    {
        found.text = wellFormed(data);
    }
    d.found = found;
    d.hints = hints;
    return nullable(d);
}

/// Every error of a parse: the recovered errors in input order, or the single error, or an empty list.
Diagnostic[] diagnoseAll(const Grammar grammar, ParseResult result, string sourceName = "<input>")
{
    ParseResult[] results = result.errors.length > 0 ? result.errors : [result];
    Diagnostic[] all;
    foreach (r; results)
    {
        auto d = diagnose(grammar, r, sourceName);
        if (!d.isNull)
        {
            all ~= d.get;
        }
    }
    return all;
}

/// Render step: the compiler-style message of a diagnostic; `text` is the parsed input.
string renderText(const Diagnostic diagnostic, Utf16Text text)
{
    string head = diagnostic.severity ~ ": " ~ diagnostic.message;
    if (diagnostic.range.isNull)
    {
        return head;
    }

    auto where = diagnostic.range.get;
    string[] lines = [head];
    lines ~= snippet(text.span, where.start.line, where.start.column, where.end.offset - where.start.offset,
        diagnostic.label.isNull ? "" : diagnostic.label.get, diagnostic.source);
    string pad = spaces(where.start.line.to!string.length);
    foreach (hint; diagnostic.hints)
    {
        lines ~= pad ~ " = help: " ~ hint.message;
    }
    return lines.join("\n");
}

/// Multi-line message for a failed parse, null when it was accepted: `renderText(diagnose(...))`.
string formatError(const Grammar grammar, ParseResult result, Utf16Text text, string sourceName = "<input>")
{
    auto diagnostic = diagnose(grammar, result, sourceName);
    return diagnostic.isNull ? null : renderText(diagnostic.get, text);
}

private string spaces(size_t count)
{
    return replicate(' ', count);
}

private string replicate(char c, size_t count)
{
    auto s = new char[count];
    s[] = c;
    return cast(string) s.idup;
}

/// The units as a string, a lone surrogate replaced by U+FFFD.
private string wellFormed(const(wchar)[] data)
{
    return utf8Lossy(data);
}

// ---- JSON and LSP: one writer, so the output is byte-identical in every language ----

private struct JValue
{
    enum Kind { null_, number, text, object, array }

    Kind kind = Kind.null_;
    int number;
    string str;
    string[] keys;
    JValue[] items;

    static JValue nul() { return JValue.init; }

    static JValue num(int value)
    {
        JValue v;
        v.kind = Kind.number;
        v.number = value;
        return v;
    }

    static JValue text(string value)
    {
        JValue v;
        v.kind = Kind.text;
        v.str = value;
        return v;
    }

    static JValue maybeText(Nullable!string value)
    {
        return value.isNull ? nul() : text(value.get);
    }

    static JValue obj()
    {
        JValue v;
        v.kind = Kind.object;
        return v;
    }

    static JValue arr(JValue[] items)
    {
        JValue v;
        v.kind = Kind.array;
        v.items = items;
        return v;
    }

    JValue add(string key, JValue value)
    {
        keys ~= key;
        items ~= value;
        return this;
    }
}

private void escape(ref Appender!string output, string text)
{
    output ~= '"';
    foreach (char c; text)
    {
        switch (c)
        {
            case '"': output ~= "\\\""; break;
            case '\\': output ~= "\\\\"; break;
            case '\b': output ~= "\\b"; break;
            case '\t': output ~= "\\t"; break;
            case '\n': output ~= "\\n"; break;
            case '\f': output ~= "\\f"; break;
            case '\r': output ~= "\\r"; break;
            default:
                if (c < 0x20)
                {
                    output ~= format("\\u%04x", cast(int) c);
                }
                else
                {
                    output ~= c;
                }
                break;
        }
    }
    output ~= '"';
}

private void dump(ref Appender!string output, const JValue value, bool pretty, int level)
{
    final switch (value.kind)
    {
        case JValue.Kind.null_: output ~= "null"; return;
        case JValue.Kind.number: output ~= value.number.to!string; return;
        case JValue.Kind.text: escape(output, value.str); return;
        case JValue.Kind.object:
        case JValue.Kind.array:
            break;
    }

    bool isObject = value.kind == JValue.Kind.object;
    output ~= isObject ? '{' : '[';
    if (value.items.length == 0)
    {
        output ~= isObject ? '}' : ']';
        return;
    }

    foreach (i, item; value.items)
    {
        if (i > 0)
        {
            output ~= ',';
        }
        if (pretty)
        {
            output ~= '\n';
            output ~= spaces(2 * (level + 1));
        }
        if (isObject)
        {
            escape(output, value.keys[i]);
            output ~= pretty ? ": " : ":";
        }
        dump(output, item, pretty, level + 1);
    }

    if (pretty)
    {
        output ~= '\n';
        output ~= spaces(2 * level);
    }
    output ~= isObject ? '}' : ']';
}

private string dumpValue(const JValue value, bool pretty)
{
    auto output = appender!string;
    dump(output, value, pretty, 0);
    return output[];
}

private JValue positionObject(Position p)
{
    return JValue.obj.add("offset", JValue.num(p.offset)).add("line", JValue.num(p.line)).add("column", JValue.num(p.column));
}

private JValue foundObject(const Nullable!Found f)
{
    if (f.isNull)
    {
        return JValue.nul;
    }
    return JValue.obj.add("symbol", JValue.text(f.get.symbol)).add("text", JValue.maybeText(f.get.text));
}

private JValue stringList(const string[] names)
{
    JValue[] items;
    foreach (n; names)
    {
        items ~= JValue.text(n);
    }
    return JValue.arr(items);
}

private JValue hintsList(const Diagnostic d)
{
    JValue[] items;
    foreach (h; d.hints)
    {
        items ~= JValue.obj.add("kind", JValue.text(h.kind)).add("message", JValue.text(h.message))
            .add("replacement", JValue.text(h.replacement));
    }
    return JValue.arr(items);
}

private JValue jsonObject(const Diagnostic d)
{
    JValue range = JValue.nul;
    if (!d.range.isNull)
    {
        range = JValue.obj.add("start", positionObject(d.range.get.start)).add("end", positionObject(d.range.get.end));
    }
    return JValue.obj.add("severity", JValue.text(d.severity)).add("code", JValue.text(d.code))
        .add("message", JValue.text(d.message)).add("label", JValue.maybeText(d.label))
        .add("source", JValue.text(d.source)).add("range", range).add("found", foundObject(d.found))
        .add("expected", stringList(d.expected)).add("hints", hintsList(d));
}

private JValue lspObject(const Diagnostic d, string tool)
{
    JValue start = JValue.obj.add("line", JValue.num(0)).add("character", JValue.num(0));
    JValue end = JValue.obj.add("line", JValue.num(0)).add("character", JValue.num(0));
    if (!d.range.isNull)
    {
        auto r = d.range.get;
        start = JValue.obj.add("line", JValue.num(r.start.line - 1)).add("character", JValue.num(r.start.column - 1));
        end = JValue.obj.add("line", JValue.num(r.end.line - 1)).add("character", JValue.num(r.end.column - 1));
    }

    return JValue.obj.add("range", JValue.obj.add("start", start).add("end", end)).add("severity", JValue.num(1))
        .add("code", JValue.text(d.code)).add("source", JValue.text(tool)).add("message", JValue.text(d.message))
        .add("data", JValue.obj.add("file", JValue.text(d.source)).add("label", JValue.maybeText(d.label))
            .add("found", foundObject(d.found)).add("expected", stringList(d.expected)).add("hints", hintsList(d)));
}

/// One diagnostic as a JSON object: severity code message label source range found expected hints.
string renderJson(const Diagnostic diagnostic, bool pretty = false)
{
    return dumpValue(jsonObject(diagnostic), pretty);
}

/// A JSON array of `renderJson` objects (`[]` for none).
string renderJsonList(const Diagnostic[] diagnostics, bool pretty = false)
{
    JValue[] items;
    foreach (d; diagnostics)
    {
        items ~= jsonObject(d);
    }
    return dumpValue(JValue.arr(items), pretty);
}

/// One diagnostic as a Language Server Protocol Diagnostic object (0-based range, severity 1 = Error).
string renderLsp(const Diagnostic diagnostic, bool pretty = false, string tool = "kessels-gold")
{
    return dumpValue(lspObject(diagnostic, tool), pretty);
}

/// The `diagnostics` array of textDocument/publishDiagnostics.
string renderLspList(const Diagnostic[] diagnostics, bool pretty = false, string tool = "kessels-gold")
{
    JValue[] items;
    foreach (d; diagnostics)
    {
        items ~= lspObject(d, tool);
    }
    return dumpValue(JValue.arr(items), pretty);
}

private string symbolDescription(const Grammar grammar, int symbol)
{
    return grammar.kindOf(symbol) == SymbolKind.eof ? "end of input" : "`" ~ grammar.nameOf(symbol) ~ "`";
}

private string listNames(string[] names)
{
    if (names.length == 1)
    {
        return names[0];
    }

    if (names.length <= maxListed)
    {
        return names[0 .. $ - 1].join(", ") ~ " or " ~ names[$ - 1];
    }

    return "one of " ~ names[0 .. maxListed].join(", ") ~ format(" or %d more", names.length - maxListed);
}

private string quote(const(wchar)[] data)
{
    auto body_ = appender!string;
    foreach (i; 0 .. min(data.length, maxFoundUnits))
    {
        wchar unit = data[i];
        if (unit >= 32 && unit <= 126)
        {
            body_ ~= cast(char) unit;
        }
        else
        {
            body_ ~= format("[%04X]", cast(int) unit);
        }
    }
    return "`" ~ body_[] ~ (data.length > maxFoundUnits ? "..." : "") ~ "`";
}

/// [start, end) of the 1-based line; the end excludes the line break.
private void lineBounds(const(wchar)[] units, int line, out size_t start, out size_t end)
{
    start = 0;
    int current = 1;
    for (size_t index = 0; current < line && index < units.length; index++)
    {
        wchar unit = units[index];
        if (unit == '\n' || (unit == '\r' && index + 1 < units.length && units[index + 1] != '\n'))
        {
            current++;
            start = index + 1;
        }
    }

    end = start;
    while (end < units.length && units[end] != '\n' && units[end] != '\r')
    {
        end++;
    }
}

private bool isHighSurrogate(wchar c) { return c >= 0xD800 && c <= 0xDBFF; }

private bool isLowSurrogate(wchar c) { return c >= 0xDC00 && c <= 0xDFFF; }

private int unitWidth(const(wchar)[] units, size_t index, size_t start)
{
    wchar unit = units[index];
    if (unit == '\t')
    {
        return 4;
    }
    return isLowSurrogate(unit) && index > start && isHighSurrogate(units[index - 1]) ? 0 : 1;
}

private string display(const(wchar)[] units, size_t start, size_t end)
{
    auto shown = new wchar[](0);
    foreach (i; start .. end)
    {
        wchar unit = units[i];
        if (unit == '\t')
        {
            shown ~= "    "w;
        }
        else
        {
            shown ~= (unit < 32 || unit == 127) ? '?' : unit;
        }
    }
    return utf8Lossy(shown);
}

private string numbered(int number, size_t gutter, string row)
{
    string digits = number.to!string;
    return spaces(gutter > digits.length ? gutter - digits.length : 0) ~ digits ~ " |" ~ (row.length == 0 ? "" : " " ~ row);
}

private string[] snippet(const(wchar)[] units, int line, int column, int length, string label, string sourceName)
{
    size_t start, end;
    lineBounds(units, line, start, end);
    size_t first = max(start, min(start + column - 1, end));
    size_t last = max(first, min(first + length, end));
    size_t offset = 0;
    foreach (i; start .. first)
    {
        offset += unitWidth(units, i, start);
    }

    size_t span = 0;
    foreach (i; first .. last)
    {
        span += unitWidth(units, i, start);
    }

    span = max(cast(size_t) 1, span);
    size_t gutter = line.to!string.length;
    string pad = spaces(gutter);

    string[] lines = [
        pad ~ "--> " ~ sourceName ~ ":" ~ line.to!string ~ ":" ~ column.to!string,
        pad ~ " |",
    ];
    if (line > 1)
    {
        size_t previousStart, previousEnd;
        lineBounds(units, line - 1, previousStart, previousEnd);
        lines ~= numbered(line - 1, gutter, display(units, previousStart, previousEnd));
    }

    lines ~= numbered(line, gutter, display(units, start, end));
    lines ~= pad ~ " | " ~ spaces(offset) ~ replicate('^', span) ~ " " ~ label;
    return lines;
}
