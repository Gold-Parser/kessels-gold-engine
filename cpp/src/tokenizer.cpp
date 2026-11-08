// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#include "kessels/gold/tokenizer.hpp"

namespace kessels::gold {


std::optional<ScannedToken> DfaTokenizer::next_token() {
    if (position_ >= text_.size()) {
        if (!complete_) return std::nullopt;
        return ScannedToken{eof_symbol_index, std::nullopt, line_, column_, offset(), line_, column_, offset()};
    }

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

    if (!complete_ && length >= available) return std::nullopt;  // the match might still grow

    const int final_accept = tables_->dfa_accept(dfa);
    if (final_accept >= 0) return consume(final_accept, length);
    if (accept_dfa >= 0) return consume(tables_->dfa_accept(accept_dfa), accept_length);
    return consume(error_symbol_index, 1);
}

ScannedToken DfaTokenizer::consume(int symbol, std::size_t count) noexcept {
    const std::size_t start = position_;
    const long start_line = line_;
    const long start_column = column_;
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
    return ScannedToken{symbol, text_.substr(start, count), start_line, start_column, base_ + static_cast<long>(start),
                        line_, column_, offset()};
}

bool DfaTokenizer::skip_line_comment() noexcept {
    while (position_ < text_.size() && text_[position_] != u'\r' && text_[position_] != u'\n') ++position_;
    if (!complete_ && (position_ >= text_.size() || (text_[position_] == u'\r' && position_ + 1 >= text_.size()))) {
        return false;
    }
    if (position_ < text_.size() && text_[position_] == u'\r') ++position_;
    if (position_ < text_.size() && text_[position_] == u'\n') ++position_;
    ++line_;
    column_ = 1;
    return true;
}

}  // namespace kessels::gold
