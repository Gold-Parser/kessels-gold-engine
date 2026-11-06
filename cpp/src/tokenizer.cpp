// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#include "kessels/gold/tokenizer.hpp"

namespace kessels::gold {


ScannedToken DfaTokenizer::next_token() {
    if (position_ >= text_.size()) return {eof_symbol_index, std::nullopt};

    const std::size_t available = text_.size() - position_;
    int dfa = tables_->initial_dfa_state();
    std::size_t length = 0;
    int accept_dfa = -1;
    std::size_t accept_length = 0;

    while (length < available) {
        if (tables_->dfa_accept(dfa) >= 0) {
            accept_dfa = dfa;
            accept_length = length;
        }
        const int next = tables_->dfa_next(dfa, text_[position_ + length]);
        if (next < 0) break;
        dfa = next;
        ++length;
    }

    const int final_accept = tables_->dfa_accept(dfa);
    if (final_accept >= 0) return {final_accept, consume(length)};
    if (accept_dfa >= 0) {
        return {tables_->dfa_accept(accept_dfa), consume(accept_length)};
    }
    return {error_symbol_index, consume(1)};
}

std::u16string_view DfaTokenizer::consume(std::size_t count) noexcept {
    const std::size_t start = position_;
    for (std::size_t i = 0; i < count; ++i) {
        const char16_t c = text_[position_];
        if (c == u'\r' && position_ + 1 < text_.size() && text_[position_ + 1] != u'\n') {
            ++line_;
            column_ = 0;
        }
        if (c == u'\n') {
            ++line_;
            column_ = 0;
        }
        ++position_;
        ++column_;
    }
    return text_.substr(start, count);
}

void DfaTokenizer::skip_line_comment() noexcept {
    while (position_ < text_.size() && text_[position_] != u'\r' && text_[position_] != u'\n') ++position_;
    if (position_ < text_.size() && text_[position_] == u'\r') ++position_;
    if (position_ < text_.size() && text_[position_] == u'\n') ++position_;
    ++line_;
    column_ = 1;
}

}  // namespace kessels::gold
