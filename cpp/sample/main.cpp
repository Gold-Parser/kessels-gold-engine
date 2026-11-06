// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
// Sample: parses the thirteen cases of docs/DESIGN.md section 9 and prints the canonical output.
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <string>
#include <vector>

#include "kessels/gold/parser.hpp"
#include "kessels/gold/utf16_text.hpp"
#include "sum_grammar.hpp"

using namespace kessels::gold;

namespace {

void print(const std::string& text) { std::fwrite(text.data(), 1, text.size(), stdout); }
void print(std::u16string_view text) { print(utf16_to_utf8(text)); }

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

void dump(const Grammar& grammar, const Token& token, int depth) {
    print(std::string(static_cast<std::size_t>(depth) * 2, ' '));
    print(grammar.symbols[static_cast<std::size_t>(token.symbol)].name);
    if (token.is_reduction()) {
        print(" [rule " + std::to_string(token.reduction_rule) + ": ");
        print(grammar.rules[static_cast<std::size_t>(token.reduction_rule)].description);
        print("]");
    } else {
        print(" '");
        print(token.data.value_or(std::u16string_view()));
        print("'");
    }
    print(" @" + std::to_string(token.line) + ":" + std::to_string(token.column) + "\n");
    for (const auto& child : token.children) dump(grammar, *child, depth + 1);
}

void report(const Grammar& grammar, const ParseResult& result) {
    print(std::string("status: ") + status_name(result.status) + "\n");
    if (result.status == ParseStatus::SyntaxError) print("lalr state: " + std::to_string(result.lalr_state) + "\n");
    if (result.is_accepted()) {
        if (result.token) dump(grammar, *result.token, 0);
        else print("(no tokens)\n");
    } else if (result.token) {
        print("token: '");
        print(result.token->data.value_or(std::u16string_view()));
        print("' @" + std::to_string(result.token->line) + ":" + std::to_string(result.token->column) + "\n");
    }
    print("\n");
}

ParseResult parse_via_temp_file(const Parser& parser, const std::string& content, const ParserOptions& options) {
    const auto path = std::filesystem::temp_directory_path() / "kessels_gold_sample_input.txt";
    {
        std::ofstream out(path, std::ios::binary);
        out << content;
    }
    ParseResult result = parser.parse_file(path, options);
    std::filesystem::remove(path);
    return result;
}

}  // namespace

int main() {
    const Grammar grammar = sample::make_sum_grammar();
    const Parser parser(grammar);
    const ParserOptions off{};
    const ParserOptions on{.trim_reductions = true};
    ConsoleTrace console_trace;
    const ParserOptions traced{.trim_reductions = true, .trace = &console_trace};

    const auto run = [&](const char* title, std::u16string input, const ParserOptions& options) {
        print(std::string("== ") + title + " ==\n");
        report(grammar, parser.parse_string(std::move(input), options));
    };

    const std::u16string case_a = u"1 + 2 /* block */ + 3 // trailing\n";
    run("A: string, trim=off", case_a, off);
    run("B: string, trim=on", case_a, on);

    print("== C: file with CRLF, trim=on ==\n");
    report(grammar, parse_via_temp_file(parser, "40 +\r\n  2\r\n", on));

    run("D: syntax error", u"1 + + 2", off);
    run("E: lexical error", u"1 $ 2", off);
    run("F: unterminated comment", u"1 + /* never closed", off);
    run("G: empty input", u"", off);
    run("H: unicode whitespace", u"1 +　2", off);
    run("I: trace, trim=on", u"1 + 2", traced);
    run("J: syntax error at first token", u"+ 1", off);
    run("K: nested comments", u"1 /* a /* b */ c */ + 2", on);
    run("L: line comment at EOF", u"1 + 2 // no newline", on);
    run("M: lone CR and CRLF line breaks", u"1\r+\r\n2", on);
    return 0;
}
