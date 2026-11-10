// Simple interpreter: parses a Simple program with the Kessels engine, builds the typed AST and runs it
// with RealSimpleVisitor.
//
//   simple [--recover] [--debug] <program.txt>
//   simple --generate [--target=linux|windows] [-o out.s] <program.txt>
//
// --recover reports every syntax/lexical error of the file (error recovery: it skips to the next statement
// keyword) instead of only the first; the program is then not run.
// --debug runs the program under an interactive debugger (breakpoints, step/next/out, print, watch, ...);
// type `help` at its prompt. See simple_debugger.hpp.
// --generate writes x86-64 assembly for the program (X64Generator) instead of running it; build it with
// simple_rt.c: gcc out.s simple_rt.c -o program. The target defaults to the OS this interpreter was built for.
// `read` takes its input from stdin; everything is UTF-8.
#include <exception>
#include <fstream>
#include <iostream>
#include <string>
#include <memory>
#include <string_view>
#include <vector>

#include "kessels/gold/diagnostics.hpp"
#include "kessels/gold/parser.hpp"
#include "kessels/gold/utf16_text.hpp"

#include "Simple_ast.hpp"
#include "Simple_grammar.hpp"
#include "real_simple_visitor.hpp"
#include "simple_debugger.hpp"
#include "x64_generator.hpp"

#ifdef _WIN32
#include <windows.h>
#endif

int main(int argc, char* argv[]) {
    bool recover = false;
    bool debug = false;
    bool generate = false;
#ifdef _WIN32
    simple::Target target = simple::Target::Windows;
#else
    simple::Target target = simple::Target::Linux;
#endif
    std::string output_file;
    bool expect_output = false;
    std::string file_name;
    bool help = false;
    int files = 0;
    for (int i = 1; i < argc; ++i) {
        const std::string_view arg = argv[i];
        if (expect_output) {
            output_file = argv[i];
            expect_output = false;
        } else if (arg == "-o") {
            expect_output = true;
        } else if (arg == "--generate") {
            generate = true;
        } else if (arg == "--target=linux") {
            target = simple::Target::Linux;
        } else if (arg == "--target=windows") {
            target = simple::Target::Windows;
        } else if (arg == "--recover") {
            recover = true;
        } else if (arg == "--debug") {
            debug = true;
        } else if (arg == "--help" || arg == "-h") {
            help = true;
        } else {
            file_name = argv[i];
            ++files;
        }
    }
    if (expect_output) files = 0;
    if (help || files != 1 || (debug && generate)) {
        std::cerr << "Usage: simple [--recover] [--debug] <program-file>\n       simple --generate [--target=linux|windows] [-o out.s] <program-file>\n";
        return help ? 0 : 2;
    }

#ifdef _WIN32
    SetConsoleOutputCP(CP_UTF8);  // the interpreter writes UTF-8
#endif

    const kessels::gold::Grammar grammar = SimpleGrammar::create();

    // No trimmed reductions: the typed AST has one node class per rule, so the tree must keep every rule.
    kessels::gold::ParserOptions options;
    options.trim_reductions = false;
    if (recover) {
        // Synchronizing tokens: where a statement starts or a block ends.
        for (const char16_t* name : {u"display", u"assign", u"while", u"if", u"end", u"else"}) {
            options.sync_tokens.emplace_back(name);
        }
    }

    kessels::gold::ParseResult result;
    try {
        result = kessels::gold::Parser(grammar).parse_file(file_name, options);
    } catch (const std::exception&) {
        std::cerr << "Could not open input file: " << file_name << '\n';
        return 2;
    }

    if (result.status != kessels::gold::ParseStatus::Accept) {
        const auto message = recover ? kessels::gold::format_errors(grammar, result, *result.text, file_name)
                                     : kessels::gold::format_error(grammar, result, *result.text, file_name);
        std::cerr << (message ? *message : std::string("Could not parse ") + file_name) << '\n';
        return 1;
    }
    if (!result.token) return 0;  // an empty program does nothing

    const auto program = SimpleAst::build_ast(*result.token);
    simple::RealSimpleVisitor visitor(std::cin, std::cout);

    std::vector<std::string> source;
    if (debug || generate) {
        std::ifstream file(file_name);
        for (std::string line; std::getline(file, line);) {
            if (!line.empty() && line.back() == '\r') line.pop_back();
            source.push_back(line);
        }
    }
    if (generate) {
        const std::string assembly = simple::X64Generator(target, file_name, source).generate(*program);
        if (output_file.empty()) {
            std::cout << assembly;
        } else {
            std::ofstream out(output_file, std::ios::binary);
            out << assembly;
            if (!out) {
                std::cerr << "Could not write " << output_file << '\n';
                return 2;
            }
        }
        return 0;
    }

    std::unique_ptr<simple::Debugger> debugger;
    if (debug) {
        debugger = std::make_unique<simple::Debugger>(grammar, visitor, std::cin, std::cout, std::move(source), *program);
        debugger->banner(file_name);
        visitor.set_observer(debugger.get());
    }
    try {
        visitor.run(*program);
    } catch (const simple::DebuggerQuit&) {
        std::cout << "Debugger closed.\n";
        return 0;
    } catch (const simple::RuntimeError& error) {
        std::cout.flush();
        std::cerr << file_name << ':' << error.line() << ':' << error.column() << ": runtime error: " << error.what()
                  << '\n';
        if (debugger) {
            try {
                debugger->post_mortem(error);
            } catch (const simple::DebuggerQuit&) {
                std::cout << "Debugger closed.\n";
            }
        }
        return 1;
    }
    return 0;
}
