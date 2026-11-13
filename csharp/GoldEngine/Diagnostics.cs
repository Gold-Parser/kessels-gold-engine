// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
using System.Globalization;
using System.Text;

namespace Kessels.Gold.Engine;

/// <summary>
/// Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).
/// Added on top of the engine port; the layout is identical in every language port.
/// </summary>
public static class Diagnostics
{
    private const char Cr = '\r';
    private const char Lf = '\n';
    private const char Tab = '\t';
    private const int MaxFoundUnits = 40;
    private const int MaxListed = 6;

    /// <summary>Terminals the LALR state accepts, ascending by index with EOF last.</summary>
    public static IReadOnlyList<int> ExpectedSymbols(Grammar grammar, int lalrState)
    {
        if (lalrState < 0 || lalrState >= grammar.LalrStates.Count)
        {
            return [];
        }

        var terminals = new SortedSet<int>();
        var eof = new SortedSet<int>();
        foreach (LalrAction action in grammar.LalrStates[lalrState].Actions)
        {
            if (action.Kind == ActionKind.Goto)
            {
                continue;
            }

            SymbolKind kind = grammar.KindOf(action.Entry);
            if (kind == SymbolKind.Terminal)
            {
                terminals.Add(action.Entry);
            }
            else if (kind == SymbolKind.Eof)
            {
                eof.Add(action.Entry);
            }
        }

        return [.. terminals, .. eof];
    }

    /// <summary>
    /// Terminals that really are acceptable next, ascending by index with EOF last. Each terminal is dry-run on a
    /// copy of the state stack as it was before the failing token triggered its reductions, so LALR lookahead
    /// merging cannot add or hide entries.
    /// </summary>
    public static IReadOnlyList<int> ExactExpectedSymbols(Grammar grammar, IReadOnlyList<int> lalrStack)
    {
        if (lalrStack.Count == 0 || lalrStack.Any(s => s < 0 || s >= grammar.LalrStates.Count))
        {
            return [];
        }

        var terminals = new List<int>();
        var eof = new List<int>();
        for (int symbol = 0; symbol < grammar.Symbols.Count; symbol++)
        {
            SymbolKind kind = grammar.KindOf(symbol);
            if (kind == SymbolKind.Terminal)
            {
                terminals.Add(symbol);
            }
            else if (kind == SymbolKind.Eof)
            {
                eof.Add(symbol);
            }
        }

        return [.. terminals.Concat(eof).Where(s => LalrMachine.Accepts(grammar, lalrStack, s))];
    }

    /// <summary>
    /// All errors of a parse with error recovery (<see cref="ParserOptions.SyncTokens"/>): one <see cref="FormatError"/>
    /// block per error, separated by blank lines, then "N error(s) found" (plus a note when MaxErrors stopped the
    /// parse). Without recovered errors this is FormatError of the result, so it is safe to call on any result.
    /// </summary>
    public static string? FormatErrors(Grammar grammar, ParseResult result, Utf16Text text, string sourceName = "<input>")
    {
        if (result.Errors.Count == 0)
        {
            return FormatError(grammar, result, text, sourceName);
        }
        int count = result.Errors.Count;
        string blocks = string.Join("\n\n", result.Errors.Select(e => FormatError(grammar, e, text, sourceName)));
        string summary = $"{count} {(count == 1 ? "error" : "errors")} found";
        if (result.Truncated)
        {
            summary += $" (stopped after {count}: too many errors)";
        }
        return blocks + "\n\n" + summary;
    }

    private const int MaxSuggestUnits = 64;

    /// <summary>ASCII lower case, so that every language port compares the same way.</summary>
    private static int Fold(int unit) => unit is >= 65 and <= 90 ? unit + 32 : unit;

    /// <summary>ASCII letters, digits and _, not starting with a digit.</summary>
    private static bool WordLike(IReadOnlyList<int> units) =>
        units.Count > 0 && units[0] is not (>= 48 and <= 57)
        && units.All(u => u is (>= 65 and <= 90) or (>= 97 and <= 122) or (>= 48 and <= 57) or 95);

    private static List<int> Units(ReadOnlySpan<char> text)
    {
        var units = new List<int>(text.Length);
        foreach (char c in text)
        {
            units.Add(c);
        }

        return units;
    }

