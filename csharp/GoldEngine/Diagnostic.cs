// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>A position: Offset is a UTF-16 code-unit index; Line and Column are 1-based.</summary>
public sealed record Position(int Offset, int Line, int Column);

/// <summary>Half-open range of the offending token.</summary>
public sealed record SourceRange(Position Start, Position End);

/// <summary>The token that was found; Text is null at the end of input.</summary>
public sealed record Found(string Symbol, string? Text);

/// <summary>A suggestion: Kind is "did-you-mean"; Replacement would replace the diagnostic's range.</summary>
public sealed record Hint(string Kind, string Message, string Replacement);

/// <summary>
/// Structured error (see docs/DIAGNOSTICS.md): the data step of <see cref="Diagnostics.FormatError"/>. Range, Found and
/// Label are null without a token; Expected holds terminal names (EOF is "EOF") and is empty unless the error is a
/// syntax error. Hints are suggestions such as "did you mean". Code is syntax-error, lexical-error, tokenizer-error, comment-error or memory-error. Render it with
/// <see cref="Diagnostics.RenderText"/>, <see cref="Diagnostics.RenderJson"/> or <see cref="Diagnostics.RenderLsp"/>.
/// </summary>
public sealed record Diagnostic(string Severity, string Code, string Message, string? Label, string Source,
    SourceRange? Range, Found? Found, IReadOnlyList<string> Expected, IReadOnlyList<Hint> Hints);
