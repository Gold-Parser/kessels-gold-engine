// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#pragma once

#include <cstddef>
#include <optional>
#include <string_view>

#include "kessels/gold/grammar.hpp"

namespace kessels::gold {

struct ScannedToken {
    int symbol{0};
    std::optional<std::u16string_view> data;  ///< Absent for EOF.
};

/// Longest-match DFA scanner (RetrieveToken/ReadString). Owns the cursor and line/column.
class DfaTokenizer {
public:
    DfaTokenizer(const Grammar& grammar, std::u16string_view text) noexcept
        : grammar_(grammar), text_(text) {}

    [[nodiscard]] ScannedToken next_token();
    /// Skips the rest of the current line including its line break.
    void skip_line_comment() noexcept;

    [[nodiscard]] long line() const noexcept { return line_; }
    [[nodiscard]] long column() const noexcept { return column_; }

private:
    std::u16string_view consume(std::size_t count) noexcept;

    const Grammar& grammar_;
    std::u16string_view text_;
    std::size_t position_{0};
    long line_{1};
    long column_{1};
};

}  // namespace kessels::gold
