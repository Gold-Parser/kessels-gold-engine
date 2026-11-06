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

/// Compiler-style, multi-line UTF-8 message for a failed parse (see docs/DIAGNOSTICS.md); std::nullopt when the
/// parse was accepted. Added on top of the engine port; the layout is identical in every language port.
[[nodiscard]] std::optional<std::string> format_error(const Grammar& grammar, const ParseResult& result,
                                                      const Utf16Text& text, std::string_view source_name = "<input>");

}  // namespace kessels::gold
