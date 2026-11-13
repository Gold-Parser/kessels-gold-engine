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

namespace {

constexpr std::size_t kMaxSuggestUnits = 64;

/// ASCII lower case, so that every language port compares the same way.
constexpr int fold(int unit) { return unit >= 65 && unit <= 90 ? unit + 32 : unit; }

/// ASCII letters, digits and _, not starting with a digit.
bool word_like(std::u16string_view units) {
    if (units.empty() || (units[0] >= 48 && units[0] <= 57)) return false;
    for (const char16_t u : units) {
        if (!((u >= 65 && u <= 90) || (u >= 97 && u <= 122) || (u >= 48 && u <= 57) || u == 95)) return false;
    }
    return true;
}

}  // namespace

int edit_distance(std::u16string_view left, std::u16string_view right) {
    const std::size_t n = left.size();
    const std::size_t m = right.size();
    std::vector<int> previous2(m + 1, 0);
    std::vector<int> previous(m + 1);
    for (std::size_t j = 0; j <= m; ++j) previous[j] = static_cast<int>(j);
    for (std::size_t i = 1; i <= n; ++i) {
        std::vector<int> row(m + 1, 0);
        row[0] = static_cast<int>(i);
        for (std::size_t j = 1; j <= m; ++j) {
            const int cost = fold(left[i - 1]) == fold(right[j - 1]) ? 0 : 1;
            row[j] = std::min({previous[j] + 1, row[j - 1] + 1, previous[j - 1] + cost});
            if (i > 1 && j > 1 && fold(left[i - 1]) == fold(right[j - 2]) && fold(left[i - 2]) == fold(right[j - 1])) {
                row[j] = std::min(row[j], previous2[j - 2] + 1);
            }
        }
        previous2 = std::move(previous);
        previous = std::move(row);
    }
    return previous[m];
}

bool lexes_as(const Grammar& grammar, int symbol, std::u16string_view units) {
    int state = grammar.initial_dfa_state;
    for (const char16_t unit : units) {
        const DfaEdge* next = nullptr;
        for (const DfaEdge& edge : grammar.dfa_states[static_cast<std::size_t>(state)].edges) {
            if (edge.character_set.contains(unit)) {
                next = &edge;
                break;
            }
        }
        if (next == nullptr) return false;
        state = next->target_state;
    }
    return grammar.dfa_states[static_cast<std::size_t>(state)].accept_symbol == symbol;
}

std::optional<Hint> did_you_mean(const Grammar& grammar, int found_symbol, std::u16string_view found,
                                 const std::vector<int>& expected) {
    if (found.size() < 2 || found.size() > kMaxSuggestUnits || !word_like(found)) return std::nullopt;
    if (grammar.symbols[static_cast<std::size_t>(found_symbol)].name == found) return std::nullopt;  // right keyword, wrong place
    int best_distance = -1;
    const std::u16string* best_name = nullptr;
    for (const int symbol : expected) {
        const Symbol& entry = grammar.symbols[static_cast<std::size_t>(symbol)];
        if (entry.kind != SymbolKind::Terminal || symbol == found_symbol) continue;
        const std::u16string_view name = entry.name;
        if (name.size() < 2 || !word_like(name) || !lexes_as(grammar, symbol, name)) continue;
        const int distance = edit_distance(found, name);
        const int limit = std::max(1, static_cast<int>(std::max(found.size(), name.size()) / 3));
        if ((distance == 0 && name == found) || distance > limit) continue;
        if (best_name == nullptr || distance < best_distance) {
            best_distance = distance;
            best_name = &entry.name;
        }
    }
    if (best_name == nullptr) return std::nullopt;
    const std::string name = utf16_to_utf8(*best_name);
    return Hint{"did-you-mean", "did you mean `" + name + "`?", name};
}

