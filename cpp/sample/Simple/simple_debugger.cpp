#include "simple_debugger.hpp"

#include <algorithm>
#include <cctype>
#include <iomanip>
#include <istream>
#include <ostream>
#include <sstream>

#include "kessels/gold/utf16_text.hpp"

namespace simple {

using namespace SimpleAst;

namespace {

std::string lower(std::string text) {
    for (char& c : text) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return text;
}

std::string trim(const std::string& text) {
    std::size_t begin = 0;
    std::size_t end = text.size();
    while (begin < end && std::isspace(static_cast<unsigned char>(text[begin]))) ++begin;
    while (end > begin && std::isspace(static_cast<unsigned char>(text[end - 1]))) --end;
    return text.substr(begin, end - begin);
}

/// "break 4" -> ("break", "4"); the command word is lower-cased.
std::pair<std::string, std::string> split_command(const std::string& line) {
    const std::string text = trim(line);
    const std::size_t space = text.find_first_of(" \t");
    if (space == std::string::npos) return {lower(text), ""};
    return {lower(text.substr(0, space)), trim(text.substr(space))};
}

bool parse_line_number(const std::string& text, long& out) {
    if (text.empty() || text.size() > 9) return false;
    for (const char c : text) {
        if (!std::isdigit(static_cast<unsigned char>(c))) return false;
    }
    out = std::stol(text);
    return out > 0;
}

const char* statement_kind(const AstNode& node) {
    switch (node.rule()) {
        case Ast_Statement_While_Do_End::RULE: return "while";
        case Ast_Statement_If_Then_End::RULE:
        case Ast_Statement_If_Then_Else_End::RULE: return "if";
        default: return "statement";
    }
}

}  // namespace

Debugger::Debugger(const kessels::gold::Grammar& grammar, RealSimpleVisitor& visitor, std::istream& commands,
                   std::ostream& out, std::vector<std::string> source, const AstNode& program)
    : grammar_(grammar), parser_(grammar), visitor_(visitor), commands_(commands), out_(out),
      source_(std::move(source)) {
    // The lines that hold a statement (breakpoints are moved to the next one of them).
    std::vector<const AstNode*> pending{&program};
    while (!pending.empty()) {
        const AstNode* node = pending.back();
        pending.pop_back();
        if (node->head() == Ast_Statement_Display::HEAD) statement_lines_.insert(first_terminal(*node).span.line);
        for (const auto& child : node->children) pending.push_back(child.get());
    }
}

void Debugger::banner(const std::string& file_name) {
    out_ << "Simple debugger for " << file_name << " - type 'help' for the commands.\n";
}

// ------------------------------------------------------------------ helpers

std::string Debugger::source_line(long line) const {
    return line >= 1 && static_cast<std::size_t>(line) <= source_.size() ? source_[static_cast<std::size_t>(line) - 1]
                                                                          : std::string();
}

std::string Debugger::show(const Value& value) const {
    if (std::holds_alternative<std::string>(value)) return "'" + std::get<std::string>(value) + "'";
    return to_text(value);
}

void Debugger::show_location(long line) const {
    out_ << "=> " << std::setw(3) << line << " | " << source_line(line) << '\n';
}

Debugger::Expression Debugger::parse_expression(const std::string& text) const {
    // The expression is parsed as the right-hand side of an assignment, so no extra grammar is needed.
    static const std::string prefix = "assign dbg = ";
    Expression result;
    kessels::gold::ParserOptions options;
    options.trim_reductions = false;
    const auto parsed = parser_.parse_string(kessels::gold::utf8_to_utf16(prefix + text), options);
    if (parsed.status != kessels::gold::ParseStatus::Accept || !parsed.token) {
        const long column = parsed.token ? parsed.token->column - static_cast<long>(prefix.size()) : 0;
        result.error = parsed.status == kessels::gold::ParseStatus::LexicalError ? "unexpected character" : "syntax error";
        result.error += column >= 1 ? " in the expression at column " + std::to_string(column)
                                    : (text.empty() ? ": an expression is needed" : " in the expression (unexpected end)");
        return result;
    }
    result.root = build_ast(*parsed.token);
    if (result.root->rule() != Ast_Statements2::RULE ||
        result.root->children[0]->rule() != Ast_Statement_Assign_Id_Eq::RULE) {
        result.root.reset();
        result.error = "that is not a single expression";
        return result;
    }
    result.node = result.root->children[0]->children[3].get();
    return result;
}

std::optional<Value> Debugger::evaluate_text(const std::string& text) {
    const Expression expression = parse_expression(text);
    if (!expression.node) {
        out_ << "error: " << expression.error << '\n';
        return std::nullopt;
    }
    try {
        return visitor_.evaluate_expression(*expression.node);
    } catch (const RuntimeError& error) {
        out_ << "error: " << error.what() << '\n';
        return std::nullopt;
    }
}

// ------------------------------------------------------------------ stopping

bool Debugger::should_stop(const AstNode& statement, std::size_t depth, std::string& reason) {
    const long line = first_terminal(statement).span.line;
    bool stop = false;

    // watches: a variable that changed since the last statement
    for (auto& [name, watch] : watches_) {
        const Value* now = visitor_.variable(name);
        const std::optional<Value> current = now ? std::optional<Value>(*now) : std::nullopt;
        if (current != watch.last) {
            reason += "Watch " + name + ": " + (watch.last ? show(*watch.last) : "(no value)") + " -> " +
                      (current ? show(*current) : "(no value)") + "\n";
            watch.last = current;
            stop = true;
        }
    }

    // breakpoints (temporary ones are removed when they are hit)
    for (std::size_t i = 0; i < breakpoints_.size(); ++i) {
        Breakpoint& bp = breakpoints_[i];
        if (bp.line != line) continue;
        if (bp.condition.node) {
            try {
                const Value value = visitor_.evaluate_expression(*bp.condition.node);
                if (!std::holds_alternative<bool>(value)) {
                    reason += "Condition of breakpoint " + std::to_string(bp.id) + " is not True/False: " + show(value) + "\n";
                } else if (!std::get<bool>(value)) {
                    continue;
                }
            } catch (const RuntimeError& error) {
                reason += "Error in the condition of breakpoint " + std::to_string(bp.id) + ": " + error.what() + "\n";
            }
        }
        ++bp.hits;
        reason += (bp.temporary ? "Temporary breakpoint " : "Breakpoint ") + std::to_string(bp.id) + ", line " +
                  std::to_string(line) + "\n";
        if (bp.temporary) {
            breakpoints_.erase(breakpoints_.begin() + static_cast<std::ptrdiff_t>(i));
            --i;
        }
        stop = true;
    }
    if (stop) return true;

    bool reached = false;
    switch (mode_) {
        case Mode::Step: reached = true; break;
        case Mode::Next: reached = depth <= target_depth_; break;
        case Mode::Out: reached = depth < target_depth_; break;
        case Mode::Continue: break;
    }
    if (!reached) return false;
    if (steps_left_ > 1) {  // "step 3": count this stop without pausing
        --steps_left_;
        target_depth_ = depth;
        return false;
    }
    return true;
}

void Debugger::before_statement(const AstNode& statement, const std::vector<const AstNode*>& enclosing) {
    std::string reason;
    if (!should_stop(statement, enclosing.size(), reason)) return;
    out_ << reason;
    enclosing_ = &enclosing;
    show_location(first_terminal(statement).span.line);
    interact(&statement, State::Running);
    enclosing_ = nullptr;
}

void Debugger::program_finished() {
    std::string reason;
    for (auto& [name, watch] : watches_) {  // a change made by the very last statement
        const Value* now = visitor_.variable(name);
        const std::optional<Value> current = now ? std::optional<Value>(*now) : std::nullopt;
        if (current != watch.last) {
            out_ << "Watch " << name << ": " << (watch.last ? show(*watch.last) : "(no value)") << " -> "
                 << (current ? show(*current) : "(no value)") << '\n';
            watch.last = current;
        }
    }
    out_ << "Program finished.\n";
}

void Debugger::post_mortem(const RuntimeError& error) {
    out_ << "The program stopped with an error at line " << error.line() << ": " << error.what()
         << "\nYou can still look at it (print, vars, list, where); 'quit' leaves.\n";
    show_location(error.line());
    interact(nullptr, State::Stopped);
}

void Debugger::interact(const AstNode* statement, State state) {
    while (true) {
        out_ << "(sdb) " << std::flush;
        std::string line;
        if (!std::getline(commands_, line)) {
            out_ << "\n";
            throw DebuggerQuit{};  // end of the command input
        }
        if (!line.empty() && line.back() == '\r') line.pop_back();
        if (trim(line).empty()) {
            if (last_command_.empty()) continue;
            line = last_command_;  // an empty line repeats the last step/next/out/continue
        }
        if (execute(line, statement, state)) return;
    }
}

/// Runs one command; true when the program should continue to run.
bool Debugger::execute(const std::string& line, const AstNode* statement, State state) {
    const auto [command, args] = split_command(line);
    const std::size_t depth = enclosing_ ? enclosing_->size() : 0;
    const long current = statement ? first_terminal(*statement).span.line : 0;

    const auto resume = [&](Mode mode) {
        if (state == State::Stopped) {
            out_ << "The program has ended; only print, vars, list, where and quit work now.\n";
            return false;
        }
        long count = 1;
        if (!args.empty() && (!parse_line_number(args, count) || mode == Mode::Continue)) {
            out_ << "usage: " << command << (mode == Mode::Continue ? "" : " [count]") << '\n';
            return false;
        }
        mode_ = mode;
        target_depth_ = depth;
        steps_left_ = static_cast<int>(count);
        last_command_ = line;
        return true;
    };

    if (command == "s" || command == "step") return resume(Mode::Step);
    if (command == "n" || command == "next") return resume(Mode::Next);
    if (command == "o" || command == "out" || command == "finish") return resume(Mode::Out);
    if (command == "c" || command == "continue") return resume(Mode::Continue);

    if (command == "b" || command == "break") cmd_break(args, false, statement);
    else if (command == "tb" || command == "tbreak") cmd_break(args, true, statement);
    else if (command == "d" || command == "delete") cmd_delete(args);
    else if (command == "i" || command == "info") cmd_info(args);
    else if (command == "p" || command == "print") cmd_print(args);
    else if (command == "set") cmd_set(args);
    else if (command == "w" || command == "watch") cmd_watch(args);
    else if (command == "unwatch") cmd_unwatch(args);
    else if (command == "l" || command == "list") cmd_list(args, current);
    else if (command == "bt" || command == "where") cmd_where(statement);
    else if (command == "v" || command == "vars") cmd_vars();
    else if (command == "h" || command == "help" || command == "?") cmd_help();
    else if (command == "q" || command == "quit") throw DebuggerQuit{};
    else out_ << "unknown command '" << command << "' - type 'help'\n";
    return false;
}

// ------------------------------------------------------------------ commands

void Debugger::cmd_break(const std::string& args, bool temporary, const AstNode* statement) {
    std::string line_text = args;
    std::string condition;
    const std::string low = lower(args);
    const std::size_t at_if = low.find(" if ");
    if (at_if != std::string::npos) {
        line_text = trim(args.substr(0, at_if));
        condition = trim(args.substr(at_if + 4));
    } else if (low.rfind("if ", 0) == 0) {  // "break if n == 3": at the current line
        line_text.clear();
        condition = trim(args.substr(3));
    }
    long line = 0;
    if (line_text.empty()) {
        if (!statement) { out_ << "usage: break LINE [if EXPRESSION]\n"; return; }
        line = first_terminal(*statement).span.line;
    } else if (!parse_line_number(line_text, line)) {
        out_ << "usage: break LINE [if EXPRESSION]\n";
        return;
    }
    const auto next = statement_lines_.lower_bound(line);
    if (next == statement_lines_.end()) {
        out_ << "no statement at or after line " << line << '\n';
        return;
    }
    Breakpoint bp;
    bp.id = next_breakpoint_id_;
    bp.line = *next;
    bp.temporary = temporary;
    if (!condition.empty()) {
        bp.condition = parse_expression(condition);
        if (!bp.condition.node) { out_ << "error: " << bp.condition.error << '\n'; return; }
        bp.condition_text = condition;
    }
    ++next_breakpoint_id_;
    out_ << (temporary ? "Temporary breakpoint " : "Breakpoint ") << bp.id << " at line " << bp.line;
    if (bp.line != line) out_ << " (line " << line << " has no statement)";
    if (!condition.empty()) out_ << ", only if " << condition;
    out_ << '\n';
    breakpoints_.push_back(std::move(bp));
}

void Debugger::cmd_delete(const std::string& args) {
    if (args.empty() || lower(args) == "all") {
        breakpoints_.clear();
        out_ << "All breakpoints deleted.\n";
        return;
    }
    long id = 0;
    if (!parse_line_number(args, id)) { out_ << "usage: delete [breakpoint-number | all]\n"; return; }
    const auto it = std::find_if(breakpoints_.begin(), breakpoints_.end(), [&](const Breakpoint& b) { return b.id == id; });
    if (it == breakpoints_.end()) { out_ << "no breakpoint " << id << '\n'; return; }
    breakpoints_.erase(it);
    out_ << "Breakpoint " << id << " deleted.\n";
}

void Debugger::cmd_info(const std::string& args) {
    const std::string what = lower(args);
    if (what == "break" || what == "breakpoints" || what == "b") {
        if (breakpoints_.empty()) out_ << "No breakpoints.\n";
        for (const Breakpoint& bp : breakpoints_) {
            out_ << bp.id << "  line " << bp.line << (bp.temporary ? "  (temporary)" : "");
            if (!bp.condition_text.empty()) out_ << "  if " << bp.condition_text;
            out_ << "  hit " << bp.hits << (bp.hits == 1 ? " time" : " times") << '\n';
        }
    } else if (what == "watch" || what == "watches") {
        if (watches_.empty()) out_ << "No watches.\n";
        for (const auto& [name, watch] : watches_) out_ << name << " = " << (watch.last ? show(*watch.last) : "(no value)") << '\n';
    } else if (what == "vars" || what == "variables") {
        cmd_vars();
    } else {
        out_ << "usage: info break | watch | vars\n";
    }
}

void Debugger::cmd_vars() const {
    if (visitor_.variables().empty()) out_ << "No variables yet.\n";
    for (const auto& [name, value] : visitor_.variables()) out_ << name << " = " << show(value) << '\n';
}

void Debugger::cmd_print(const std::string& args) {
    if (args.empty()) { out_ << "usage: print EXPRESSION\n"; return; }
    if (const auto value = evaluate_text(args)) out_ << show(*value) << '\n';
}

void Debugger::cmd_set(const std::string& args) {
    // "set x = expression" (the same syntax as assign)
    const std::size_t equals = args.find('=');
    const std::string name = equals == std::string::npos ? "" : trim(args.substr(0, equals));
    const bool valid = !name.empty() && std::isalpha(static_cast<unsigned char>(name[0])) &&
                       std::all_of(name.begin(), name.end(), [](char c) { return std::isalnum(static_cast<unsigned char>(c)) != 0; });
    if (!valid) { out_ << "usage: set NAME = EXPRESSION\n"; return; }
    if (const auto value = evaluate_text(args.substr(equals + 1))) {
        visitor_.assign_variable(name, *value);
        const auto watch = watches_.find(lower(name));
        if (watch != watches_.end()) watch->second.last = *value;  // a change made here is not a watch hit
        out_ << lower(name) << " = " << show(*value) << '\n';
    }
}

void Debugger::cmd_watch(const std::string& args) {
    const std::string name = lower(trim(args));
    const bool valid = !name.empty() && std::isalpha(static_cast<unsigned char>(name[0])) &&
                       std::all_of(name.begin(), name.end(), [](char c) { return std::isalnum(static_cast<unsigned char>(c)) != 0; });
    if (!valid) { out_ << "usage: watch VARIABLE\n"; return; }
    const Value* now = visitor_.variable(name);
    watches_[name].last = now ? std::optional<Value>(*now) : std::nullopt;
    out_ << "Watching " << name << " (the run stops when its value changes).\n";
}

void Debugger::cmd_unwatch(const std::string& args) {
    const std::string name = lower(trim(args));
    if (name == "all") { watches_.clear(); out_ << "No more watches.\n"; return; }
    out_ << (watches_.erase(name) ? "Stopped watching " + name + ".\n" : "not watching '" + name + "'\n");
}

void Debugger::cmd_list(const std::string& args, long current) {
    long centre = current;
    if (!args.empty() && !parse_line_number(args, centre)) { out_ << "usage: list [LINE]\n"; return; }
    if (centre < 1) centre = 1;
    const long first = std::max<long>(1, centre - 5);
    const long last = std::min<long>(static_cast<long>(source_.size()), centre + 5);
    if (first > last) { out_ << "no such line\n"; return; }
    std::set<long> marked;
    for (const Breakpoint& bp : breakpoints_) marked.insert(bp.line);
    for (long line = first; line <= last; ++line) {
        out_ << (line == current ? "=>" : "  ") << (marked.count(line) ? '*' : ' ') << std::setw(3) << line << " | "
             << source_line(line) << '\n';
    }
}

void Debugger::cmd_where(const AstNode* statement) const {
    if (statement) {
        const long line = first_terminal(*statement).span.line;
        out_ << "#0  " << statement_kind(*statement) << " at line " << line << ": " << trim(source_line(line)) << '\n';
    }
    const std::vector<const AstNode*>& frames = enclosing_ ? *enclosing_ : visitor_.frames();
    int number = 1;
    for (auto it = frames.rbegin(); it != frames.rend(); ++it, ++number) {
        const long line = first_terminal(**it).span.line;
        out_ << '#' << number << "  inside " << statement_kind(**it) << " at line " << line << ": " << trim(source_line(line)) << '\n';
    }
    if (!statement && frames.empty()) out_ << "(no enclosing blocks)\n";
}

void Debugger::cmd_help() const {
    out_ << "Running\n"
            "  step [N]      s   run the next statement (enters while/if bodies)\n"
            "  next [N]      n   like step, but a whole while/if counts as one statement\n"
            "  out           o   run until the current while/if body is left\n"
            "  continue      c   run until a breakpoint or watch is hit, or the program ends\n"
            "  (an empty line repeats the last of these)   quit  q   leave the debugger\n"
            "Breakpoints\n"
            "  break [LINE] [if EXPR]   b   stop before LINE (a line without a statement moves to the next one)\n"
            "  tbreak [LINE] [if EXPR]      same, removed after it is hit\n"
            "  delete [N | all]         d   info break   (list them)\n"
            "  watch VAR / unwatch VAR|all  stop when the value of VAR changes\n"
            "Looking and changing\n"
            "  print EXPR    p   evaluate an expression, e.g. print n * 2 + 1\n"
            "  set VAR = EXPR    change a variable          vars   v   all variables\n"
            "  list [LINE]   l   source around the current line (* marks breakpoints)\n"
            "  where         bt  the while/if blocks around the current statement\n"
            "Note: the program's `read` statements take their input from the same keyboard input as these commands.\n";
}

}  // namespace simple
