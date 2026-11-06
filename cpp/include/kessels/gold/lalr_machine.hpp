// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#pragma once

#include <memory>
#include <vector>

#include "kessels/gold/flat_tables.hpp"
#include "kessels/gold/grammar.hpp"
#include "kessels/gold/parse_trace.hpp"
#include "kessels/gold/token.hpp"

namespace kessels::gold {

enum class FeedResult { Shift, Goto, Accept, SyntaxError };

/// LALR(1) state machine with its parse stack (ParseToken(), made iterative).
class LalrMachine {
public:
    LalrMachine(const Grammar& grammar, const FlatTables& tables, bool trim_reductions, ParseTrace* trace) noexcept
        : grammar_(grammar), tables_(tables), trim_reductions_(trim_reductions), trace_(trace),
          state_(grammar.initial_lalr_state) {}

    /// Feeds a terminal. The token is moved onto the stack only on Shift/Goto;
    /// on SyntaxError/Accept the caller keeps ownership.
    [[nodiscard]] FeedResult feed(std::unique_ptr<Token>& input);

    [[nodiscard]] int state() const noexcept { return state_; }
    /// Removes and returns the token on top of the stack (the parse root after Accept).
    [[nodiscard]] std::unique_ptr<Token> release_top() noexcept;

private:
    struct StackEntry {
        std::unique_ptr<Token> token;
        int state_before_shift;
    };

    [[nodiscard]] bool reduce(int rule_index, const Token& input);
    [[nodiscard]] bool step_non_terminal(std::unique_ptr<Token> token);

    const Grammar& grammar_;
    const FlatTables& tables_;
    bool trim_reductions_;
    ParseTrace* trace_;
    int state_;
    std::vector<StackEntry> stack_;
};

}  // namespace kessels::gold
