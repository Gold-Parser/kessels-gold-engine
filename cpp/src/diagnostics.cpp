// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#include "kessels/gold/diagnostics.hpp"
#include "kessels/gold/lalr_machine.hpp"

#include <algorithm>
#include <cstdio>
#include <set>

namespace kessels::gold {

namespace {

constexpr char16_t cr = u'\r';
constexpr char16_t lf = u'\n';
constexpr char16_t tab = u'\t';
constexpr std::size_t max_found_units = 40;
constexpr std::size_t max_listed = 6;

std::string symbol_name(const Grammar& grammar, int symbol) {
    const Symbol& entry = grammar.symbols[static_cast<std::size_t>(symbol)];
    return entry.kind == SymbolKind::Eof ? "end of input" : "`" + utf16_to_utf8(entry.name) + "`";
}

std::string join(const std::vector<std::string>& items, std::size_t count, const std::string& separator) {
    std::string out;
    for (std::size_t i = 0; i < count; ++i) {
        if (i != 0) out += separator;
        out += items[i];
    }
    return out;
}

std::string list(const std::vector<std::string>& names) {
    const std::size_t n = names.size();
    if (n == 1) return names[0];
    if (n <= max_listed) return join(names, n - 1, ", ") + " or " + names[n - 1];
    return "one of " + join(names, max_listed, ", ") + " or " + std::to_string(n - max_listed) + " more";
}

std::string quote(std::u16string_view data) {
    std::string body;
    for (std::size_t i = 0; i < std::min(data.size(), max_found_units); ++i) {
        const char16_t unit = data[i];
        if (unit >= 32 && unit <= 126) {
            body.push_back(static_cast<char>(unit));
        } else {
            char hex[8];
            std::snprintf(hex, sizeof hex, "[%04X]", static_cast<unsigned>(unit));
            body += hex;
        }
    }
    return "`" + body + (data.size() > max_found_units ? "..." : "") + "`";
}

/// [start, end) of the 1-based line; the end excludes the line break.
std::pair<std::size_t, std::size_t> line_bounds(std::u16string_view units, long line) {
    std::size_t start = 0;
    long current = 1;
    for (std::size_t index = 0; current < line && index < units.size(); ++index) {
        const char16_t unit = units[index];
        if (unit == lf || (unit == cr && index + 1 < units.size() && units[index + 1] != lf)) {
            ++current;
            start = index + 1;
        }
    }
    std::size_t end = start;
    while (end < units.size() && units[end] != lf && units[end] != cr) ++end;
    return {start, end};
}

std::size_t width(std::u16string_view units, std::size_t index, std::size_t start) {
    const char16_t unit = units[index];
    if (unit == tab) return 4;
    if (unit >= 0xDC00 && unit <= 0xDFFF && index > start && units[index - 1] >= 0xD800 && units[index - 1] <= 0xDBFF) {
        return 0;
    }
    return 1;
}

std::string display(std::u16string_view units, std::size_t start, std::size_t end) {
    std::u16string shown;
    for (std::size_t i = start; i < end; ++i) {
        const char16_t unit = units[i];
        if (unit == tab) {
            shown.append(4, u' ');
        } else {
            shown.push_back(unit < 32 || unit == 127 ? u'?' : unit);
        }
    }
    return utf16_to_utf8(shown);
}

std::string numbered(long number, std::size_t gutter, const std::string& row) {
    std::string digits = std::to_string(number);
    std::string out(gutter > digits.size() ? gutter - digits.size() : 0, ' ');
    out += digits + " |";
    if (!row.empty()) out += " " + row;
    return out;
}

std::vector<std::string> snippet(std::u16string_view units, long line, long column, std::size_t length,
                                 const std::string& label, std::string_view source_name) {
    const auto [start, end] = line_bounds(units, line);
    const std::size_t requested = start + static_cast<std::size_t>(std::max(column - 1, 0L));
    const std::size_t first = std::clamp(requested, start, end);
    const std::size_t last = std::clamp(first + length, first, end);
    std::size_t offset = 0;
    for (std::size_t i = start; i < first; ++i) offset += width(units, i, start);
    std::size_t span = 0;
    for (std::size_t i = first; i < last; ++i) span += width(units, i, start);
    span = std::max<std::size_t>(span, 1);
    const std::size_t gutter = std::to_string(line).size();
    const std::string pad(gutter, ' ');

    std::vector<std::string> lines;
    lines.push_back(pad + "--> " + std::string(source_name) + ":" + std::to_string(line) + ":" + std::to_string(column));
    lines.push_back(pad + " |");
    if (line > 1) {
        const auto [previous_start, previous_end] = line_bounds(units, line - 1);
        lines.push_back(numbered(line - 1, gutter, display(units, previous_start, previous_end)));
    }
    lines.push_back(numbered(line, gutter, display(units, start, end)));
    lines.push_back(pad + " | " + std::string(offset, ' ') + std::string(span, '^') + " " + label);
    return lines;
}

}  // namespace

std::vector<int> expected_symbols(const Grammar& grammar, int lalr_state) {
    if (lalr_state < 0 || static_cast<std::size_t>(lalr_state) >= grammar.lalr_states.size()) return {};
    std::set<int> terminals;
    std::set<int> eof;
    for (const LalrAction& action : grammar.lalr_states[static_cast<std::size_t>(lalr_state)].actions) {
        if (action.kind == ActionKind::Goto) continue;
        const SymbolKind kind = grammar.symbols[static_cast<std::size_t>(action.entry)].kind;
        if (kind == SymbolKind::Terminal) terminals.insert(action.entry);
        else if (kind == SymbolKind::Eof) eof.insert(action.entry);
    }
    std::vector<int> ordered(terminals.begin(), terminals.end());
    ordered.insert(ordered.end(), eof.begin(), eof.end());
    return ordered;
}

std::vector<int> exact_expected_symbols(const Grammar& grammar, const std::vector<int>& lalr_stack) {
    if (lalr_stack.empty()) return {};
    for (const int state : lalr_stack) {
        if (state < 0 || static_cast<std::size_t>(state) >= grammar.lalr_states.size()) return {};
    }
    std::vector<int> ordered;
    for (const SymbolKind wanted : {SymbolKind::Terminal, SymbolKind::Eof}) {
        for (std::size_t i = 0; i < grammar.symbols.size(); ++i) {
            if (grammar.symbols[i].kind == wanted && LalrMachine::accepts(grammar, lalr_stack, static_cast<int>(i))) {
                ordered.push_back(static_cast<int>(i));
            }
        }
    }
    return ordered;
}

std::optional<std::string> format_error(const Grammar& grammar, const ParseResult& result, const Utf16Text& text,
                                        std::string_view source_name) {
    if (result.status == ParseStatus::Accept) return std::nullopt;
    if (result.status == ParseStatus::MemoryError) return "error: out of memory";
    const Token* token = result.token.get();
    const bool has_data = token != nullptr && token->data.has_value();
    const std::string shown = has_data ? quote(*token->data) : std::string();
    const std::string found = has_data ? shown : "end of input";
    std::string message;
    std::string label;
    switch (result.status) {
        case ParseStatus::SyntaxError: {
            std::vector<std::string> names;
            const std::vector<int> expected = result.lalr_stack.empty()
                                                  ? expected_symbols(grammar, result.lalr_state)
                                                  : exact_expected_symbols(grammar, result.lalr_stack);
            for (const int symbol : expected) names.push_back(symbol_name(grammar, symbol));
            message = names.empty() ? "unexpected " + found : "expected " + list(names) + ", found " + found;
            label = names.size() == 1 ? "expected " + names[0] + " here"
                    : has_data        ? "unexpected token"
                                      : "unexpected end of input";
            break;
        }
        case ParseStatus::LexicalError:
            message = "unexpected character " + found;
            label = "not recognised";
            break;
        case ParseStatus::TokenError:
            message = "invalid token " + found;
            label = "invalid token";
            break;
        default:
            message = "unterminated comment";
            label = "comment starts here";
            break;
    }
    if (token == nullptr) return "error: " + message;
    const std::size_t length = has_data ? token->data->size() : 0;
    std::string out = "error: " + message;
    for (const std::string& line : snippet(text.view(), token->line, token->column, length, label, source_name)) {
        out += "\n" + line;
    }
    return out;
}

std::optional<std::string> format_errors(const Grammar& grammar, const ParseResult& result, const Utf16Text& text,
                                         std::string_view source_name) {
    if (result.errors.empty()) return format_error(grammar, result, text, source_name);
    std::string out;
    for (const ParseResult& error : result.errors) {
        out += format_error(grammar, error, text, source_name).value_or(std::string());
        out += "\n\n";
    }
    const std::size_t count = result.errors.size();
    out += std::to_string(count) + (count == 1 ? " error found" : " errors found");
    if (result.truncated) out += " (stopped after " + std::to_string(count) + ": too many errors)";
    return out;
}

}  // namespace kessels::gold
