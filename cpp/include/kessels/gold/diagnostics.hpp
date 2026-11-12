// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#pragma once

#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include "kessels/gold/grammar.hpp"
#include "kessels/gold/parser.hpp"
#include "kessels/gold/utf16_text.hpp"

namespace kessels::gold {

/// Terminals the LALR state accepts, ascending by index with EOF last.
[[nodiscard]] std::vector<int> expected_symbols(const Grammar& grammar, int lalr_state);

/// Terminals that really are acceptable next, ascending by index with EOF last. Each terminal is dry-run on a
/// copy of the state stack as it was before the failing token triggered its reductions, so LALR lookahead
/// merging cannot add or hide entries.
[[nodiscard]] std::vector<int> exact_expected_symbols(const Grammar& grammar, const std::vector<int>& lalr_stack);

/// A position: offset is a UTF-16 code-unit index; line and column are 1-based.
struct Position {
    long offset{0};
    long line{0};
    long column{0};
    bool operator==(const Position&) const = default;
};

/// Half-open range of the offending token.
struct Range {
    Position start;
    Position end;
    bool operator==(const Range&) const = default;
};

/// The token that was found; text is std::nullopt at the end of input.
struct Found {
    std::string symbol;
    std::optional<std::string> text;
    bool operator==(const Found&) const = default;
};

/// Structured error (see docs/DIAGNOSTICS.md): the data step of format_error. range, found and label are
/// std::nullopt without a token; expected holds terminal names (EOF is "EOF") and is empty unless the error is a
/// syntax error. code is syntax-error, lexical-error, tokenizer-error, comment-error or memory-error.
struct Diagnostic {
    std::string severity;
    std::string code;
    std::string message;
    std::optional<std::string> label;
    std::string source;
    std::optional<Range> range;
    std::optional<Found> found;
    std::vector<std::string> expected;
};

/// Data step of format_error: the Diagnostic of a failed parse, std::nullopt when it was accepted. Needs no source text.
[[nodiscard]] std::optional<Diagnostic> diagnose(const Grammar& grammar, const ParseResult& result,
                                                 std::string_view source_name = "<input>");

/// Every error of a parse: the recovered errors in input order, or the single error, or an empty vector.
[[nodiscard]] std::vector<Diagnostic> diagnose_all(const Grammar& grammar, const ParseResult& result,
                                                   std::string_view source_name = "<input>");

/// Render step: the compiler-style message of a diagnostic; text is the parsed input.
[[nodiscard]] std::string render_text(const Diagnostic& diagnostic, const Utf16Text& text);

/// One diagnostic as a JSON object: severity code message label source range found expected. Compact, or
/// JSON.stringify(v, null, 2) layout when pretty; byte-identical in every language port.
[[nodiscard]] std::string render_json(const Diagnostic& diagnostic, bool pretty = false);
/// A JSON array of render_json objects ("[]" for none).
[[nodiscard]] std::string render_json_list(const std::vector<Diagnostic>& diagnostics, bool pretty = false);
/// One diagnostic as a Language Server Protocol Diagnostic object (0-based range, severity 1 = Error).
[[nodiscard]] std::string render_lsp(const Diagnostic& diagnostic, bool pretty = false,
                                     std::string_view tool = "kessels-gold");
/// The diagnostics array of textDocument/publishDiagnostics.
[[nodiscard]] std::string render_lsp_list(const std::vector<Diagnostic>& diagnostics, bool pretty = false,
                                          std::string_view tool = "kessels-gold");

/// Compiler-style, multi-line UTF-8 message for a failed parse (see docs/DIAGNOSTICS.md); std::nullopt when the
/// parse was accepted: render_text(*diagnose(...), text). Added on top of the engine port; the layout is identical
/// in every language port.
[[nodiscard]] std::optional<std::string> format_error(const Grammar& grammar, const ParseResult& result,
                                                      const Utf16Text& text, std::string_view source_name = "<input>");

/// All errors of a parse with error recovery (ParserOptions::sync_tokens): one format_error block per error,
/// separated by blank lines, then "N error(s) found" (plus a note when max_errors stopped the parse). Without
/// recovered errors this is format_error of the result, so it is safe to call on any result.
[[nodiscard]] std::optional<std::string> format_errors(const Grammar& grammar, const ParseResult& result,
                                                       const Utf16Text& text, std::string_view source_name = "<input>");

}  // namespace kessels::gold
