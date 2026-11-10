// Simple interpreter: parses a Simple program with the Kessels engine, builds the typed AST and runs it
// with RealSimpleVisitor.
//
//   simple [--pretty-errors=no] <program.txt>
//
// `read` takes its input from stdin; everything is UTF-8.
#include <exception>
#include <iostream>
#include <string>
#include <string_view>

#include "kessels/gold/diagnostics.hpp"
#include "kessels/gold/parser.hpp"
#include "kessels/gold/utf16_text.hpp"

#include "Simple_ast.hpp"
#include "Simple_grammar.hpp"
#include "real_simple_visitor.hpp"

#ifdef _WIN32
#include <windows.h>
#endif

int main(int argc, char* argv[]) {
    if (argc != 2 || std::string_view(argv[1]) == "--help" || std::string_view(argv[1]) == "-h") {
        std::cerr << "Usage: simple <program-file>\n";
        return argc == 2 ? 0 : 2;
    }
    const std::string file_name = argv[1];

#ifdef _WIN32
    SetConsoleOutputCP(CP_UTF8);  // the interpreter writes UTF-8
#endif

    const kessels::gold::Grammar grammar = SimpleGrammar::create();

    // No trimmed reductions: the typed AST has one node class per rule, so the tree must keep every rule.
    kessels::gold::ParserOptions options;
    options.trim_reductions = false;

    kessels::gold::ParseResult result;
    try {
        result = kessels::gold::Parser(grammar).parse_file(file_name, options);
    } catch (const std::exception&) {
        std::cerr << "Could not open input file: " << file_name << '\n';
        return 2;
    }

    if (result.status != kessels::gold::ParseStatus::Accept) {
        const auto message = kessels::gold::format_error(grammar, result, *result.text, file_name);
        std::cerr << (message ? *message : std::string("Could not parse ") + file_name) << '\n';
        return 1;
    }
    if (!result.token) return 0;  // an empty program does nothing

    const auto program = SimpleAst::build_ast(*result.token);
    simple::RealSimpleVisitor visitor(std::cin, std::cout);
    try {
        visitor.run(*program);
    } catch (const simple::RuntimeError& error) {
        std::cout.flush();
        std::cerr << file_name << ':' << error.line() << ':' << error.column() << ": runtime error: " << error.what()
                  << '\n';
        return 1;
    }
    return 0;
}
