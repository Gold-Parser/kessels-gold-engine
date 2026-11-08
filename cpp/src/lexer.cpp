// Lexer-only and chunked access to the tokenizer; added on top of the Kessels engine port.
#include "kessels/gold/lexer.hpp"

#include <stdexcept>

#include "kessels/gold/detail/line_builder.hpp"

namespace kessels::gold {

const char* lex_status_name(LexStatus status) noexcept {
    switch (status) {
        case LexStatus::Ok: return "Ok";
        case LexStatus::NeedMore: return "NeedMore";
        case LexStatus::LexicalError: return "LexicalError";
        case LexStatus::TokenError: return "TokenError";
        case LexStatus::CommentError: return "CommentError";
    }
    return "?";
}

Lexer::Lexer(std::shared_ptr<const FlatTables> tables, TextPtr text, ParseTrace* trace)
    : tables_(tables), trace_(trace), text_(std::move(text)), tokenizer_(std::move(tables), text_->view()) {}

Lexer::Lexer(std::shared_ptr<const FlatTables> tables, ParseTrace* trace)
    : tables_(tables), trace_(trace), streaming_(true), tokenizer_(std::move(tables), {}, 1, 1, 0, false) {}

void Lexer::feed(std::u16string_view chunk) {
    if (!streaming_) throw std::logic_error("feed() needs a lexer created with Lexer::streaming()");
    if (tokenizer_.is_complete()) throw std::logic_error("feed() after finish()");
    std::u16string joined(tokenizer_.remaining());
    joined.append(chunk);
    const long line = tokenizer_.line();
    const long column = tokenizer_.column();
    const long offset = tokenizer_.offset();
    buffer_ = std::move(joined);
    tokenizer_ = DfaTokenizer(tables_, buffer_, line, column, offset, false);
}

void Lexer::finish() noexcept {
    if (streaming_) tokenizer_.set_complete();
}

std::optional<ScannedToken> Lexer::next() {
    const Grammar& grammar = tables_->grammar();
    for (;;) {
        if (skipping_line_) {
            if (!tokenizer_.skip_line_comment()) {
                status_ = LexStatus::NeedMore;
                return std::nullopt;
            }
            skipping_line_ = false;
        }
        std::optional<ScannedToken> scanned = tokenizer_.next_token();
        if (!scanned) {
            status_ = LexStatus::NeedMore;
            return std::nullopt;
        }
        const SymbolKind kind = grammar.symbols[static_cast<std::size_t>(scanned->symbol)].kind;

        if (!comments_.empty()) {  // inside a (nested) block comment
            switch (kind) {
                case SymbolKind::CommentStart:
                    comments_.push_back({*scanned, std::u16string(scanned->data.value_or(std::u16string_view()))});
                    break;
                case SymbolKind::CommentEnd:
                    comments_.pop_back();
                    break;
                case SymbolKind::Eof: {
                    CommentStart start = std::move(comments_.back());
                    comments_.clear();
                    error_data_ = std::move(start.data);
                    start.token.data = std::u16string_view(error_data_);
                    status_ = LexStatus::CommentError;
                    return start.token;
                }
                default:
                    break;
            }
            continue;
        }

        switch (kind) {
            case SymbolKind::CommentStart:
                detail::trace_line(trace_, u"Parse: skipping comment.");
                comments_.push_back({*scanned, std::u16string(scanned->data.value_or(std::u16string_view()))});
                continue;
            case SymbolKind::CommentLine:
                skipping_line_ = true;
                continue;
            case SymbolKind::Error:
                status_ = LexStatus::LexicalError;
                return scanned;
            case SymbolKind::WhiteSpace:
                continue;
            case SymbolKind::NonTerminal:
                detail::trace_line(trace_, u"Error: tokenizer returned SYMBOLNONTERMINAL '",
                                   scanned->data.value_or(std::u16string_view(u"(null)")), u"'.");
                status_ = LexStatus::TokenError;
                return scanned;
            default:
                status_ = LexStatus::Ok;
                return scanned;
        }
    }
}

void Lexer::iterator::advance() {
    current_ = lexer_->next();
    if (!current_ || lexer_->status() != LexStatus::Ok ||
        lexer_->tables_->grammar().symbols[static_cast<std::size_t>(current_->symbol)].kind == SymbolKind::Eof) {
        lexer_ = nullptr;
        current_.reset();
    }
}

}  // namespace kessels::gold
