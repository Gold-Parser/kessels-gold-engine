#include "real_simple_visitor.hpp"

#include <cctype>
#include <cerrno>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <istream>
#include <ostream>

#include "kessels/gold/utf16_text.hpp"

namespace simple {

using namespace SimpleAst;

namespace {

std::string lower(std::string text) {
    for (char& c : text) {
        if (c >= 'A' && c <= 'Z') c = static_cast<char>(c - 'A' + 'a');
    }
    return text;
}

std::string utf8(const std::u16string& text) { return kessels::gold::utf16_to_utf8(text); }

/// Parses the whole text as a number (leading/trailing blanks allowed); false when it is not one.
bool parse_number(const std::string& text, double& out) {
    std::size_t begin = 0;
    std::size_t end = text.size();
    while (begin < end && std::isspace(static_cast<unsigned char>(text[begin]))) ++begin;
    while (end > begin && std::isspace(static_cast<unsigned char>(text[end - 1]))) --end;
    if (begin == end) return false;
    const std::string body = text.substr(begin, end - begin);
    // Only plain decimal numbers: reject "inf", "nan" and hex floats that strtod would accept.
    for (const char c : body) {
        if (!(std::isdigit(static_cast<unsigned char>(c)) || c == '.' || c == '-' || c == '+' || c == 'e' || c == 'E')) {
            return false;
        }
    }
    char* tail = nullptr;
    errno = 0;
    const double value = std::strtod(body.c_str(), &tail);
    if (tail != body.c_str() + body.size() || errno == ERANGE) return false;
    out = value;
    return true;
}

[[noreturn]] void fail(const AstNode& at, const std::string& message) {
    throw RuntimeError(message, at.span.line, at.span.column);
}

}  // namespace

const AstNode& first_terminal(const AstNode& node) {
    const AstNode* current = &node;
    while (!current->children.empty()) current = current->children.front().get();
    return *current;
}

std::string to_text(const Value& value) {
    if (const auto* text = std::get_if<std::string>(&value)) return *text;
    if (const auto* flag = std::get_if<bool>(&value)) return *flag ? "True" : "False";
    const double number = std::get<double>(value);
    if (std::isnan(number)) return "NaN";
    if (std::isinf(number)) return number < 0 ? "-Infinity" : "Infinity";
    if (number == std::floor(number) && std::fabs(number) < 1e15) {
        char whole[32];
        std::snprintf(whole, sizeof whole, "%.0f", number);
        return std::string(whole) == "-0" ? "0" : whole;
    }
    char buffer[48];
    std::snprintf(buffer, sizeof buffer, "%.12g", number);  // 12 digits hide binary noise such as 16.090000000000003
    return buffer;
}

RealSimpleVisitor::RealSimpleVisitor(std::istream& input, std::ostream& output) : input_(input), output_(output) {}

void RealSimpleVisitor::run(const AstNode& program) {
    stack_.clear();
    frames_.clear();
    program.accept(*this);
    if (observer_ != nullptr) observer_->program_finished();
}

void RealSimpleVisitor::assign_variable(const std::string& name, Value value) { variables_[lower(name)] = std::move(value); }

const Value* RealSimpleVisitor::variable(const std::string& name) const {
    const auto it = variables_.find(lower(name));
    return it == variables_.end() ? nullptr : &it->second;
}

// ------------------------------------------------------------------ helpers

Value RealSimpleVisitor::evaluate(const AstNode& expression) {
    const std::size_t depth = stack_.size();
    expression.accept(*this);
    if (stack_.size() != depth + 1) fail(first_terminal(expression), "internal error: expression left no single value");
    Value result = std::move(stack_.back());
    stack_.pop_back();
    return result;
}

bool RealSimpleVisitor::condition(const AstNode& expression) {
    const Value value = evaluate(expression);
    if (const auto* flag = std::get_if<bool>(&value)) return *flag;
    fail(first_terminal(expression), "the condition must be a comparison (True or False), not " + to_text(value));
}

double RealSimpleVisitor::number_of(const Value& value, const AstNode& at) const {
    if (const auto* number = std::get_if<double>(&value)) return *number;
    if (const auto* text = std::get_if<std::string>(&value)) {
        double parsed = 0;
        if (parse_number(*text, parsed)) return parsed;
        fail(first_terminal(at), "'" + *text + "' is not a number");
    }
    fail(first_terminal(at), "a True/False value is not a number");
}

/// Statements ::= Statement Statements | Statement. Iterative: a long program is a long right-leaning chain.
void RealSimpleVisitor::execute_statements(const AstNode& statements) {
    const AstNode* current = &statements;
    while (current != nullptr) {
        const AstNode& statement = *current->children.front();
        // A while reports itself before every test of its condition (see visit_Ast_Statement_While_Do_End).
        if (observer_ != nullptr && statement.rule() != Ast_Statement_While_Do_End::RULE) {
            observer_->before_statement(statement, frames_);
        }
        statement.accept(*this);
        current = current->children.size() > 1 ? current->children[1].get() : nullptr;
    }
}

void RealSimpleVisitor::binary_compare(const AstNode& node, Compare op) {
    const Value left = evaluate(*node.children[0]);
    const Value right = evaluate(*node.children[2]);
    int order = 0;  // <0, 0, >0
    double a = 0;
    double b = 0;
    const auto numeric = [](const Value& v, double& out) {
        if (const auto* number = std::get_if<double>(&v)) { out = *number; return true; }
        if (const auto* text = std::get_if<std::string>(&v)) return parse_number(*text, out);
        return false;
    };
    if (numeric(left, a) && numeric(right, b)) {
        order = a < b ? -1 : (a > b ? 1 : 0);
    } else {
        const int c = to_text(left).compare(to_text(right));
        order = c < 0 ? -1 : (c > 0 ? 1 : 0);
    }
    bool result = false;
    switch (op) {
        case Compare::Gt: result = order > 0; break;
        case Compare::Lt: result = order < 0; break;
        case Compare::Lteq: result = order <= 0; break;
        case Compare::Gteq: result = order >= 0; break;
        case Compare::Eqeq: result = order == 0; break;
        case Compare::Ltgt: result = order != 0; break;
    }
    stack_.emplace_back(result);
}

void RealSimpleVisitor::binary_arithmetic(const AstNode& node, char op) {
    const Value left = evaluate(*node.children[0]);
    const Value right = evaluate(*node.children[2]);
    const double a = number_of(left, *node.children[0]);
    const double b = number_of(right, *node.children[2]);
    switch (op) {
        case '+': stack_.emplace_back(a + b); break;
        case '-': stack_.emplace_back(a - b); break;
        case '*': stack_.emplace_back(a * b); break;
        default:
            if (b == 0) fail(*node.children[1], "division by zero");
            stack_.emplace_back(a / b);
            break;
    }
}

// ------------------------------------------------------------------ statements

void RealSimpleVisitor::visit_Ast_Statements(const Ast_Statements& node) { execute_statements(node); }
void RealSimpleVisitor::visit_Ast_Statements2(const Ast_Statements2& node) { execute_statements(node); }

// <Statement> ::= display <Expression>
void RealSimpleVisitor::visit_Ast_Statement_Display(const Ast_Statement_Display& node) {
    output_ << to_text(evaluate(*node.children[1])) << '\n';
}

// <Statement> ::= display <Expression> read Id
void RealSimpleVisitor::visit_Ast_Statement_Display_Read_Id(const Ast_Statement_Display_Read_Id& node) {
    output_ << to_text(evaluate(*node.children[1])) << '\n';
    output_.flush();
    std::string line;
    if (!std::getline(input_, line)) fail(*node.children[2], "no more input to read");
    if (!line.empty() && line.back() == '\r') line.pop_back();
    double number = 0;
    Value value = parse_number(line, number) ? Value(number) : Value(line);
    variables_[lower(utf8(node.children[3]->text()))] = std::move(value);
}

// <Statement> ::= assign Id '=' <Expression>
void RealSimpleVisitor::visit_Ast_Statement_Assign_Id_Eq(const Ast_Statement_Assign_Id_Eq& node) {
    Value value = evaluate(*node.children[3]);
    variables_[lower(utf8(node.children[1]->text()))] = std::move(value);
}

namespace {
/// Keeps the list of enclosing blocks right, also when a runtime error unwinds the stack.
struct FrameGuard {
    std::vector<const AstNode*>& frames;
    FrameGuard(std::vector<const AstNode*>& list, const AstNode* node) : frames(list) { frames.push_back(node); }
    ~FrameGuard() { frames.pop_back(); }
    FrameGuard(const FrameGuard&) = delete;
    FrameGuard& operator=(const FrameGuard&) = delete;
};
}  // namespace

// <Statement> ::= while <Expression> do <Statements> end
void RealSimpleVisitor::visit_Ast_Statement_While_Do_End(const Ast_Statement_While_Do_End& node) {
    while (true) {
        if (observer_ != nullptr) observer_->before_statement(node, frames_);
        if (!condition(*node.children[1])) break;
        const FrameGuard guard(frames_, &node);
        node.children[3]->accept(*this);
    }
}

// <Statement> ::= if <Expression> then <Statements> end
void RealSimpleVisitor::visit_Ast_Statement_If_Then_End(const Ast_Statement_If_Then_End& node) {
    if (!condition(*node.children[1])) return;
    const FrameGuard guard(frames_, &node);
    node.children[3]->accept(*this);
}

// <Statement> ::= if <Expression> then <Statements> else <Statements> end
void RealSimpleVisitor::visit_Ast_Statement_If_Then_Else_End(const Ast_Statement_If_Then_Else_End& node) {
    const bool taken = condition(*node.children[1]);
    const FrameGuard guard(frames_, &node);
    node.children[taken ? 3 : 5]->accept(*this);
}

// ------------------------------------------------------------------ expressions

void RealSimpleVisitor::visit_Ast_Expression_Gt(const Ast_Expression_Gt& node) { binary_compare(node, Compare::Gt); }
void RealSimpleVisitor::visit_Ast_Expression_Lt(const Ast_Expression_Lt& node) { binary_compare(node, Compare::Lt); }
void RealSimpleVisitor::visit_Ast_Expression_Lteq(const Ast_Expression_Lteq& node) { binary_compare(node, Compare::Lteq); }
void RealSimpleVisitor::visit_Ast_Expression_Gteq(const Ast_Expression_Gteq& node) { binary_compare(node, Compare::Gteq); }
void RealSimpleVisitor::visit_Ast_Expression_Eqeq(const Ast_Expression_Eqeq& node) { binary_compare(node, Compare::Eqeq); }
void RealSimpleVisitor::visit_Ast_Expression_Ltgt(const Ast_Expression_Ltgt& node) { binary_compare(node, Compare::Ltgt); }

void RealSimpleVisitor::visit_Ast_Add_Exp_Plus(const Ast_Add_Exp_Plus& node) { binary_arithmetic(node, '+'); }
void RealSimpleVisitor::visit_Ast_Add_Exp_Minus(const Ast_Add_Exp_Minus& node) { binary_arithmetic(node, '-'); }
void RealSimpleVisitor::visit_Ast_Mult_Exp_Times(const Ast_Mult_Exp_Times& node) { binary_arithmetic(node, '*'); }
void RealSimpleVisitor::visit_Ast_Mult_Exp_Div(const Ast_Mult_Exp_Div& node) { binary_arithmetic(node, '/'); }

// <Add Exp> ::= <Add Exp> '&' <Mult Exp>
void RealSimpleVisitor::visit_Ast_Add_Exp_Amp(const Ast_Add_Exp_Amp& node) {
    const Value left = evaluate(*node.children[0]);
    const Value right = evaluate(*node.children[2]);
    stack_.emplace_back(to_text(left) + to_text(right));
}

// <Negate Exp> ::= '-' <Value>
void RealSimpleVisitor::visit_Ast_Negate_Exp_Minus(const Ast_Negate_Exp_Minus& node) {
    const Value value = evaluate(*node.children[1]);
    stack_.emplace_back(-number_of(value, *node.children[1]));
}

// <Value> ::= Id
void RealSimpleVisitor::visit_Ast_Value_Id(const Ast_Value_Id& node) {
    const std::string name = utf8(node.children[0]->text());
    const auto it = variables_.find(lower(name));
    if (it == variables_.end()) fail(*node.children[0], "variable '" + name + "' has no value");
    stack_.push_back(it->second);
}

// <Value> ::= StringLiteral   (the token text includes the quotes)
void RealSimpleVisitor::visit_Ast_Value_Stringliteral(const Ast_Value_Stringliteral& node) {
    const std::string text = utf8(node.children[0]->text());
    stack_.emplace_back(text.size() >= 2 ? text.substr(1, text.size() - 2) : text);
}

// <Value> ::= NumberLiteral
void RealSimpleVisitor::visit_Ast_Value_Numberliteral(const Ast_Value_Numberliteral& node) {
    stack_.emplace_back(std::strtod(utf8(node.children[0]->text()).c_str(), nullptr));
}

}  // namespace simple
