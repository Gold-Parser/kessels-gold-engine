// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#pragma once

#include <cstddef>
#include <memory>
#include <optional>
#include <string_view>

#include "kessels/gold/flat_tables.hpp"
#include "kessels/gold/grammar.hpp"

namespace kessels::gold {

struct ScannedToken {
    int symbol{0};
    std::optional<std::u16string_view> data;  ///< Absent for EOF.
};

/// Longest-match DFA scanner (RetrieveToken/ReadString). Owns the cursor and line/column.
class DfaTokenizer {
public:
    /// Compiles the flat tables itself; prefer the overload below when scanning many texts.
    DfaTokenizer(const Grammar& grammar, std::u16string_view text)
        : DfaTokenizer(std::make_shared<const FlatTables>(grammar), text) {}
    DfaTokenizer(std::shared_ptr<const FlatTables> tables, std::u16string_view text) noexcept
        : tables_(std::move(tables)), text_(text) {}

    [[nodiscard]] ScannedToken next_token();
    /// Skips the rest of the current line including its line break.
    void skip_line_comment() noexcept;

    [[nodiscard]] long line() const noexcept { return line_; }
    [[nodiscard]] long column() const noexcept { return column_; }

private:
    std::u16string_view consume(std::size_t count) noexcept;

    std::shared_ptr<const FlatTables> tables_;
    std::u16string_view text_;
    std::size_t position_{0};
    long line_{1};
    long column_{1};
};

}  // namespace kessels::gold
