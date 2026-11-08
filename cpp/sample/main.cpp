// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
// Sample: parses the thirteen cases of docs/DESIGN.md section 9 and prints the canonical output.
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <string>
#include <vector>

#include "kessels/gold/lexer.hpp"
#include "kessels/gold/parser.hpp"
#include "kessels/gold/tree.hpp"
#include "kessels/gold/utf16_text.hpp"
#include "sum_grammar.hpp"

using namespace kessels::gold;
namespace tree = kessels::gold::tree;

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

std::string span(long line, long column, long end_line, long end_column, long offset, long end_offset) {
    return std::to_string(line) + ":" + std::to_string(column) + "-" + std::to_string(end_line) + ":" +
           std::to_string(end_column) + " @" + std::to_string(offset) + ".." + std::to_string(end_offset);
}

std::string lex_line(const Grammar& grammar, LexStatus status, const ScannedToken& t) {
    std::string text;
    if (t.data) text = " '" + utf16_to_utf8(*t.data) + "'";
    return std::string(lex_status_name(status)) + " " +
           utf16_to_utf8(grammar.symbols[static_cast<std::size_t>(t.symbol)].name) + text + " " +
           span(t.line, t.column, t.end_line, t.end_column, t.offset, t.end_offset);
}

bool is_eof(const Grammar& grammar, const Lexer& lexer, const ScannedToken& t) {
    return lexer.status() == LexStatus::Ok &&
           grammar.symbols[static_cast<std::size_t>(t.symbol)].kind == SymbolKind::Eof;
}

std::vector<std::string> lex_whole(const Grammar& grammar, const std::shared_ptr<const FlatTables>& tables,
                                   const std::u16string& source) {
    Lexer lexer(tables, Utf16Text::from_string(source));
    std::vector<std::string> lines;
    for (;;) {
        const ScannedToken t = *lexer.next();
        lines.push_back(lex_line(grammar, lexer.status(), t));
        if (is_eof(grammar, lexer, t)) return lines;
    }
}

void drain(const Grammar& grammar, Lexer& lexer, std::vector<std::string>& lines) {
    for (;;) {
        const auto t = lexer.next();
        if (lexer.status() == LexStatus::NeedMore) return;
        lines.push_back(lex_line(grammar, lexer.status(), *t));
        if (is_eof(grammar, lexer, *t)) return;
    }
}

std::vector<std::string> lex_chunked(const Grammar& grammar, const std::shared_ptr<const FlatTables>& tables,
                                     const std::u16string& source, std::size_t size) {
    Lexer lexer = Lexer::streaming(tables);
    std::vector<std::string> lines;
    for (std::size_t start = 0; start < source.size(); start += size) {
        lexer.feed(std::u16string_view(source).substr(start, size));
        drain(grammar, lexer, lines);
    }
    lexer.finish();
    drain(grammar, lexer, lines);
    return lines;
}

void dump_spans(const Grammar& grammar, const Token& token, int depth) {
    print(std::string(static_cast<std::size_t>(depth) * 2, ' '));
    print(grammar.symbols[static_cast<std::size_t>(token.symbol)].name);
    if (!token.is_reduction()) print(" '" + utf16_to_utf8(token.data.value_or(std::u16string_view())) + "'");
    print(" " + span(token.line, token.column, token.end_line, token.end_column, token.offset, token.end_offset) + "\n");
    for (const auto& child : token.children) dump_spans(grammar, *child, depth + 1);
}

std::string token_span(const Token& t) {
    return span(t.line, t.column, t.end_line, t.end_column, t.offset, t.end_offset);
}

std::string join_texts(const std::vector<const Token*>& tokens, const char* separator) {
    std::string out;
    for (const Token* t : tokens) out += (out.empty() ? "" : separator) + utf16_to_utf8(t->data_text());
    return out;
}

