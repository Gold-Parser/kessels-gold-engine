// Lexer-only and chunked access to the tokenizer (comments and white space handled).
// Added on top of the Kessels engine port; the layout is identical in every language port.
// The parser itself reads its tokens through this class, so both always agree.
#pragma once

#include <iterator>
#include <memory>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include "kessels/gold/flat_tables.hpp"
#include "kessels/gold/grammar.hpp"
#include "kessels/gold/parse_trace.hpp"
#include "kessels/gold/tokenizer.hpp"
#include "kessels/gold/utf16_text.hpp"

namespace kessels::gold {

/// Outcome of the last Lexer::next() call.
enum class LexStatus {
    Ok,            ///< A terminal, or the EOF token once the input is complete.
    NeedMore,      ///< Chunked input: call feed() or finish(), then next() again.
    LexicalError,  ///< The token is the unrecognised character.
    TokenError,    ///< The tables produced a non-terminal (corrupt grammar).
    CommentError,  ///< End of input inside a block comment; the token is the innermost comment start.
};

/// CamelCase name, e.g. "LexicalError".
[[nodiscard]] const char* lex_status_name(LexStatus status) noexcept;

/// Yields the significant terminals of an input: no tree, no LALR machine.
///
/// White space and comments (nested block comments and line comments) are skipped exactly like the parser does.
/// Tokens are zero-copy views of the text. After EOF the EOF token is returned again on every call. A lexical
/// error does not stop the lexer; it continues behind the character.
///
/// A lexer made by streaming() receives its input in pieces: feed() chunks, then finish(). A token is only
/// returned when it is certain that more input cannot change it, so the token stream (symbols, text, line,
/// column, offsets) is identical for every way of cutting the input. Token views point into the lexer's buffer
/// and stay valid until the next feed() (a CommentError token: until the next next()).
///
/// A Lexer is neither copyable nor movable: its tokenizer points into its own buffer.
class Lexer {
public:
    /// Whole text; compiles the flat tables itself (prefer the overload with shared tables for many texts).
    Lexer(const Grammar& grammar, TextPtr text, ParseTrace* trace = nullptr)
        : Lexer(std::make_shared<const FlatTables>(grammar), std::move(text), trace) {}
    Lexer(std::shared_ptr<const FlatTables> tables, TextPtr text, ParseTrace* trace = nullptr);

    /// A lexer fed with feed()/finish().
    [[nodiscard]] static Lexer streaming(std::shared_ptr<const FlatTables> tables, ParseTrace* trace = nullptr) {
        return Lexer(std::move(tables), trace);
    }
    [[nodiscard]] static Lexer streaming(const Grammar& grammar, ParseTrace* trace = nullptr) {
        return Lexer(std::make_shared<const FlatTables>(grammar), trace);
    }

    Lexer(const Lexer&) = delete;
    Lexer& operator=(const Lexer&) = delete;

    /// Appends input (streaming lexers only). Chunks may split tokens, surrogate pairs and CR LF.
    /// @throws std::logic_error for a whole-text lexer or after finish().
    void feed(std::u16string_view chunk);
    /// Declares the input complete (streaming lexers only).
    void finish() noexcept;

    /// Outcome of the last next().
    [[nodiscard]] LexStatus status() const noexcept { return status_; }
    [[nodiscard]] long line() const noexcept { return tokenizer_.line(); }
    [[nodiscard]] long column() const noexcept { return tokenizer_.column(); }
    [[nodiscard]] long offset() const noexcept { return tokenizer_.offset(); }

    /// The next significant token (on an error status: the offending token), or nullopt when the status is
    /// LexStatus::NeedMore.
    [[nodiscard]] std::optional<ScannedToken> next();

    /// Input iterator over the terminals up to (not including) EOF, an error or, when streaming, the end of the
    /// fed input. Afterwards status() tells which of those happened; calling begin() again continues.
    class iterator {
    public:
        using iterator_category = std::input_iterator_tag;
        using value_type = ScannedToken;
        using difference_type = std::ptrdiff_t;
        using pointer = const ScannedToken*;
        using reference = const ScannedToken&;

        iterator() = default;
        reference operator*() const { return *current_; }
        pointer operator->() const { return &*current_; }
        iterator& operator++() { advance(); return *this; }
        void operator++(int) { advance(); }
        friend bool operator==(const iterator& a, const iterator& b) { return a.lexer_ == b.lexer_; }

    private:
        friend class Lexer;
        explicit iterator(Lexer* lexer) : lexer_(lexer) { advance(); }
        void advance();
        Lexer* lexer_{nullptr};  ///< null = end
        std::optional<ScannedToken> current_;
    };
    [[nodiscard]] iterator begin() { return iterator(this); }
    [[nodiscard]] iterator end() { return iterator(); }

private:
    Lexer(std::shared_ptr<const FlatTables> tables, ParseTrace* trace);  // streaming

    struct CommentStart {
        ScannedToken token;
        std::u16string data;  ///< Owned copy: a streaming buffer may move on before the comment ends.
    };

    std::shared_ptr<const FlatTables> tables_;
    ParseTrace* trace_;
    bool streaming_{false};
    TextPtr text_;          ///< Keeps a whole text alive.
    std::u16string buffer_;  ///< Streaming: unconsumed units plus the latest chunk.
    DfaTokenizer tokenizer_;
    std::vector<CommentStart> comments_;
    std::u16string error_data_;
    bool skipping_line_{false};
    LexStatus status_{LexStatus::Ok};
};

}  // namespace kessels::gold
