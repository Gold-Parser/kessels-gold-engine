// A visitor over the typed AST that writes x86-64 assembly (GNU as, Intel syntax) for a Simple program.
#pragma once

#include <cstdint>
#include <map>
#include <set>
#include <sstream>
#include <string>
#include <tuple>
#include <vector>

#include "Simple_ast.hpp"

namespace simple {

/// Which calling convention and object format the assembly is written for.
enum class Target {
    Linux,    ///< System V ABI, ELF:  gcc program.s simple_rt.c -o program
    Windows,  ///< Microsoft x64 ABI, COFF (MinGW-w64): gcc program.s simple_rt.c -o program.exe
};

/// Generates assembly for one program.
///
/// Values are 16-byte records (tag + payload). Variables live in .bss, literals in .data and the temporaries of an
/// expression in the stack frame; every operation is a call of a function of simple_rt.c with pointers to those
/// records (so the code is identical for both ABIs apart from the argument registers and the frame's shadow space).
/// Control flow (while/if) is compiled to labels and jumps.
class X64Generator : public SimpleAst::AstVisitor {
public:
    /// `source_name` is what runtime errors call the file; `source` (optional) gives the listing's comments.
    X64Generator(Target target, std::string source_name, std::vector<std::string> source = {});

    /// The complete assembly text of the program.
    std::string generate(const SimpleAst::AstNode& program);

    // statements
    void visit_Ast_Statements(const SimpleAst::Ast_Statements& node) override;
    void visit_Ast_Statements2(const SimpleAst::Ast_Statements2& node) override;
    void visit_Ast_Statement_Display(const SimpleAst::Ast_Statement_Display& node) override;
    void visit_Ast_Statement_Display_Read_Id(const SimpleAst::Ast_Statement_Display_Read_Id& node) override;
    void visit_Ast_Statement_Assign_Id_Eq(const SimpleAst::Ast_Statement_Assign_Id_Eq& node) override;
    void visit_Ast_Statement_While_Do_End(const SimpleAst::Ast_Statement_While_Do_End& node) override;
    void visit_Ast_Statement_If_Then_End(const SimpleAst::Ast_Statement_If_Then_End& node) override;
    void visit_Ast_Statement_If_Then_Else_End(const SimpleAst::Ast_Statement_If_Then_Else_End& node) override;

    // expressions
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
    // The pass-through rules (Expression ::= Add Exp, ..., Value ::= '(' Expression ')') keep the default behaviour:
    // visiting the children leaves exactly one operand.

private:
    /// Where the result of an expression is: a stack temporary, a variable, or a literal in .data.
    struct Operand {
        enum class Kind { Temp, Label } kind{Kind::Temp};
        int slot{0};         ///< Temp: index of the 16-byte slot below rbp
        std::string label;   ///< Label: symbol, addressed rip-relative
        std::string text;    ///< what it is, for the comments: "_1", "n", "10", "'abc'"
    };

    void statements(const SimpleAst::AstNode& chain);
    Operand evaluate(const SimpleAst::AstNode& expression);
    Operand new_temp();
    void begin_statement(const SimpleAst::AstNode& statement);
    void branch_if_false(const SimpleAst::AstNode& condition, const std::string& label);
    void binary(const SimpleAst::AstNode& node, const char* function, bool positions);

    // instruction output
    // Like gcc -fverbose-asm, an instruction can carry a comment saying what it means in the source.
    void emit(const std::string& text, const std::string& comment = "");
    void label(const std::string& name);
    void address_into(int arg, const Operand& operand, const char* role = "");
    void label_into(int arg, const std::string& symbol, const std::string& comment = "");
    void call(const std::string& function, const std::string& comment = "");
    /// The source text of a node (from its first to its last token).
    [[nodiscard]] std::string source_slice(const SimpleAst::AstNode& node) const;
    [[nodiscard]] std::string arg_register(int index) const;

    // data
    std::string variable_label(const std::string& name);
    std::string string_label(const std::string& text, const char* why = "string literal");
    std::string value_constant(const std::string& key, const std::string& definition, const std::string& comment);
    std::string position_record(const SimpleAst::AstNode& first, const SimpleAst::AstNode* second,
                                const SimpleAst::AstNode* third);
    std::string new_label(const char* prefix);

    Target target_;
    std::string source_name_;
    std::vector<std::string> source_;

    std::ostringstream code_;                       ///< the body of main
    std::vector<Operand> stack_;                    ///< operands of the expressions being generated
    int temps_in_use_{0};
    int max_temps_{0};
    int label_counter_{0};

    std::set<std::string> variables_;
    std::map<std::string, std::string> strings_;    ///< text -> label
    std::map<std::string, std::string> constants_;  ///< key -> label of a Value in .data
    std::vector<std::string> constant_defs_;        ///< "label: .quad ..." lines
    std::vector<std::string> string_defs_;
    int statement_count_{0};
    std::map<std::tuple<int, int, int, int, int, int>, std::string> positions_;
    std::vector<std::string> position_defs_;
};

}  // namespace simple
