// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#include "kessels/gold/flat_tables.hpp"

namespace kessels::gold {

FlatTables::FlatTables(const Grammar& grammar) : grammar_(grammar), symbol_count_(grammar.symbols.size()) {
    const std::size_t dfa_count = grammar.dfa_states.size();
    dfa_ascii_.assign(dfa_count * ascii_limit, -1);
    dfa_accept_.reserve(dfa_count);
    for (std::size_t state = 0; state < dfa_count; ++state) {
        const DfaState& source = grammar.dfa_states[state];
        dfa_accept_.push_back(source.accept_symbol);
        for (const DfaEdge& edge : source.edges) {  // first matching edge wins, like the scan
            for (char16_t unit = 0; unit < ascii_limit; ++unit) {
                std::int32_t& cell = dfa_ascii_[state * ascii_limit + unit];
                if (cell < 0 && edge.character_set.contains(unit)) cell = edge.target_state;
            }
        }
    }

    const std::size_t lalr_count = grammar.lalr_states.size();
    if (lalr_count * symbol_count_ <= max_dense_lalr_cells) {
        lalr_dense_.assign(lalr_count * symbol_count_, 0);
        for (std::size_t state = 0; state < lalr_count; ++state) {
            for (const LalrAction& action : grammar.lalr_states[state].actions) {
                std::int32_t& cell = lalr_dense_[state * symbol_count_ + static_cast<std::size_t>(action.entry)];
                if (cell == 0) cell = (action.target << 3) | static_cast<std::int32_t>(action.kind);  // first wins
            }
        }
    }
}

int FlatTables::dfa_next_slow(int state, char16_t unit) const noexcept {
    for (const DfaEdge& edge : grammar_.dfa_states[static_cast<std::size_t>(state)].edges) {
        if (edge.character_set.contains(unit)) return edge.target_state;
    }
    return -1;
}

FlatTables::Action FlatTables::lalr_action(int state, int symbol) const noexcept {
    if (!lalr_dense_.empty()) {
        const std::int32_t cell =
            lalr_dense_[static_cast<std::size_t>(state) * symbol_count_ + static_cast<std::size_t>(symbol)];
        if (cell == 0) return {};
        return {static_cast<ActionKind>(cell & 7), cell >> 3, true};
    }
    for (const LalrAction& action : grammar_.lalr_states[static_cast<std::size_t>(state)].actions) {
        if (action.entry == symbol) return {action.kind, action.target, true};
    }
    return {};
}

}  // namespace kessels::gold
