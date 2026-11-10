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
          state_(grammar.initial_lalr_state), start_state_(grammar.initial_lalr_state) {}

    /// Feeds a terminal. The token is moved onto the stack only on Shift/Goto;
    /// on SyntaxError/Accept the caller keeps ownership.
    [[nodiscard]] FeedResult feed(std::unique_ptr<Token>& input);

    [[nodiscard]] int state() const noexcept { return state_; }

    /// LALR state stack (bottom to top, ending with the current state) as it was when the last feed() started,
    /// i.e. before that token triggered any reductions.
    [[nodiscard]] std::vector<int> error_stack() const;

    /// Dry run: would terminal `symbol` be accepted from this state stack? Works on a copy of `states`
    /// (bottom to top); only states are needed, no tokens.
    [[nodiscard]] static bool accepts(const Grammar& grammar, const std::vector<int>& states, int symbol);

    /// Number of entries on the parse stack.
    [[nodiscard]] std::size_t height() const noexcept { return stack_.size(); }

    /// Dry run: would terminal `symbol` be accepted if the stack were cut to `height` entries? Reductions are
    /// followed on a virtual stack; nothing is changed.
    [[nodiscard]] bool accepts_at(std::size_t height, int symbol) const;

    /// Pops the parse stack down to `height` entries (the discarded tokens are freed).
    void truncate(std::size_t height);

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
    void journal_pop();

    std::vector<StackEntry> stack_;
    // Journal for exact error reporting: while one token is fed, every pop below the stack height that
    // existed when feed() started is remembered (low_ = lowest height reached).
    int start_state_;
    std::size_t low_{0};
    std::vector<int> journal_;
};

}  // namespace kessels::gold
