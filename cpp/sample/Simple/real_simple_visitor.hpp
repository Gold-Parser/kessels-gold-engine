// A real interpreter for the "Simple" grammar, written as a visitor over the typed AST (Simple_ast.hpp).
#pragma once

#include <cstddef>
#include <iosfwd>
#include <map>
#include <stdexcept>
#include <string>
#include <variant>
#include <vector>

#include "Simple_ast.hpp"

namespace simple {

/// A runtime error with the position of the offending node (1-based line and column).
class RuntimeError : public std::runtime_error {
public:
    RuntimeError(const std::string& message, long line, long column)
        : std::runtime_error(message), line_(line), column_(column) {}
    [[nodiscard]] long line() const noexcept { return line_; }
    [[nodiscard]] long column() const noexcept { return column_; }

private:
    long line_;
    long column_;
};

/// A value of the language: a number, a string or a boolean (the result of a comparison).
using Value = std::variant<double, std::string, bool>;

/// Called by the interpreter while it runs; a debugger implements this (see simple_debugger.hpp).
class ExecutionObserver {
public:
    virtual ~ExecutionObserver() = default;
    /// Before a statement runs. A `while` is reported before every test of its condition (so once per
    /// iteration). `enclosing` holds the `while`/`if` statements around it, outermost first.
    virtual void before_statement(const SimpleAst::AstNode& statement,
                                  const std::vector<const SimpleAst::AstNode*>& enclosing) = 0;
    /// The program ended normally.
    virtual void program_finished() {}
};

/// The first terminal at or below a node: gives positions (line, column) for rule nodes.
const SimpleAst::AstNode& first_terminal(const SimpleAst::AstNode& node);

/// Executes a parse tree.
///
/// Statements are executed by the visit methods; expressions leave their result on an operand stack
/// (the AstVisitor methods return void). Variable names are case-insensitive, like the grammar.
///
/// Language rules:
///  - `display e`          prints the value of e and a newline.
///  - `display e read v`   prints e and a newline, then reads a line from the input into v. A line that is a
///                         number is stored as a number, anything else as a string.
///  - `assign v = e`       creates or changes a variable.
///  - `if` / `while`       the condition must be a boolean (a comparison).
///  - `&`                  joins the text of two values.
///  - `+ - * / unary -`    arithmetic; strings that look like numbers are accepted.
///  - comparisons          numbers (or number-like strings) compare as numbers, otherwise as text (case-sensitive).
class RealSimpleVisitor : public SimpleAst::AstVisitor {
public:
    RealSimpleVisitor(std::istream& input, std::ostream& output);

    /// Runs the program. @throws RuntimeError
    void run(const SimpleAst::AstNode& program);

    /// Debugger support: observer (may be null), expression evaluation, variables, enclosing blocks.
    void set_observer(ExecutionObserver* observer) { observer_ = observer; }
    Value evaluate_expression(const SimpleAst::AstNode& expression) { return evaluate(expression); }
    void assign_variable(const std::string& name, Value value);
    [[nodiscard]] const std::map<std::string, Value>& variables() const { return variables_; }
    [[nodiscard]] const std::vector<const SimpleAst::AstNode*>& frames() const { return frames_; }

    /// Value of a variable (for tests); nullptr when it does not exist.
    [[nodiscard]] const Value* variable(const std::string& name) const;

    // --- statements ---
    void visit_Ast_Statements(const SimpleAst::Ast_Statements& node) override;
    void visit_Ast_Statements2(const SimpleAst::Ast_Statements2& node) override;
    void visit_Ast_Statement_Display(const SimpleAst::Ast_Statement_Display& node) override;
    void visit_Ast_Statement_Display_Read_Id(const SimpleAst::Ast_Statement_Display_Read_Id& node) override;
    void visit_Ast_Statement_Assign_Id_Eq(const SimpleAst::Ast_Statement_Assign_Id_Eq& node) override;
    void visit_Ast_Statement_While_Do_End(const SimpleAst::Ast_Statement_While_Do_End& node) override;
    void visit_Ast_Statement_If_Then_End(const SimpleAst::Ast_Statement_If_Then_End& node) override;
    void visit_Ast_Statement_If_Then_Else_End(const SimpleAst::Ast_Statement_If_Then_Else_End& node) override;

    // --- expressions ---
    void visit_Ast_Expression_Gt(const SimpleAst::Ast_Expression_Gt& node) override;
    void visit_Ast_Expression_Lt(const SimpleAst::Ast_Expression_Lt& node) override;
    void visit_Ast_Expression_Lteq(const SimpleAst::Ast_Expression_Lteq& node) override;
    void visit_Ast_Expression_Gteq(const SimpleAst::Ast_Expression_Gteq& node) override;
    void visit_Ast_Expression_Eqeq(const SimpleAst::Ast_Expression_Eqeq& node) override;
    void visit_Ast_Expression_Ltgt(const SimpleAst::Ast_Expression_Ltgt& node) override;
    void visit_Ast_Add_Exp_Plus(const SimpleAst::Ast_Add_Exp_Plus& node) override;
    void visit_Ast_Add_Exp_Minus(const SimpleAst::Ast_Add_Exp_Minus& node) override;
    void visit_Ast_Add_Exp_Amp(const SimpleAst::Ast_Add_Exp_Amp& node) override;
    void visit_Ast_Mult_Exp_Times(const SimpleAst::Ast_Mult_Exp_Times& node) override;
    void visit_Ast_Mult_Exp_Div(const SimpleAst::Ast_Mult_Exp_Div& node) override;
    void visit_Ast_Negate_Exp_Minus(const SimpleAst::Ast_Negate_Exp_Minus& node) override;
    void visit_Ast_Value_Id(const SimpleAst::Ast_Value_Id& node) override;
    void visit_Ast_Value_Stringliteral(const SimpleAst::Ast_Value_Stringliteral& node) override;
    void visit_Ast_Value_Numberliteral(const SimpleAst::Ast_Value_Numberliteral& node) override;
    // Expression ::= Add Exp, Add Exp ::= Mult Exp, ... and Value ::= '(' Expression ')' keep the default
    // behaviour: visiting the children leaves exactly one value on the stack.

private:
    enum class Compare { Gt, Lt, Lteq, Gteq, Eqeq, Ltgt };

    Value evaluate(const SimpleAst::AstNode& expression);
    bool condition(const SimpleAst::AstNode& expression);
    void execute_statements(const SimpleAst::AstNode& statements);
    void binary_compare(const SimpleAst::AstNode& node, Compare op);
    void binary_arithmetic(const SimpleAst::AstNode& node, char op);
    double number_of(const Value& value, const SimpleAst::AstNode& at) const;

    std::istream& input_;
    std::ostream& output_;
    std::map<std::string, Value> variables_;
    std::vector<Value> stack_;
    std::vector<const SimpleAst::AstNode*> frames_;  ///< enclosing while/if statements, outermost first
    ExecutionObserver* observer_{nullptr};
};

/// Text of a value, as `display` prints it (numbers without trailing zeros, booleans as True/False).
std::string to_text(const Value& value);

}  // namespace simple
