// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#pragma once

#include <cstddef>
#include <memory>
#include <optional>
#include <string_view>

#include "kessels/gold/flat_tables.hpp"
#include "kessels/gold/grammar.hpp"

namespace kessels::gold {

/// A terminal as the scanner sees it: a view of the text plus its span (see Token for the conventions).
struct ScannedToken {
    int symbol{0};
    std::optional<std::u16string_view> data;  ///< Absent for EOF.
    long line{1};
    long column{1};
    long offset{0};
    long end_line{1};
    long end_column{1};
    long end_offset{0};
};

/// Longest-match DFA scanner (RetrieveToken/ReadString). Owns the cursor and line/column.
class DfaTokenizer {
public:
    /// Compiles the flat tables itself; prefer the overload below when scanning many texts.
    DfaTokenizer(const Grammar& grammar, std::u16string_view text)
        : DfaTokenizer(std::make_shared<const FlatTables>(grammar), text) {}
    DfaTokenizer(std::shared_ptr<const FlatTables> tables, std::u16string_view text) noexcept
        : DfaTokenizer(std::move(tables), text, 1, 1, 0, true) {}
    /// Continues a chunked input: line, column and offset give the position of the first unit of `text`. With
    /// `complete == false` more input may follow, so a token touching the end of `text` is not decided yet and
    /// next_token() returns nullopt.
    DfaTokenizer(std::shared_ptr<const FlatTables> tables, std::u16string_view text, long line, long column,
                 long offset, bool complete) noexcept
        : tables_(std::move(tables)), text_(text), line_(line), column_(column), base_(offset), complete_(complete) {}

    /// Scans the next terminal; EOF has symbol 0 and no data, unknown input yields a 1-unit Error token.
    /// Returns nullopt when a chunked input must grow before the token can be decided.
    [[nodiscard]] std::optional<ScannedToken> next_token();
    /// Skips the rest of the current line including its line break (after a line-comment symbol). Returns false
    /// when a chunked input ended before the line break (or right after a CR that might be followed by an LF);
    /// the units seen so far are consumed and the call is repeated after more input arrived.
    [[nodiscard]] bool skip_line_comment() noexcept;

    [[nodiscard]] long line() const noexcept { return line_; }
    [[nodiscard]] long column() const noexcept { return column_; }
    /// Absolute index (UTF-16 units) of the next unit to read.
    [[nodiscard]] long offset() const noexcept { return base_ + static_cast<long>(position_); }
    [[nodiscard]] bool is_complete() const noexcept { return complete_; }
    /// Declares that no more input follows.
    void set_complete() noexcept { complete_ = true; }
    /// The units that have not been consumed yet (a zero-copy view).
    [[nodiscard]] std::u16string_view remaining() const noexcept { return text_.substr(position_); }

private:
    ScannedToken consume(int symbol, std::size_t count) noexcept;

    std::shared_ptr<const FlatTables> tables_;
    std::u16string_view text_;
    std::size_t position_{0};
    long line_{1};
    long column_{1};
    long base_{0};  ///< Absolute offset of text_[0].
    bool complete_{true};
};

}  // namespace kessels::gold
