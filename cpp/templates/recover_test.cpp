// Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (run by run_test.sh).
// The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>

#include "Stmts_grammar.hpp"
#include "kessels/gold/diagnostics.hpp"
#include "kessels/gold/parser.hpp"
#include "kessels/gold/tree.hpp"
#include "kessels/gold/utf16_text.hpp"

namespace tree = kessels::gold::tree;
using kessels::gold::ParseStatus;
using kessels::gold::Parser;
using kessels::gold::ParserOptions;
using kessels::gold::utf16_to_utf8;

namespace {

const char* status_name(ParseStatus status) {
    switch (status) {
        case ParseStatus::Accept: return "Accept";
        case ParseStatus::LexicalError: return "LexicalError";
        case ParseStatus::TokenError: return "TokenError";
        case ParseStatus::SyntaxError: return "SyntaxError";
        case ParseStatus::CommentError: return "CommentError";
        case ParseStatus::MemoryError: return "MemoryError";
    }
    return "?";
}

struct Case {
    std::u16string source;
    std::vector<std::u16string> sync;
    int limit;
};

}  // namespace

int main() {
    const auto grammar = StmtsGrammar::create();
    const Parser parser(grammar);
    const std::vector<std::u16string> sync{u";", u"}"};
    const std::vector<Case> cases{
        {u"1 + 2; 3 * 4;", sync, 100},
        {u"1 + ; 2 * 3;", sync, 100},
        {u"1 2; 3 + ; 4 * ; 5;", sync, 100},
        {u"{ 1 + ; 2; } 3;", sync, 100},
        {u"1 + 2; $ 3; 4 @ 5;", sync, 100},
        {u"(1 +; 2; 3;", sync, 100},
        {u"4; (1 + ; 5;", sync, 100},
        {u"1 + 2", sync, 100},
        {u"1; 2 + 3", sync, 100},
        {u"1 +\n;\n2 * ;\n3;", sync, 100},
        {u"1 2; 3 + ; 4 * ; 5;", sync, 2},
        {u"1 + ; 2;", {}, 100},
    };
    int number = 0;
    for (const Case& c : cases) {
        ++number;
        ParserOptions options;
        options.trim_reductions = true;
        options.sync_tokens = c.sync;
        options.max_errors = c.limit;
        const auto text = kessels::gold::Utf16Text::from_string(c.source);
        const auto result = parser.parse(text, options);
        std::string shown = utf16_to_utf8(c.source);
        for (std::size_t at; (at = shown.find('\n')) != std::string::npos;) shown.replace(at, 1, "\\n");
        const char* label = c.limit != 100 ? "max_errors=2" : c.sync.empty() ? "no recovery" : "sync ; }";
        std::cout << "== " << number << ": " << shown << "  [" << label << "] ==\n";
        std::cout << "status: " << status_name(result.status) << "\n";
        std::cout << "errors: " << result.errors.size() << "\n";
        std::cout << "truncated: " << (result.truncated ? "true" : "false") << "\n";
        std::cout << "tree: " << (result.tree != nullptr ? utf16_to_utf8(tree::to_sexp(grammar, *result.tree)) : "(none)")
                  << "\n";
        if (const auto message = kessels::gold::format_errors(grammar, result, *text, "input.txt")) {
            std::cout << "diagnostics:\n" << *message << "\n";
            const auto errors = kessels::gold::diagnose_all(grammar, result, "input.txt");
            std::cout << "json:\n" << kessels::gold::render_json_list(errors) << "\n";
            std::cout << "lsp:\n" << kessels::gold::render_lsp_list(errors) << "\n";
        }
        std::cout << "\n";
    }
    try {
        ParserOptions options;
        options.sync_tokens = {u"nope"};
        (void)parser.parse_string(u"1;", options);
        std::cout << "unknown sync token: accepted (wrong)\n";
    } catch (const std::invalid_argument&) {
        std::cout << "unknown sync token: rejected\n";
    }
    return 0;
}
