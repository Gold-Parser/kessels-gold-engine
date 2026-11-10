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

    /// <summary>Multi-line message for a failed parse, null when the parse was accepted.</summary>
    public static string? FormatError(Grammar grammar, ParseResult result, Utf16Text text, string sourceName = "<input>")
    {
        if (result.Status == ParseStatus.Accept)
        {
            return null;
        }

        if (result.Status == ParseStatus.MemoryError)
        {
            return "error: out of memory";
        }

        Token? token = result.Token;
        ReadOnlyMemory<char>? data = token?.Data;
        string? shown = data is { } d ? Quote(d.Span) : null;
        string message;
        string label;
        switch (result.Status)
        {
            case ParseStatus.SyntaxError:
                string found = shown ?? "end of input";
                var expected = result.LalrStack.Count > 0
                    ? ExactExpectedSymbols(grammar, result.LalrStack)
                    : ExpectedSymbols(grammar, result.LalrState);
                var names = expected.Select(s => SymbolName(grammar, s)).ToList();
                message = names.Count == 0 ? $"unexpected {found}" : $"expected {List(names)}, found {found}";
                label = names.Count == 1 ? $"expected {names[0]} here" : shown is not null ? "unexpected token" : "unexpected end of input";
                break;
            case ParseStatus.LexicalError:
                (message, label) = ($"unexpected character {shown ?? "end of input"}", "not recognised");
                break;
            case ParseStatus.TokenError:
                (message, label) = ($"invalid token {shown ?? "end of input"}", "invalid token");
                break;
            default:
                (message, label) = ("unterminated comment", "comment starts here");
                break;
        }

        if (token is null)
        {
            return $"error: {message}";
        }

        var lines = new List<string> { $"error: {message}" };
        lines.AddRange(Snippet(text.Span, token.Line, token.Column, data?.Length ?? 0, label, sourceName));
        return string.Join('\n', lines);
    }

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
