// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#pragma once

#include <initializer_list>
#include <string>
#include <vector>

#include "kessels/gold/types.hpp"

namespace kessels::gold {

/// Sorted set of UTF-16 code units (replaces FindChar()'s wchar_t* + count).
class CharSet {
public:
    CharSet() = default;
    explicit CharSet(std::u16string chars);

    /// Builds a set from UTF-16 code units in any order (as written by the GOLD grammar template).
    [[nodiscard]] static CharSet from_units(std::initializer_list<char16_t> units) {
        return CharSet(std::u16string(units.begin(), units.end()));
    }

    /// Linear scan below 11 entries, binary search otherwise.
    [[nodiscard]] bool contains(char16_t ch) const noexcept;
    [[nodiscard]] std::size_t size() const noexcept { return chars_.size(); }

private:
    std::u16string chars_;
};

struct Symbol {
    SymbolKind kind{SymbolKind::Terminal};
    std::u16string name;
};

struct DfaEdge {
    int target_state{0};
    CharSet character_set;
};

struct DfaState {
    int accept_symbol{-1};  ///< -1 = not accepting, else index into Grammar::symbols.
    std::vector<DfaEdge> edges;
};

struct Rule {
    int head{0};
    std::vector<int> symbols;
    std::u16string description;
};

struct LalrAction {
    int entry{0};  ///< Index into Grammar::symbols.
    ActionKind kind{ActionKind::Shift};
    int target{0};  ///< LALR state (Shift/Goto) or rule index (Reduce).
};

struct LalrState {
    std::vector<LalrAction> actions;
};

/// Immutable grammar tables. Passed to the parser instead of a global.
struct Grammar {
    bool case_sensitive{true};  ///< Kept for parity; the engine does not use it.
    int initial_symbol{0};
    int initial_dfa_state{0};
    int initial_lalr_state{0};
    std::vector<Symbol> symbols;
    std::vector<Rule> rules;
    std::vector<DfaState> dfa_states;
    std::vector<LalrState> lalr_states;
};

}  // namespace kessels::gold