void tree_cases(const Grammar& grammar, const Parser& parser, const ParserOptions& trim) {
    const ParseResult parsed = parser.parse_string(u"1 +\n 22 + 3", trim);
    const Token& root = *parsed.token;
    const auto name = [&](const Token& t) { return utf16_to_utf8(tree::symbol_name(grammar, t)); };
    print("== Q: tree utilities ==\n");
    print("sexp: " + utf16_to_utf8(tree::to_sexp(grammar, root)) + "\n");
    print("pretty:\n" + utf16_to_utf8(tree::to_sexp(grammar, root, true)) + "\n");
    print("text: " + utf16_to_utf8(tree::text(root)) + "\n");
    print("terminals: " + join_texts(tree::terminals(root), " | ") + "\n");
    std::string walk;
    for (const Token* t : tree::walk(root)) walk += (walk.empty() ? "" : " ") + name(*t);
    print("walk: " + walk + "\n");
    print("find_all Number: " + join_texts(tree::find_all(root, [&](const Token& t) { return name(t) == "Number"; }), " ") + "\n");
    print("find_first +: " + token_span(*tree::find_first(root, [&](const Token& t) { return name(t) == "+"; })) + "\n");
    print(std::string("find_first Nope: ") +
          (tree::find_first(root, [&](const Token& t) { return name(t) == "Nope"; }) == nullptr ? "(none)" : "found") + "\n");
    print("child_named Expr: " + utf16_to_utf8(tree::to_sexp(grammar, *tree::child_named(grammar, root, u"Expr"))) + "\n");
    print("children_named +: " + std::to_string(tree::children_named(grammar, root, u"+").size()) + "\n");
    print(std::string("child_named Nope: ") + (tree::child_named(grammar, root, u"Nope") == nullptr ? "(none)" : "found") + "\n");
    std::string events;
    tree::visit(
        root,
        [&](const Token& t) {
            events += (events.empty() ? ">" : " >") + name(t);
            return name(t) != "Expr";
        },
        [&](const Token& t) { events += " <" + name(t); });
    print("visit (skip Expr children): " + events + "\n");
    print("quoting: " + utf16_to_utf8(tree::atom(u"a \"b\"\\")) + " " + utf16_to_utf8(tree::atom(u"")) + " " +
          utf16_to_utf8(tree::atom(u"x;y")) + " " + utf16_to_utf8(tree::atom(u"tab\there")) + "\n");
    std::u16string big = u"1";
    for (int i = 0; i < 20000; ++i) big += u" + 1";
    const ParseResult deep_result = parser.parse_string(big, trim);
    const Token& deep = *deep_result.token;
    print("deep: " + std::to_string(tree::walk(deep).size()) + " tokens, " + std::to_string(tree::terminals(deep).size()) +
          " terminals, sexp " + std::to_string(tree::to_sexp(grammar, deep).size()) + " chars, text " +
          std::to_string(tree::text(deep).size()) + " chars\n\n");
}

void lexer_cases(const Grammar& grammar, const Parser& parser, const ParserOptions& trim) {
    const auto tables = std::make_shared<const FlatTables>(grammar);
    const std::u16string mixed = u"40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4";
    print("== N: lexer-only token list with positions ==\n");
    std::string joined;
    for (const auto& line : lex_whole(grammar, tables, mixed)) joined += (joined.empty() ? "" : "\n") + line;
    print(joined + "\n\n");

    print("== O: chunked lexing equals whole-text lexing ==\n");
    const std::u16string sources[] = {mixed, u"1 $ 2", u"1 + /* never closed", u"7 // tail\r\n+ 8"};
    for (std::size_t index = 0; index < 4; ++index) {
        const auto whole = lex_whole(grammar, tables, sources[index]);
        bool same = true;
        for (std::size_t size = 1; size <= sources[index].size(); ++size) {
            same = same && lex_chunked(grammar, tables, sources[index], size) == whole;
        }
        print("input " + std::to_string(index + 1) + ": " + std::to_string(whole.size()) + " tokens, chunk sizes 1.." +
              std::to_string(sources[index].size()) + (same ? " identical" : " DIFFER") + "\n");
        for (const auto& line : whole) {
            if (!line.starts_with("Ok ")) print("  problem: " + line + "\n");
        }
    }
    print("\n");

    print("== P: parse tree spans ==\n");
    const ParseResult spans = parser.parse_string(u"1 +\n 22 + 3", trim);
    dump_spans(grammar, *spans.token, 0);
    print("\n");

    tree_cases(grammar, parser, trim);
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
    lexer_cases(grammar, parser, on);
    return 0;
}
