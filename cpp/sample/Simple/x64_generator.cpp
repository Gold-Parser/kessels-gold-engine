#include "x64_generator.hpp"

#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include "kessels/gold/utf16_text.hpp"
#include "real_simple_visitor.hpp"  // first_terminal

namespace simple {

using namespace SimpleAst;

namespace {

// Value tags of simple_rt.c
constexpr int kTagNumber = 1;
constexpr int kTagString = 2;

std::string utf8(const std::u16string& text) { return kessels::gold::utf16_to_utf8(text); }

std::string lower(std::string text) {
    for (char& c : text) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return text;
}

/// The text of a string for a .asciz directive: printable ASCII as is, everything else as octal escapes.
std::string asm_string(const std::string& text) {
    std::string out = "\"";
    for (const char raw : text) {
        const unsigned char c = static_cast<unsigned char>(raw);
        if (c >= 32 && c < 127 && c != '"' && c != '\\') {
            out += raw;
        } else {
            char octal[8];
            std::snprintf(octal, sizeof octal, "\\%03o", static_cast<unsigned>(c));
            out += octal;
        }
    }
    return out + "\"";
}

}  // namespace

X64Generator::X64Generator(Target target, std::string source_name, std::vector<std::string> source)
    : target_(target), source_name_(std::move(source_name)), source_(std::move(source)) {}

// ------------------------------------------------------------------ output helpers

void X64Generator::emit(const std::string& text) { code_ << "    " << text << '\n'; }
void X64Generator::label(const std::string& name) { code_ << name << ":\n"; }

std::string X64Generator::new_label(const char* prefix) { return prefix + std::to_string(label_counter_++); }

std::string X64Generator::arg_register(int index) const {
    static const char* const windows[] = {"rcx", "rdx", "r8", "r9"};
    static const char* const sysv[] = {"rdi", "rsi", "rdx", "rcx"};
    return target_ == Target::Windows ? windows[index] : sysv[index];
}

void X64Generator::address_into(int arg, const Operand& operand) {
    if (operand.kind == Operand::Kind::Temp) {
        emit("lea " + arg_register(arg) + ", [rbp-" + std::to_string(16 * (operand.slot + 1)) + "]");
    } else {
        label_into(arg, operand.label);
    }
}

void X64Generator::label_into(int arg, const std::string& symbol) {
    emit("lea " + arg_register(arg) + ", [rip+" + symbol + "]");
}

void X64Generator::call(const std::string& function) {
    emit("call " + function + (target_ == Target::Linux ? "@PLT" : ""));
}

// ------------------------------------------------------------------ data

std::string X64Generator::variable_label(const std::string& name) {
    const std::string symbol = "v_" + lower(name);  // names are case-insensitive; letters and digits only
    variables_.insert(symbol);
    return symbol;
}

std::string X64Generator::string_label(const std::string& text) {
    const auto it = strings_.find(text);
    if (it != strings_.end()) return it->second;
    const std::string symbol = ".Ls" + std::to_string(strings_.size());
    strings_[text] = symbol;
    string_defs_.push_back(symbol + ": .asciz " + asm_string(text));
    return symbol;
}

std::string X64Generator::value_constant(const std::string& key, const std::string& definition) {
    const auto it = constants_.find(key);
    if (it != constants_.end()) return it->second;
    const std::string symbol = ".Lk" + std::to_string(constants_.size());
    constants_[key] = symbol;
    constant_defs_.push_back(symbol + ":\n    " + definition);
    return symbol;
}

std::string X64Generator::position_record(const AstNode& first, const AstNode* second, const AstNode* third) {
    const AstNode* nodes[3] = {&first, second, third};
    int numbers[6] = {0, 0, 0, 0, 0, 0};
    for (int i = 0; i < 3; ++i) {
        if (nodes[i] == nullptr) continue;
        const Span& span = first_terminal(*nodes[i]).span;
        numbers[2 * i] = static_cast<int>(span.line);
        numbers[2 * i + 1] = static_cast<int>(span.column);
    }
    const auto key = std::make_tuple(numbers[0], numbers[1], numbers[2], numbers[3], numbers[4], numbers[5]);
    const auto it = positions_.find(key);
    if (it != positions_.end()) return it->second;
    const std::string symbol = ".Lp" + std::to_string(positions_.size());
    positions_[key] = symbol;
    std::string line = symbol + ": .long ";
    for (int i = 0; i < 6; ++i) line += (i ? "," : "") + std::to_string(numbers[i]);
    position_defs_.push_back(line);
    return symbol;
}

// ------------------------------------------------------------------ driver

std::string X64Generator::generate(const AstNode& program) {
    // Reset so one generator can be used twice.
    code_.str("");
    code_.clear();
    stack_.clear();
    variables_.clear();
    strings_.clear();
    constants_.clear();
    constant_defs_.clear();
    string_defs_.clear();
    positions_.clear();
    position_defs_.clear();
    temps_in_use_ = max_temps_ = label_counter_ = 0;

    label_into(0, string_label(source_name_));
    call("sv_init");
    program.accept(*this);

    const bool windows = target_ == Target::Windows;
    const int frame = 16 * max_temps_ + 32;  // temporaries, plus the 32 bytes of shadow space the Windows ABI needs
    std::ostringstream out;
    out << "# x86-64 assembly for " << source_name_ << ", written by simple --generate (" << (windows ? "Windows" : "Linux")
        << " target)\n"
        << "# Build: " << (windows ? "gcc program.s simple_rt.c -o program.exe" : "gcc program.s simple_rt.c -o program -lm")
        << "\n    .intel_syntax noprefix\n    .text\n    .globl main\nmain:\n"
        << "    push rbp\n    mov rbp, rsp\n    sub rsp, " << frame << '\n'
        << code_.str() << "    xor eax, eax\n    leave\n    ret\n\n";

    out << (windows ? "    .section .rdata,\"dr\"\n" : "    .section .rodata\n");
    for (const std::string& line : string_defs_) out << line << '\n';
    out << "    .balign 4\n";
    for (const std::string& line : position_defs_) out << line << '\n';

    out << "\n    .data\n    .balign 16\n";
    for (const std::string& line : constant_defs_) out << line << '\n';

    out << "\n    .bss\n    .balign 16\n";
    for (const std::string& symbol : variables_) out << symbol << ": .zero 16\n";

    if (!windows) out << "\n    .section .note.GNU-stack,\"\",@progbits\n";
    return out.str();
}

// ------------------------------------------------------------------ helpers of the visit methods

X64Generator::Operand X64Generator::new_temp() {
    Operand operand;
    operand.slot = temps_in_use_++;
    if (temps_in_use_ > max_temps_) max_temps_ = temps_in_use_;
    return operand;
}

X64Generator::Operand X64Generator::evaluate(const AstNode& expression) {
    const std::size_t depth = stack_.size();
    expression.accept(*this);
    if (stack_.size() != depth + 1) std::abort();  // a rule left no single operand: the visitor is incomplete
    Operand result = std::move(stack_.back());
    stack_.pop_back();
    return result;
}

void X64Generator::begin_statement(const AstNode& statement) {
    temps_in_use_ = 0;
    const long line = first_terminal(statement).span.line;
    std::string text = line >= 1 && static_cast<std::size_t>(line) <= source_.size() ? source_[static_cast<std::size_t>(line) - 1] : "";
    const std::size_t from = text.find_first_not_of(" \t");
    code_ << "    # line " << line << (from == std::string::npos ? "" : ": " + text.substr(from)) << '\n';
    call("sv_reset");  // temporary strings of the previous statement
}

void X64Generator::branch_if_false(const AstNode& condition, const std::string& target) {
    const Operand value = evaluate(condition);
    address_into(0, value);
    label_into(1, position_record(condition, nullptr, nullptr));
    call("sv_cond");
    emit("test eax, eax");
    emit("jz " + target);
}

void X64Generator::binary(const AstNode& node, const char* function, bool positions) {
    const Operand left = evaluate(*node.children[0]);
    const Operand right = evaluate(*node.children[2]);
    const Operand result = new_temp();
    address_into(0, result);
    address_into(1, left);
    address_into(2, right);
    if (positions) label_into(3, position_record(*node.children[0], node.children[2].get(), node.children[1].get()));
    call(function);
    stack_.push_back(result);
}

void X64Generator::statements(const AstNode& chain) {
    const AstNode* current = &chain;
    while (current != nullptr) {
        current->children.front()->accept(*this);
        current = current->children.size() > 1 ? current->children[1].get() : nullptr;
    }
}

// ------------------------------------------------------------------ statements

void X64Generator::visit_Ast_Statements(const Ast_Statements& node) { statements(node); }
void X64Generator::visit_Ast_Statements2(const Ast_Statements2& node) { statements(node); }

// <Statement> ::= display <Expression>
void X64Generator::visit_Ast_Statement_Display(const Ast_Statement_Display& node) {
    begin_statement(node);
    address_into(0, evaluate(*node.children[1]));
    call("sv_display");
}

// <Statement> ::= display <Expression> read Id
void X64Generator::visit_Ast_Statement_Display_Read_Id(const Ast_Statement_Display_Read_Id& node) {
    begin_statement(node);
    address_into(0, evaluate(*node.children[1]));
    call("sv_display");
    label_into(0, variable_label(utf8(node.children[3]->text())));
    label_into(1, position_record(*node.children[2], nullptr, nullptr));
    call("sv_read");
}

// <Statement> ::= assign Id '=' <Expression>
void X64Generator::visit_Ast_Statement_Assign_Id_Eq(const Ast_Statement_Assign_Id_Eq& node) {
    begin_statement(node);
    const Operand value = evaluate(*node.children[3]);
    label_into(0, variable_label(utf8(node.children[1]->text())));
    address_into(1, value);
    call("sv_assign");
}

// <Statement> ::= while <Expression> do <Statements> end
void X64Generator::visit_Ast_Statement_While_Do_End(const Ast_Statement_While_Do_End& node) {
    const std::string top = new_label(".Lwhile");
    const std::string end = new_label(".Lendwhile");
    label(top);
    begin_statement(node);
    branch_if_false(*node.children[1], end);
    node.children[3]->accept(*this);
    emit("jmp " + top);
    label(end);
}

// <Statement> ::= if <Expression> then <Statements> end
void X64Generator::visit_Ast_Statement_If_Then_End(const Ast_Statement_If_Then_End& node) {
    const std::string end = new_label(".Lendif");
    begin_statement(node);
    branch_if_false(*node.children[1], end);
    node.children[3]->accept(*this);
    label(end);
}

// <Statement> ::= if <Expression> then <Statements> else <Statements> end
void X64Generator::visit_Ast_Statement_If_Then_Else_End(const Ast_Statement_If_Then_Else_End& node) {
    const std::string otherwise = new_label(".Lelse");
    const std::string end = new_label(".Lendif");
    begin_statement(node);
    branch_if_false(*node.children[1], otherwise);
    node.children[3]->accept(*this);
    emit("jmp " + end);
    label(otherwise);
    node.children[5]->accept(*this);
    label(end);
}

// ------------------------------------------------------------------ expressions

void X64Generator::visit_Ast_Expression_Gt(const Ast_Expression_Gt& node) { binary(node, "sv_gt", false); }
void X64Generator::visit_Ast_Expression_Lt(const Ast_Expression_Lt& node) { binary(node, "sv_lt", false); }
void X64Generator::visit_Ast_Expression_Lteq(const Ast_Expression_Lteq& node) { binary(node, "sv_le", false); }
void X64Generator::visit_Ast_Expression_Gteq(const Ast_Expression_Gteq& node) { binary(node, "sv_ge", false); }
void X64Generator::visit_Ast_Expression_Eqeq(const Ast_Expression_Eqeq& node) { binary(node, "sv_eq", false); }
void X64Generator::visit_Ast_Expression_Ltgt(const Ast_Expression_Ltgt& node) { binary(node, "sv_ne", false); }
void X64Generator::visit_Ast_Add_Exp_Plus(const Ast_Add_Exp_Plus& node) { binary(node, "sv_add", true); }
void X64Generator::visit_Ast_Add_Exp_Minus(const Ast_Add_Exp_Minus& node) { binary(node, "sv_sub", true); }
void X64Generator::visit_Ast_Add_Exp_Amp(const Ast_Add_Exp_Amp& node) { binary(node, "sv_cat", false); }
void X64Generator::visit_Ast_Mult_Exp_Times(const Ast_Mult_Exp_Times& node) { binary(node, "sv_mul", true); }
void X64Generator::visit_Ast_Mult_Exp_Div(const Ast_Mult_Exp_Div& node) { binary(node, "sv_div", true); }

// <Negate Exp> ::= '-' <Value>
void X64Generator::visit_Ast_Negate_Exp_Minus(const Ast_Negate_Exp_Minus& node) {
    const Operand value = evaluate(*node.children[1]);
    const Operand result = new_temp();
    address_into(0, result);
    address_into(1, value);
    label_into(2, position_record(*node.children[1], nullptr, nullptr));
    call("sv_neg");
    stack_.push_back(result);
}

// <Value> ::= Id : the operand is the variable itself; sv_need stops with the runtime error when it has no value
void X64Generator::visit_Ast_Value_Id(const Ast_Value_Id& node) {
    const std::string name = utf8(node.children[0]->text());
    Operand variable;
    variable.kind = Operand::Kind::Label;
    variable.label = variable_label(name);
    address_into(0, variable);
    label_into(1, position_record(*node.children[0], nullptr, nullptr));
    label_into(2, string_label(name));
    call("sv_need");
    stack_.push_back(variable);
}

// <Value> ::= StringLiteral   (the token text includes the quotes)
void X64Generator::visit_Ast_Value_Stringliteral(const Ast_Value_Stringliteral& node) {
    const std::string text = utf8(node.children[0]->text());
    const std::string body = text.size() >= 2 ? text.substr(1, text.size() - 2) : text;
    Operand constant;
    constant.kind = Operand::Kind::Label;
    constant.label = value_constant("s:" + body, ".quad " + std::to_string(kTagString) + ", " + string_label(body));
    stack_.push_back(constant);
}

// <Value> ::= NumberLiteral
void X64Generator::visit_Ast_Value_Numberliteral(const Ast_Value_Numberliteral& node) {
    const double number = std::strtod(utf8(node.children[0]->text()).c_str(), nullptr);
    std::uint64_t bits = 0;
    std::memcpy(&bits, &number, sizeof bits);
    char hex[32];
    std::snprintf(hex, sizeof hex, "0x%016llx", static_cast<unsigned long long>(bits));
    Operand constant;
    constant.kind = Operand::Kind::Label;
    constant.label = value_constant(std::string("n:") + hex, ".quad " + std::to_string(kTagNumber) + ", " + hex);
    stack_.push_back(constant);
}

}  // namespace simple
