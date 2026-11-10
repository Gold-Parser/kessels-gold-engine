// Interactive debugger for the Simple interpreter: breakpoints, stepping, variables, watches.
#pragma once

#include <iosfwd>
#include <map>
#include <memory>
#include <optional>
#include <set>
#include <string>
#include <vector>

#include "kessels/gold/parser.hpp"
#include "real_simple_visitor.hpp"

namespace simple {

/// Thrown by the debugger to stop the run when the user types `quit`.
struct DebuggerQuit {};

/// Command-line debugger. It is an ExecutionObserver: the interpreter calls before_statement() before every
/// statement, and the debugger decides whether to stop there (start, breakpoint, watch, step/next/out) and then
/// reads commands until the user continues the run.
///
/// Commands are read from `commands` (normally stdin, which the program's `read` statements share), output goes
/// to `out`. Type `help` for the list.
class Debugger : public ExecutionObserver {
public:
    /// `source` are the lines of the program file (for listings); `program` is its AST.
    Debugger(const kessels::gold::Grammar& grammar, RealSimpleVisitor& visitor, std::istream& commands,
             std::ostream& out, std::vector<std::string> source, const SimpleAst::AstNode& program);

    void banner(const std::string& file_name);
    void before_statement(const SimpleAst::AstNode& statement,
                          const std::vector<const SimpleAst::AstNode*>& enclosing) override;
    void program_finished() override;
    /// After a runtime error: variables can still be inspected (print, vars, list, where).
    void post_mortem(const RuntimeError& error);

private:
    enum class Mode { Step, Next, Out, Continue };
    enum class State { Running, Stopped };  // Stopped = the program died with an error

    struct Expression {
        std::unique_ptr<SimpleAst::AstNode> root;      // keeps the tree alive
        const SimpleAst::AstNode* node{nullptr};       // the expression inside it
        std::string error;                             // set when the text is not a single expression
    };
    struct Breakpoint {
        int id{0};
        long line{0};
        bool temporary{false};
        std::string condition_text;
        Expression condition;
        int hits{0};
    };
    struct Watch {
        std::optional<Value> last;
    };

    // stopping
    bool should_stop(const SimpleAst::AstNode& statement, std::size_t depth, std::string& reason);
    void interact(const SimpleAst::AstNode* statement, State state);
    bool execute(const std::string& line, const SimpleAst::AstNode* statement, State state);
    void show_location(long line) const;

    // commands
    void cmd_break(const std::string& args, bool temporary, const SimpleAst::AstNode* statement);
    void cmd_delete(const std::string& args);
    void cmd_info(const std::string& args);
    void cmd_print(const std::string& args);
    void cmd_set(const std::string& args);
    void cmd_watch(const std::string& args);
    void cmd_unwatch(const std::string& args);
    void cmd_list(const std::string& args, long current);
    void cmd_where(const SimpleAst::AstNode* statement) const;
    void cmd_vars() const;
    void cmd_help() const;

    Expression parse_expression(const std::string& text) const;
    std::optional<Value> evaluate_text(const std::string& text);
    std::string source_line(long line) const;
    [[nodiscard]] std::string show(const Value& value) const;

    const kessels::gold::Grammar& grammar_;
    kessels::gold::Parser parser_;
    RealSimpleVisitor& visitor_;
    std::istream& commands_;
    std::ostream& out_;
    std::vector<std::string> source_;
    std::set<long> statement_lines_;

    std::vector<Breakpoint> breakpoints_;
    int next_breakpoint_id_{1};
    std::map<std::string, Watch> watches_;

    Mode mode_{Mode::Step};  // the run starts stopped at the first statement
    std::size_t target_depth_{0};
    int steps_left_{1};
    std::string last_command_;
    const std::vector<const SimpleAst::AstNode*>* enclosing_{nullptr};
};

}  // namespace simple
