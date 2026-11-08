// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#pragma once

#include <cstddef>
#include <cstdint>
#include <vector>

#include "kessels/gold/grammar.hpp"

namespace kessels::gold {

/// Cache-friendly copy of the DFA and LALR tables, compiled once from a Grammar (see docs/PERFORMANCE.md).
/// The public Grammar types stay the source of truth; lookups give exactly the same answers as scanning them.
class FlatTables {
public:
    /// Dense LALR tables are used up to this many (state x symbol) cells; bigger grammars scan the action lists.
    static constexpr std::size_t max_dense_lalr_cells = 4'000'000;
    static constexpr char16_t ascii_limit = 256;

    explicit FlatTables(const Grammar& grammar);

    /// Next DFA state for a code unit, or -1. Code units below 256 use the table, others scan the edges.
    [[nodiscard]] int dfa_next(int state, char16_t unit) const noexcept {
        if (unit < ascii_limit) return dfa_ascii_[static_cast<std::size_t>(state) * ascii_limit + unit];
        return dfa_next_slow(state, unit);
    }

    /// The grammar these tables were compiled from.
    [[nodiscard]] const Grammar& grammar() const noexcept { return grammar_; }

    [[nodiscard]] int initial_dfa_state() const noexcept { return grammar_.initial_dfa_state; }
    [[nodiscard]] int dfa_accept(int state) const noexcept { return dfa_accept_[static_cast<std::size_t>(state)]; }

    struct Action {
        ActionKind kind{ActionKind::Shift};
        int target{0};
        bool found{false};
    };

    /// First action of `state` for `symbol` (same answer as LalrState::actions scanned in order).
    [[nodiscard]] Action lalr_action(int state, int symbol) const noexcept;

private:
    [[nodiscard]] int dfa_next_slow(int state, char16_t unit) const noexcept;

    const Grammar& grammar_;
    std::vector<std::int32_t> dfa_ascii_;
    std::vector<std::int32_t> dfa_accept_;
    std::size_t symbol_count_;
    std::vector<std::int32_t> lalr_dense_;  ///< (target << 3) | kind, 0 = no action. Empty when too large.
};

}  // namespace kessels::gold