std::optional<Diagnostic> diagnose(const Grammar& grammar, const ParseResult& result, std::string_view source_name) {
    if (result.status == ParseStatus::Accept) return std::nullopt;
    Diagnostic d;
    d.severity = "error";
    d.source = std::string(source_name);
    if (result.status == ParseStatus::MemoryError) {
        d.code = "memory-error";
        d.message = "out of memory";
        return d;
    }
    const Token* token = result.token.get();
    const bool has_data = token != nullptr && token->data.has_value();
    const std::string shown = has_data ? quote(*token->data) : std::string();
    const std::string found = has_data ? shown : "end of input";
    std::string label;
    switch (result.status) {
        case ParseStatus::SyntaxError: {
            std::vector<std::string> names;
            const std::vector<int> expected = result.lalr_stack.empty()
                                                  ? expected_symbols(grammar, result.lalr_state)
                                                  : exact_expected_symbols(grammar, result.lalr_stack);
            for (const int symbol : expected) {
                names.push_back(symbol_name(grammar, symbol));
                d.expected.push_back(utf16_to_utf8(grammar.symbols[static_cast<std::size_t>(symbol)].name));
            }
            d.message = names.empty() ? "unexpected " + found : "expected " + list(names) + ", found " + found;
            label = names.size() == 1 ? "expected " + names[0] + " here"
                    : has_data        ? "unexpected token"
                                      : "unexpected end of input";
            d.code = "syntax-error";
            break;
        }
        case ParseStatus::LexicalError:
            d.message = "unexpected character " + found;
            label = "not recognised";
            d.code = "lexical-error";
            break;
        case ParseStatus::TokenError:
            d.message = "invalid token " + found;
            label = "invalid token";
            d.code = "tokenizer-error";
            break;
        default:
            d.message = "unterminated comment";
            label = "comment starts here";
            d.code = "comment-error";
            break;
    }
    if (token == nullptr) return d;
    d.label = label;
    d.range = Range{{token->offset, token->line, token->column}, {token->end_offset, token->end_line, token->end_column}};
    if (d.code == "syntax-error" && has_data) {
        const std::vector<int> expected = result.lalr_stack.empty() ? expected_symbols(grammar, result.lalr_state)
                                                                    : exact_expected_symbols(grammar, result.lalr_stack);
        if (auto hint = did_you_mean(grammar, token->symbol, *token->data, expected)) d.hints.push_back(std::move(*hint));
    }
    d.found = Found{utf16_to_utf8(grammar.symbols[static_cast<std::size_t>(token->symbol)].name),
                    has_data ? std::optional<std::string>(utf16_to_utf8(*token->data)) : std::nullopt};
    return d;
}

std::vector<Diagnostic> diagnose_all(const Grammar& grammar, const ParseResult& result, std::string_view source_name) {
    std::vector<Diagnostic> out;
    if (result.errors.empty()) {
        if (auto d = diagnose(grammar, result, source_name)) out.push_back(std::move(*d));
        return out;
    }
    for (const ParseResult& error : result.errors) {
        if (auto d = diagnose(grammar, error, source_name)) out.push_back(std::move(*d));
    }
    return out;
}

std::string render_text(const Diagnostic& diagnostic, const Utf16Text& text) {
    std::string out = diagnostic.severity + ": " + diagnostic.message;
    if (!diagnostic.range) return out;
    const Range& where = *diagnostic.range;
    const long length = where.end.offset - where.start.offset;
    for (const std::string& line :
         snippet(text.view(), where.start.line, where.start.column, static_cast<std::size_t>(length < 0 ? 0 : length),
                 diagnostic.label.value_or(std::string()), diagnostic.source)) {
        out += "\n" + line;
    }
    const std::string pad(std::to_string(where.start.line).size(), ' ');
    for (const Hint& hint : diagnostic.hints) out += "\n" + pad + " = help: " + hint.message;
    return out;
}

std::optional<std::string> format_error(const Grammar& grammar, const ParseResult& result, const Utf16Text& text,
                                        std::string_view source_name) {
    const std::optional<Diagnostic> diagnostic = diagnose(grammar, result, source_name);
    if (!diagnostic) return std::nullopt;
    return render_text(*diagnostic, text);
}

// ---- JSON and LSP: one writer, so the output is byte-identical in every language ----

namespace {

struct Json {
    enum class Kind { Null, Int, Str, Arr, Obj } kind{Kind::Null};
    long number{0};
    std::string text;
    std::vector<Json> items;                         // Arr
    std::vector<std::pair<std::string, Json>> fields;  // Obj

    static Json null() { return {}; }
    static Json integer(long v) { Json j; j.kind = Kind::Int; j.number = v; return j; }
    static Json str(std::string v) { Json j; j.kind = Kind::Str; j.text = std::move(v); return j; }
    static Json opt(const std::optional<std::string>& v) { return v ? str(*v) : null(); }
    static Json arr() { Json j; j.kind = Kind::Arr; return j; }
    static Json obj() { Json j; j.kind = Kind::Obj; return j; }
    Json& add(std::string key, Json value) { fields.emplace_back(std::move(key), std::move(value)); return *this; }
};

void escape(std::string& out, const std::string& text) {
    out += '"';
    for (const char ch : text) {
        const auto c = static_cast<unsigned char>(ch);
        switch (c) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\b': out += "\\b"; break;
            case '\t': out += "\\t"; break;
            case '\n': out += "\\n"; break;
            case '\f': out += "\\f"; break;
            case '\r': out += "\\r"; break;
            default:
                if (c < 0x20) {
                    char buffer[8];
                    std::snprintf(buffer, sizeof buffer, "\\u%04x", c);
                    out += buffer;
                } else {
                    out += ch;
                }
        }
    }
    out += '"';
}