    /// <summary>
    /// Optimal-string-alignment (Damerau-Levenshtein) distance of two unit sequences, ASCII case-insensitive:
    /// insertions, deletions, substitutions and swaps of two neighbouring units each cost 1.
    /// </summary>
    public static int EditDistance(IReadOnlyList<int> left, IReadOnlyList<int> right)
    {
        int[] a = left.Select(Fold).ToArray();
        int[] b = right.Select(Fold).ToArray();
        int[] previous2 = new int[b.Length + 1];
        int[] previous = Enumerable.Range(0, b.Length + 1).ToArray();
        for (int i = 1; i <= a.Length; i++)
        {
            int[] row = new int[b.Length + 1];
            row[0] = i;
            for (int j = 1; j <= b.Length; j++)
            {
                int cost = a[i - 1] == b[j - 1] ? 0 : 1;
                row[j] = Math.Min(Math.Min(previous[j] + 1, row[j - 1] + 1), previous[j - 1] + cost);
                if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1])
                {
                    row[j] = Math.Min(row[j], previous2[j - 2] + 1);
                }
            }

            previous2 = previous;
            previous = row;
        }

        return previous[b.Length];
    }

    /// <summary>
    /// Does the grammar's DFA read exactly <paramref name="units"/> as one token of <paramref name="symbol"/>? True for
    /// a keyword spelled as its terminal's name, false for a class such as Number whose name is not text it matches.
    /// </summary>
    public static bool LexesAs(Grammar grammar, int symbol, IReadOnlyList<int> units)
    {
        int state = grammar.InitialDfaState;
        foreach (int unit in units)
        {
            DfaEdge? edge = grammar.DfaStates[state].Edges.FirstOrDefault(e => e.CharacterSet.Contains((char)unit));
            if (edge is null)
            {
                return false;
            }

            state = edge.TargetState;
        }

        return grammar.DfaStates[state].AcceptSymbol == symbol;
    }

    /// <summary>
    /// The expected keyword closest to a misspelled word, or null. Candidates are the expected terminals whose name is
    /// a word that the grammar's own DFA reads back as that terminal (so <c>then</c>, not <c>Number</c>); the found
    /// text must be a word of 2 to 64 units that is not itself a keyword spelled correctly. The distance must not
    /// exceed max(1, max(found length, candidate length) / 3); the nearest wins, the first in index order on a tie.
    /// </summary>
    public static Hint? DidYouMean(Grammar grammar, int foundSymbol, ReadOnlySpan<char> found, IReadOnlyList<int> expected)
    {
        List<int> word = Units(found);
        if (word.Count < 2 || word.Count > MaxSuggestUnits || !WordLike(word))
        {
            return null;
        }

        if (Units(grammar.NameOf(foundSymbol)).SequenceEqual(word))
        {
            return null; // a keyword spelled correctly, just in the wrong place
        }

        int bestDistance = -1;
        string? bestName = null;
        foreach (int symbol in expected)
        {
            if (grammar.KindOf(symbol) != SymbolKind.Terminal || symbol == foundSymbol)
            {
                continue;
            }

            string name = grammar.NameOf(symbol);
            List<int> candidate = Units(name);
            if (candidate.Count < 2 || !WordLike(candidate) || !LexesAs(grammar, symbol, candidate))
            {
                continue;
            }

            int distance = EditDistance(word, candidate);
            if ((distance == 0 && candidate.SequenceEqual(word)) || distance > Math.Max(1, Math.Max(word.Count, candidate.Count) / 3))
            {
                continue;
            }

            if (bestName is null || distance < bestDistance)
            {
                bestDistance = distance;
                bestName = name;
            }
        }

        return bestName is null ? null : new Hint("did-you-mean", $"did you mean `{bestName}`?", bestName);
    }

    /// <summary>Data step of <see cref="FormatError"/>: a <see cref="Diagnostic"/> for a failed parse, null when accepted.</summary>
    public static Diagnostic? Diagnose(Grammar grammar, ParseResult result, string sourceName = "<input>")
    {
        if (result.Status == ParseStatus.Accept)
        {
            return null;
        }

        if (result.Status == ParseStatus.MemoryError)
        {
            return new Diagnostic("error", "memory-error", "out of memory", null, sourceName, null, null, [], []);
        }

        Token? token = result.Token;
        ReadOnlyMemory<char>? data = token?.Data;
        string? shown = data is { } d ? Quote(d.Span) : null;
        string message;
        string label;
        string code;
        var expectedNames = new List<string>();
        IReadOnlyList<Hint> hints = [];
        switch (result.Status)
        {
            case ParseStatus.SyntaxError:
                string found = shown ?? "end of input";
                var expected = result.LalrStack.Count > 0
                    ? ExactExpectedSymbols(grammar, result.LalrStack)
                    : ExpectedSymbols(grammar, result.LalrState);
                var names = expected.Select(s => SymbolName(grammar, s)).ToList();
                expectedNames = expected.Select(grammar.NameOf).ToList();
                if (token is not null && data is { } units)
                {
                    Hint? hint = DidYouMean(grammar, token.Symbol, units.Span, expected);
                    hints = hint is null ? [] : [hint];
                }

                message = names.Count == 0 ? $"unexpected {found}" : $"expected {List(names)}, found {found}";
                label = names.Count == 1 ? $"expected {names[0]} here" : shown is not null ? "unexpected token" : "unexpected end of input";
                code = "syntax-error";
                break;
            case ParseStatus.LexicalError:
                (message, label, code) = ($"unexpected character {shown ?? "end of input"}", "not recognised", "lexical-error");
                break;
            case ParseStatus.TokenError:
                (message, label, code) = ($"invalid token {shown ?? "end of input"}", "invalid token", "tokenizer-error");
                break;
            default:
                (message, label, code) = ("unterminated comment", "comment starts here", "comment-error");
                break;
        }

        if (token is null)
        {
            return new Diagnostic("error", code, message, null, sourceName, null, null, expectedNames, []);
        }

        var where = new SourceRange(new Position(token.Offset, token.Line, token.Column),
            new Position(token.EndOffset, token.EndLine, token.EndColumn));
        return new Diagnostic("error", code, message, label, sourceName, where,
            new Found(grammar.NameOf(token.Symbol), data is { } units2 ? WellFormed(units2.Span) : null), expectedNames, hints);
    }

    /// <summary>Every error of a parse: the recovered errors in input order, or the single error, or an empty list.</summary>
    public static IReadOnlyList<Diagnostic> DiagnoseAll(Grammar grammar, ParseResult result, string sourceName = "<input>")
    {
        IEnumerable<ParseResult> results = result.Errors.Count > 0 ? result.Errors : [result];
        return results.Select(r => Diagnose(grammar, r, sourceName)).OfType<Diagnostic>().ToList();
    }

    /// <summary>Render step: the compiler-style message of a diagnostic; <paramref name="text"/> is the parsed input.</summary>
    public static string RenderText(Diagnostic diagnostic, Utf16Text text)
    {
        string head = $"{diagnostic.Severity}: {diagnostic.Message}";
        if (diagnostic.Range is not { } where)
        {
            return head;
        }

        var lines = new List<string> { head };
        lines.AddRange(Snippet(text.Span, where.Start.Line, where.Start.Column, where.End.Offset - where.Start.Offset,
            diagnostic.Label ?? "", diagnostic.Source));
        string pad = new(' ', where.Start.Line.ToString(CultureInfo.InvariantCulture).Length);
        foreach (Hint hint in diagnostic.Hints)
        {
            lines.Add($"{pad} = help: {hint.Message}");
        }

        return string.Join('\n', lines);
    }

    /// <summary>Multi-line message for a failed parse, null when it was accepted: RenderText(Diagnose(...)).</summary>
    public static string? FormatError(Grammar grammar, ParseResult result, Utf16Text text, string sourceName = "<input>")
    {
        Diagnostic? diagnostic = Diagnose(grammar, result, sourceName);
        return diagnostic is null ? null : RenderText(diagnostic, text);
    }

    /// <summary>The units as a string, a lone surrogate replaced by U+FFFD.</summary>
    private static string WellFormed(ReadOnlySpan<char> data)
    {
        var out_ = new StringBuilder();
        for (int i = 0; i < data.Length; i++)
        {
            char u = data[i];
            if (char.IsHighSurrogate(u) && i + 1 < data.Length && char.IsLowSurrogate(data[i + 1]))
            {
                out_.Append(u).Append(data[++i]);
            }
            else
            {
                out_.Append(char.IsSurrogate(u) ? '\uFFFD' : u);
            }
        }

        return out_.ToString();
    }

    // ---- JSON and LSP: one writer, so the output is byte-identical in every language ----

    private sealed class Obj : List<KeyValuePair<string, object?>>
    {
        public Obj Add(string key, object? value)
        {
            Add(new KeyValuePair<string, object?>(key, value));
            return this;
        }
    }

    private static void Escape(StringBuilder out_, string text)
    {
        out_.Append('"');
        foreach (char c in text)
        {
            switch (c)
            {
                case '"': out_.Append("\\\""); break;
                case '\\': out_.Append("\\\\"); break;
                case '\b': out_.Append("\\b"); break;
                case '\t': out_.Append("\\t"); break;
                case '\n': out_.Append("\\n"); break;
                case '\f': out_.Append("\\f"); break;
                case '\r': out_.Append("\\r"); break;
                default:
                    if (c < 0x20)
                    {
                        out_.Append("\\u").Append(((int)c).ToString("x4", CultureInfo.InvariantCulture));
                    }
                    else
                    {
                        out_.Append(c);
                    }

                    break;
            }
        }

        out_.Append('"');
    }

    /// <summary>Values: null, int, string, Obj (an ordered object) and IReadOnlyList of values (an array).</summary>
    private static void Dump(StringBuilder out_, object? value, bool pretty, int level)
    {
        switch (value)
        {
            case null: out_.Append("null"); return;
            case int number: out_.Append(number.ToString(CultureInfo.InvariantCulture)); return;
            case string text: Escape(out_, text); return;
        }

        bool isObject = value is Obj;
        List<object?> items = isObject ? ((Obj)value).Cast<object?>().ToList() : ((System.Collections.IEnumerable)value).Cast<object?>().ToList();
        out_.Append(isObject ? '{' : '[');
        if (items.Count == 0)
        {
            out_.Append(isObject ? '}' : ']');
            return;
        }

        for (int i = 0; i < items.Count; i++)
        {
            if (i > 0)
            {
                out_.Append(',');
            }

            if (pretty)
            {
                out_.Append('\n').Append(' ', 2 * (level + 1));
            }

            if (isObject)
            {
                var entry = (KeyValuePair<string, object?>)items[i]!;
                Escape(out_, entry.Key);
                out_.Append(pretty ? ": " : ":");
                Dump(out_, entry.Value, pretty, level + 1);
            }
            else
            {
                Dump(out_, items[i], pretty, level + 1);
            }
        }

        if (pretty)
        {
            out_.Append('\n').Append(' ', 2 * level);
        }

        out_.Append(isObject ? '}' : ']');
    }

    private static string Dump(object? value, bool pretty)
    {
        var out_ = new StringBuilder();
        Dump(out_, value, pretty, 0);
        return out_.ToString();
    }

    private static Obj PositionObject(Position p) => new Obj().Add("offset", p.Offset).Add("line", p.Line).Add("column", p.Column);

    private static Obj? FoundObject(Found? f) => f is null ? null : new Obj().Add("symbol", f.Symbol).Add("text", f.Text);

    private static List<object?> HintsList(Diagnostic d) =>
        d.Hints.Select(h => (object?)new Obj().Add("kind", h.Kind).Add("message", h.Message).Add("replacement", h.Replacement)).ToList();

    private static Obj JsonObject(Diagnostic d) => new Obj()
        .Add("severity", d.Severity).Add("code", d.Code).Add("message", d.Message).Add("label", d.Label)
        .Add("source", d.Source)
        .Add("range", d.Range is null ? null : new Obj().Add("start", PositionObject(d.Range.Start)).Add("end", PositionObject(d.Range.End)))
        .Add("found", FoundObject(d.Found)).Add("expected", d.Expected.ToList()).Add("hints", HintsList(d));

    private static Obj LspObject(Diagnostic d, string tool)
    {
        Obj start = new Obj().Add("line", 0).Add("character", 0);
        Obj end = new Obj().Add("line", 0).Add("character", 0);
        if (d.Range is { } r)
        {
            start = new Obj().Add("line", r.Start.Line - 1).Add("character", r.Start.Column - 1);
            end = new Obj().Add("line", r.End.Line - 1).Add("character", r.End.Column - 1);
        }

        return new Obj().Add("range", new Obj().Add("start", start).Add("end", end)).Add("severity", 1).Add("code", d.Code)
            .Add("source", tool).Add("message", d.Message)
            .Add("data", new Obj().Add("file", d.Source).Add("label", d.Label).Add("found", FoundObject(d.Found))
                .Add("expected", d.Expected.ToList()).Add("hints", HintsList(d)));
    }

    /// <summary>One diagnostic as a JSON object: severity code message label source range found expected.</summary>
    public static string RenderJson(Diagnostic diagnostic, bool pretty = false) => Dump(JsonObject(diagnostic), pretty);

    /// <summary>A JSON array of <see cref="RenderJson"/> objects (<c>[]</c> for none).</summary>
    public static string RenderJsonList(IEnumerable<Diagnostic> diagnostics, bool pretty = false) =>
        Dump(diagnostics.Select(JsonObject).Cast<object?>().ToList(), pretty);

    /// <summary>One diagnostic as a Language Server Protocol Diagnostic object (0-based range, severity 1 = Error).</summary>
    public static string RenderLsp(Diagnostic diagnostic, bool pretty = false, string tool = "kessels-gold") =>
        Dump(LspObject(diagnostic, tool), pretty);

    /// <summary>The <c>diagnostics</c> array of textDocument/publishDiagnostics.</summary>
    public static string RenderLspList(IEnumerable<Diagnostic> diagnostics, bool pretty = false, string tool = "kessels-gold") =>
        Dump(diagnostics.Select(d => LspObject(d, tool)).Cast<object?>().ToList(), pretty);

    private static string SymbolName(Grammar grammar, int symbol) =>
        grammar.KindOf(symbol) == SymbolKind.Eof ? "end of input" : $"`{grammar.NameOf(symbol)}`";

    private static string List(List<string> names)
    {
        if (names.Count == 1)
        {
            return names[0];
        }

        if (names.Count <= MaxListed)
        {
            return string.Join(", ", names.Take(names.Count - 1)) + " or " + names[^1];
        }

        return "one of " + string.Join(", ", names.Take(MaxListed)) + $" or {names.Count - MaxListed} more";
    }

    private static string Quote(ReadOnlySpan<char> data)
    {
        var body = new StringBuilder();
        for (int i = 0; i < Math.Min(data.Length, MaxFoundUnits); i++)
        {
            char unit = data[i];
            body.Append(unit is >= (char)32 and <= (char)126 ? unit.ToString() : "[" + ((int)unit).ToString("X4", CultureInfo.InvariantCulture) + "]");
        }

        return "`" + body + (data.Length > MaxFoundUnits ? "..." : string.Empty) + "`";
    }

    /// <summary>[start, end) of the 1-based line; the end excludes the line break.</summary>
    private static (int Start, int End) LineBounds(ReadOnlySpan<char> units, int line)
    {
        int start = 0;
        int current = 1;
        for (int index = 0; current < line && index < units.Length; index++)
        {
            char unit = units[index];
            if (unit == Lf || (unit == Cr && index + 1 < units.Length && units[index + 1] != Lf))
            {
                current++;
                start = index + 1;
            }
        }

        int end = start;
        while (end < units.Length && units[end] != Lf && units[end] != Cr)
        {
            end++;
        }

        return (start, end);
    }

    private static int Width(ReadOnlySpan<char> units, int index, int start)
    {
        char unit = units[index];
        if (unit == Tab)
        {
            return 4;
        }

        return char.IsLowSurrogate(unit) && index > start && char.IsHighSurrogate(units[index - 1]) ? 0 : 1;
    }

    private static string Display(ReadOnlySpan<char> units, int start, int end)
    {
        var shown = new StringBuilder();
        for (int i = start; i < end; i++)
        {
            char unit = units[i];
            if (unit == Tab)
            {
                shown.Append("    ");
            }
            else
            {
                shown.Append(unit < 32 || unit == 127 ? '?' : unit);
            }
        }

        return shown.ToString();
    }

    private static string Numbered(int number, int gutter, string row) =>
        number.ToString(CultureInfo.InvariantCulture).PadLeft(gutter) + " |" + (row.Length == 0 ? string.Empty : " " + row);

    private static List<string> Snippet(ReadOnlySpan<char> units, int line, int column, int length, string label, string sourceName)
    {
        (int start, int end) = LineBounds(units, line);
        int first = Math.Max(start, Math.Min(start + column - 1, end));
        int last = Math.Max(first, Math.Min(first + length, end));
        int offset = 0;
        for (int i = start; i < first; i++)
        {
            offset += Width(units, i, start);
        }

        int span = 0;
        for (int i = first; i < last; i++)
        {
            span += Width(units, i, start);
        }

        span = Math.Max(1, span);
        int gutter = line.ToString(CultureInfo.InvariantCulture).Length;
        string pad = new(' ', gutter);

        var lines = new List<string>
        {
            $"{pad}--> {sourceName}:{line}:{column}",
            $"{pad} |",
        };
        if (line > 1)
        {
            (int previousStart, int previousEnd) = LineBounds(units, line - 1);
            lines.Add(Numbered(line - 1, gutter, Display(units, previousStart, previousEnd)));
        }

        lines.Add(Numbered(line, gutter, Display(units, start, end)));
        lines.Add($"{pad} | {new string(' ', offset)}{new string('^', span)} {label}");
        return lines;
    }
}
