// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#include "kessels/gold/lalr_machine.hpp"

#include "kessels/gold/detail/line_builder.hpp"

namespace kessels::gold {

using detail::trace_line;

std::vector<int> LalrMachine::error_stack() const {
    std::vector<int> states;
    states.reserve(low_ + journal_.size() + 1);
    for (std::size_t i = 0; i < low_; ++i) states.push_back(stack_[i].state_before_shift);
    states.insert(states.end(), journal_.rbegin(), journal_.rend());
    states.push_back(start_state_);
    return states;
}

namespace {
const LalrAction* find_action(const Grammar& grammar, int state, int symbol) {
    for (const LalrAction& action : grammar.lalr_states[static_cast<std::size_t>(state)].actions) {
        if (action.entry == symbol) return &action;
    }
    return nullptr;
}
}  // namespace

bool LalrMachine::accepts(const Grammar& grammar, const std::vector<int>& states, int symbol) {
    std::vector<int> stack = states;
    for (int guard = 0; guard < 10000; ++guard) {  // guards against cyclic (malformed) tables
        const LalrAction* action = find_action(grammar, stack.back(), symbol);
        if (action == nullptr) return false;
        if (action->kind != ActionKind::Reduce) return true;  // shift or accept
        const Rule& rule = grammar.rules[static_cast<std::size_t>(action->target)];
        const std::size_t count = rule.symbols.size();
        if (stack.size() <= count) return false;
        stack.resize(stack.size() - count);
        const LalrAction* go = find_action(grammar, stack.back(), rule.head);
        if (go == nullptr || (go->kind != ActionKind::Shift && go->kind != ActionKind::Goto)) return false;
        stack.push_back(go->target);
    }
    return false;
}

bool LalrMachine::accepts_at(std::size_t height, int symbol) const {
    const std::size_t now = stack_.size();
    const auto state_at = [&](std::size_t i) { return i < now ? stack_[i].state_before_shift : state_; };
    std::size_t base = height;
    std::vector<int> extra;
    for (int guard = 0; guard < 10000; ++guard) {  // guards against cyclic (malformed) tables
        const int top = extra.empty() ? state_at(base) : extra.back();
        const FlatTables::Action action = tables_.lalr_action(top, symbol);
        if (!action.found) return false;
        if (action.kind != ActionKind::Reduce) return true;  // shift or accept
        const Rule& rule = grammar_.rules[static_cast<std::size_t>(action.target)];
        std::size_t pops = rule.symbols.size();
        while (pops > 0 && !extra.empty()) {
            extra.pop_back();
            --pops;
        }
        if (pops > base) return false;
        base -= pops;
        const FlatTables::Action go = tables_.lalr_action(extra.empty() ? state_at(base) : extra.back(), rule.head);
        if (!go.found || (go.kind != ActionKind::Shift && go.kind != ActionKind::Goto)) return false;
        extra.push_back(go.target);
    }
    return false;
}

void LalrMachine::truncate(std::size_t height) {
    if (height < stack_.size()) {
        state_ = stack_[height].state_before_shift;
        stack_.erase(stack_.begin() + static_cast<std::ptrdiff_t>(height), stack_.end());
    }
}

/// Remembers the state of the entry about to be popped when it lies below the lowest height reached so far.
void LalrMachine::journal_pop() {
    if (stack_.size() <= low_) {
        low_ = stack_.size() - 1;
        journal_.push_back(stack_.back().state_before_shift);
    }
}

FeedResult LalrMachine::feed(std::unique_ptr<Token>& input) {
    start_state_ = state_;
    low_ = stack_.size();
    journal_.clear();
    const auto name_of = [this](int symbol) -> std::u16string_view {
        return grammar_.symbols[static_cast<std::size_t>(symbol)].name;
    };
    (void)name_of;
    for (;;) {
        const FlatTables::Action action = tables_.lalr_action(state_, input->symbol);
        if (!action.found) {
            trace_line(trace_, u"LALR Syntax error: symbol ", input->symbol,
                       u" not found in LALR table ", state_, u".");
            return FeedResult::SyntaxError;
        }
        switch (action.kind) {
            case ActionKind::Accept:
                trace_line(trace_, u"LALR Accept: Target=", action.target);
                return FeedResult::Accept;
            case ActionKind::Shift:
            case ActionKind::Goto: {
                const bool is_shift = action.kind == ActionKind::Shift;
                const int previous = state_;
                state_ = action.target;
                trace_line(trace_, is_shift ? u"LALR Shift: Lalr=" : u"LALR Goto: Lalr=", state_);
                stack_.push_back({std::move(input), previous});
                return is_shift ? FeedResult::Shift : FeedResult::Goto;
            }
            case ActionKind::Reduce:
                if (!reduce(action.target, *input)) return FeedResult::SyntaxError;
                break;
        }
    }
}

bool LalrMachine::reduce(int rule_index, const Token& input) {
    const Rule& rule = grammar_.rules[static_cast<std::size_t>(rule_index)];
    const auto symbol_name = [this](int symbol) -> std::u16string_view {
        return grammar_.symbols[static_cast<std::size_t>(symbol)].name;
    };
    trace_line(trace_, u"LALR Reduce: Lalr=", state_, u" TargetRule=", symbol_name(rule.head), u"[",
               rule.head, u"] ==> ", rule.description);

    const std::size_t count = rule.symbols.size();
    if (trim_reductions_ && count == 1 &&
        grammar_.symbols[static_cast<std::size_t>(rule.symbols[0])].kind == SymbolKind::NonTerminal) {
        trace_line(trace_, u"LALR TrimReduction.");
        if (stack_.empty()) return false;
        journal_pop();
        StackEntry top = std::move(stack_.back());
        stack_.pop_back();
        state_ = top.state_before_shift;
        top.token->symbol = rule.head;  // keeps its ReductionRule and children
        return step_non_terminal(std::move(top.token));
    }

    if (stack_.size() < count) return false;
    auto reduction = std::make_unique<Token>();
    reduction->reduction_rule = rule_index;
    reduction->symbol = rule.head;
    reduction->line = reduction->end_line = input.line;
    reduction->column = reduction->end_column = input.column;
    reduction->offset = reduction->end_offset = input.offset;
    reduction->children.resize(count);

    for (std::size_t i = count; i > 0; --i) {
        journal_pop();
        StackEntry entry = std::move(stack_.back());
        stack_.pop_back();
        const Token& popped = *entry.token;
        const int rule_symbol = rule.symbols[i - 1];
        if (trace_ != nullptr) {
            if (popped.data) {
                trace_line(trace_, u"  + Symbol=", symbol_name(popped.symbol), u"[", popped.symbol,
                           u"] RuleSymbol=", symbol_name(rule_symbol), u"[", rule_symbol, u"] Value='",
                           *popped.data, u"' Lalr=", entry.state_before_shift);
            } else {
                trace_line(trace_, u"  + Symbol=", symbol_name(popped.symbol), u"[", popped.symbol,
                           u"] RuleSymbol=", symbol_name(rule_symbol), u"[", rule_symbol, u"] Lalr=",
                           entry.state_before_shift);
            }
        }
        state_ = entry.state_before_shift;
        if (i == count) {
            reduction->end_line = popped.end_line;
            reduction->end_column = popped.end_column;
            reduction->end_offset = popped.end_offset;
        }
        reduction->line = popped.line;
        reduction->column = popped.column;
        reduction->offset = popped.offset;
        reduction->children[i - 1] = std::move(entry.token);
    }

    trace_line(trace_, u"Calling Lalr 1: Lalr=", state_, u" Symbol=", symbol_name(rule.head), u"[",
               rule.head, u"]");
    if (!step_non_terminal(std::move(reduction))) return false;
    trace_line(trace_, u"Calling Lalr 2: Lalr=", state_, u" Symbol=", symbol_name(input.symbol), u"[",
               input.symbol, u"]");
    return true;
}

bool LalrMachine::step_non_terminal(std::unique_ptr<Token> token) {
    const FlatTables::Action action = tables_.lalr_action(state_, token->symbol);
    if (!action.found || (action.kind != ActionKind::Goto && action.kind != ActionKind::Shift)) {
        return false;  // corrupt tables
    }
    const int previous = state_;
    state_ = action.target;
    trace_line(trace_, action.kind == ActionKind::Goto ? u"LALR Goto: Lalr=" : u"LALR Shift: Lalr=", state_);
    stack_.push_back({std::move(token), previous});
    return true;
}

std::unique_ptr<Token> LalrMachine::release_top() noexcept {
    if (stack_.empty()) return nullptr;
    std::unique_ptr<Token> token = std::move(stack_.back().token);
    stack_.pop_back();
    return token;
}

}  // namespace kessels::gold
