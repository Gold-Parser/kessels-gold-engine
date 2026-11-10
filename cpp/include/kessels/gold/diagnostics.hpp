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

/// Compiler-style, multi-line UTF-8 message for a failed parse (see docs/DIAGNOSTICS.md); std::nullopt when the
/// parse was accepted. Added on top of the engine port; the layout is identical in every language port.
[[nodiscard]] std::optional<std::string> format_error(const Grammar& grammar, const ParseResult& result,
                                                      const Utf16Text& text, std::string_view source_name = "<input>");

/// All errors of a parse with error recovery (ParserOptions::sync_tokens): one format_error block per error,
/// separated by blank lines, then "N error(s) found" (plus a note when max_errors stopped the parse). Without
/// recovered errors this is format_error of the result, so it is safe to call on any result.
[[nodiscard]] std::optional<std::string> format_errors(const Grammar& grammar, const ParseResult& result,
                                                       const Utf16Text& text, std::string_view source_name = "<input>");

}  // namespace kessels::gold
