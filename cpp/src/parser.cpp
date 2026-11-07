// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#include "kessels/gold/parser.hpp"

#include <new>
#include <vector>

#include "kessels/gold/detail/line_builder.hpp"
#include "kessels/gold/lalr_machine.hpp"
#include "kessels/gold/tokenizer.hpp"

namespace kessels::gold {

namespace {

std::unique_ptr<Token> make_terminal(const ScannedToken& scanned, long line, long column) {
    auto token = std::make_unique<Token>();
    token->symbol = scanned.symbol;
    token->data = scanned.data;
    token->line = line;
    token->column = column;
    return token;
}

ParseResult make_result(ParseStatus status, std::unique_ptr<Token> token, int lalr_state, const TextPtr& text,
                        std::vector<int> lalr_stack = {}) {
    return ParseResult{status, std::move(token), lalr_state, text, std::move(lalr_stack)};
}

}  // namespace

ParseResult Parser::parse(TextPtr text, const ParserOptions& options) const {
    try {
        return run(std::move(text), options);
    } catch (const std::bad_alloc&) {
        return ParseResult{ParseStatus::MemoryError, nullptr, -1, nullptr, {}};
    }
}

ParseResult Parser::parse_string(std::u16string text, const ParserOptions& options) const {
    return parse(Utf16Text::from_string(std::move(text)), options);
}

ParseResult Parser::parse_file(const std::filesystem::path& path, const ParserOptions& options) const {
    return parse(Utf16Text::from_file(path), options);
}

ParseResult Parser::run(TextPtr text, const ParserOptions& options) const {
    if (text->length() == 0) return make_result(ParseStatus::Accept, nullptr, -1, text);

    ParseTrace* const trace = options.trace;
    DfaTokenizer tokenizer(tables_, text->view());
    LalrMachine machine(grammar_, *tables_, options.trim_reductions, trace);
    std::vector<std::unique_ptr<Token>> comment_starts;  // separate from the parse stack

    for (;;) {
        const long line = tokenizer.line();
        const long column = tokenizer.column();
        const ScannedToken scanned = tokenizer.next_token();
        const Symbol& symbol = grammar_.symbols[static_cast<std::size_t>(scanned.symbol)];

        if (!comment_starts.empty()) {  // inside a (nested) block comment
            switch (symbol.kind) {
                case SymbolKind::CommentStart:
                    comment_starts.push_back(make_terminal(scanned, line, column));
                    break;
                case SymbolKind::CommentEnd:
                    comment_starts.pop_back();
                    break;
                case SymbolKind::Eof:
                    return make_result(ParseStatus::CommentError, std::move(comment_starts.back()), -1, text);
                default:
                    break;
            }
            continue;
        }

        switch (symbol.kind) {
            case SymbolKind::CommentStart:
                detail::trace_line(trace, u"Parse: skipping comment.");
                comment_starts.push_back(make_terminal(scanned, line, column));
                continue;
            case SymbolKind::CommentLine:
                tokenizer.skip_line_comment();
                continue;
            case SymbolKind::Error:
                return make_result(ParseStatus::LexicalError, make_terminal(scanned, line, column), -1, text);
            case SymbolKind::WhiteSpace:
                continue;
            case SymbolKind::NonTerminal:
                detail::trace_line(trace, u"Error: tokenizer returned SYMBOLNONTERMINAL '",
                                   scanned.data.value_or(std::u16string_view(u"(null)")), u"'.");
                return make_result(ParseStatus::TokenError, make_terminal(scanned, line, column), -1, text);
            default:
                break;
        }

        detail::trace_line(trace, u"Token Read: Lalr=", machine.state(), u" Symbol=", symbol.name, u"[",
                           scanned.symbol, u"] Value='",
                           scanned.data.value_or(std::u16string_view(u"(null)")), u"'");
        std::unique_ptr<Token> token = make_terminal(scanned, line, column);
        switch (machine.feed(token)) {
            case FeedResult::SyntaxError:
                return make_result(ParseStatus::SyntaxError, std::move(token), machine.state(), text, machine.error_stack());
            case FeedResult::Accept:
                return make_result(ParseStatus::Accept, machine.release_top(), -1, text);
            case FeedResult::Shift:
            case FeedResult::Goto:
                break;
        }
    }
}

}  // namespace kessels::gold
