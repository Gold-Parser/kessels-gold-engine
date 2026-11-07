// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#pragma once

#include <filesystem>
#include <memory>
#include <string>

#include "kessels/gold/flat_tables.hpp"
#include "kessels/gold/grammar.hpp"
#include "kessels/gold/parse_trace.hpp"
#include "kessels/gold/token.hpp"
#include "kessels/gold/utf16_text.hpp"

namespace kessels::gold {

struct ParserOptions {
    bool trim_reductions{false};
    ParseTrace* trace{nullptr};  ///< Not owned; null disables tracing.
};

/// Result of a parse. Keeps the input text alive so token views never dangle.
struct ParseResult {
    ParseStatus status{ParseStatus::Accept};
    /// Accept: the parse root (null for empty input). Errors: offending token
    /// (innermost unclosed "/*" for CommentError).
    std::unique_ptr<Token> token;
    int lalr_state{-1};  ///< Only meaningful for SyntaxError.
    TextPtr text;
    /// SyntaxError only: the LALR state stack (bottom to top) before the failing token caused any reduction;
    /// see exact_expected_symbols(). Empty otherwise.
    std::vector<int> lalr_stack;

    [[nodiscard]] bool is_accepted() const noexcept { return status == ParseStatus::Accept; }
};

/// Driver: comments, whitespace and error kinds around the DFA tokenizer and LALR machine.
/// Stateless between calls; the grammar must outlive the parser.
class Parser {
public:
    /// Compiles the flat lookup tables once; reuse one Parser for many texts.
    explicit Parser(const Grammar& grammar) : grammar_(grammar), tables_(std::make_shared<const FlatTables>(grammar)) {}

    [[nodiscard]] ParseResult parse(TextPtr text, const ParserOptions& options = {}) const;
    [[nodiscard]] ParseResult parse_string(std::u16string text, const ParserOptions& options = {}) const;
    /// @throws std::runtime_error when the file cannot be read.
    [[nodiscard]] ParseResult parse_file(const std::filesystem::path& path,
                                         const ParserOptions& options = {}) const;

private:
    [[nodiscard]] ParseResult run(TextPtr text, const ParserOptions& options) const;

    const Grammar& grammar_;
    std::shared_ptr<const FlatTables> tables_;
};

}  // namespace kessels::gold
