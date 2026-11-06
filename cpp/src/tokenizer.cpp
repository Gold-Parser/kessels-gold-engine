// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#include "kessels/gold/tokenizer.hpp"

namespace kessels::gold {

namespace {

const DfaEdge* find_edge(const DfaState& state, char16_t ch) noexcept {
    for (const DfaEdge& edge : state.edges) {
        if (edge.character_set.contains(ch)) return &edge;
    }
    return nullptr;
}

}  // namespace

ScannedToken DfaTokenizer::next_token() {
    if (position_ >= text_.size()) return {eof_symbol_index, std::nullopt};

    const std::size_t available = text_.size() - position_;
    int dfa = grammar_.initial_dfa_state;
    std::size_t length = 0;
    int accept_dfa = -1;
    std::size_t accept_length = 0;

    while (length < available) {
        const DfaState& state = grammar_.dfa_states[static_cast<std::size_t>(dfa)];
        if (state.accept_symbol >= 0) {
            accept_dfa = dfa;
            accept_length = length;
        }
        const DfaEdge* edge = find_edge(state, text_[position_ + length]);
        if (edge == nullptr) break;
        dfa = edge->target_state;
        ++length;
    }

    const int final_accept = grammar_.dfa_states[static_cast<std::size_t>(dfa)].accept_symbol;
    if (final_accept >= 0) return {final_accept, consume(length)};
    if (accept_dfa >= 0) {
        return {grammar_.dfa_states[static_cast<std::size_t>(accept_dfa)].accept_symbol,
                consume(accept_length)};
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