void dump(std::string& out, const Json& value, bool pretty, int level) {
    switch (value.kind) {
        case Json::Kind::Null: out += "null"; return;
        case Json::Kind::Int: out += std::to_string(value.number); return;
        case Json::Kind::Str: escape(out, value.text); return;
        default: break;
    }
    const bool is_obj = value.kind == Json::Kind::Obj;
    const std::size_t count = is_obj ? value.fields.size() : value.items.size();
    out += is_obj ? '{' : '[';
    if (count == 0) {
        out += is_obj ? '}' : ']';
        return;
    }
    for (std::size_t i = 0; i < count; ++i) {
        if (i > 0) out += ',';
        if (pretty) out += "\n" + std::string(static_cast<std::size_t>(level + 1) * 2, ' ');
        if (is_obj) {
            escape(out, value.fields[i].first);
            out += pretty ? ": " : ":";
            dump(out, value.fields[i].second, pretty, level + 1);
        } else {
            dump(out, value.items[i], pretty, level + 1);
        }
    }
    if (pretty) out += "\n" + std::string(static_cast<std::size_t>(level) * 2, ' ');
    out += is_obj ? '}' : ']';
}

std::string to_string(const Json& value, bool pretty) {
    std::string out;
    dump(out, value, pretty, 0);
    return out;
}

Json position_json(const Position& p) {
    return Json::obj().add("offset", Json::integer(p.offset)).add("line", Json::integer(p.line)).add("column", Json::integer(p.column));
}

Json found_json(const std::optional<Found>& f) {
    if (!f) return Json::null();
    return Json::obj().add("symbol", Json::str(f->symbol)).add("text", Json::opt(f->text));
}

Json expected_json(const Diagnostic& d) {
    Json list = Json::arr();
    for (const std::string& name : d.expected) list.items.push_back(Json::str(name));
    return list;
}

Json hints_json(const Diagnostic& d) {
    Json list = Json::arr();
    for (const Hint& h : d.hints) {
        list.items.push_back(Json::obj().add("kind", Json::str(h.kind)).add("message", Json::str(h.message))
                                 .add("replacement", Json::str(h.replacement)));
    }
    return list;
}

Json json_object(const Diagnostic& d) {
    Json where = Json::null();
    if (d.range) where = Json::obj().add("start", position_json(d.range->start)).add("end", position_json(d.range->end));
    return Json::obj()
        .add("severity", Json::str(d.severity)).add("code", Json::str(d.code)).add("message", Json::str(d.message))
        .add("label", Json::opt(d.label)).add("source", Json::str(d.source)).add("range", std::move(where))
        .add("found", found_json(d.found)).add("expected", expected_json(d))
        .add("hints", hints_json(d));
}

Json lsp_position(long line, long character) {
    return Json::obj().add("line", Json::integer(line)).add("character", Json::integer(character));
}

Json lsp_object(const Diagnostic& d, std::string_view tool) {
    Json start = lsp_position(0, 0);
    Json end = lsp_position(0, 0);
    if (d.range) {
        start = lsp_position(d.range->start.line - 1, d.range->start.column - 1);
        end = lsp_position(d.range->end.line - 1, d.range->end.column - 1);
    }
    return Json::obj()
        .add("range", Json::obj().add("start", std::move(start)).add("end", std::move(end)))
        .add("severity", Json::integer(1)).add("code", Json::str(d.code)).add("source", Json::str(std::string(tool)))
        .add("message", Json::str(d.message))
        .add("data", Json::obj().add("file", Json::str(d.source)).add("label", Json::opt(d.label))
                         .add("found", found_json(d.found)).add("expected", expected_json(d))
                         .add("hints", hints_json(d)));
}

}  // namespace

std::string render_json(const Diagnostic& diagnostic, bool pretty) { return to_string(json_object(diagnostic), pretty); }

std::string render_json_list(const std::vector<Diagnostic>& diagnostics, bool pretty) {
    Json list = Json::arr();
    for (const Diagnostic& d : diagnostics) list.items.push_back(json_object(d));
    return to_string(list, pretty);
}

std::string render_lsp(const Diagnostic& diagnostic, bool pretty, std::string_view tool) {
    return to_string(lsp_object(diagnostic, tool), pretty);
}

std::string render_lsp_list(const std::vector<Diagnostic>& diagnostics, bool pretty, std::string_view tool) {
    Json list = Json::arr();
    for (const Diagnostic& d : diagnostics) list.items.push_back(lsp_object(d, tool));
    return to_string(list, pretty);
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
