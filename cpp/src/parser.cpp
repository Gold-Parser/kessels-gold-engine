// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#include "kessels/gold/parser.hpp"

#include <new>
#include <vector>

#include "kessels/gold/detail/line_builder.hpp"
#include "kessels/gold/lalr_machine.hpp"
#include "kessels/gold/lexer.hpp"

namespace kessels::gold {

namespace {

std::unique_ptr<Token> make_terminal(const ScannedToken& scanned) {
    auto token = std::make_unique<Token>();
    token->symbol = scanned.symbol;
    token->data = scanned.data;
    token->line = scanned.line;
    token->column = scanned.column;
    token->offset = scanned.offset;
    token->end_line = scanned.end_line;
    token->end_column = scanned.end_column;
    token->end_offset = scanned.end_offset;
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
    Lexer lexer(tables_, text, trace);
    LalrMachine machine(grammar_, *tables_, options.trim_reductions, trace);

    for (;;) {
        ScannedToken scanned = *lexer.next();  // a whole text is always complete
        switch (lexer.status()) {
            case LexStatus::LexicalError:
                return make_result(ParseStatus::LexicalError, make_terminal(scanned), -1, text);
            case LexStatus::TokenError:
                return make_result(ParseStatus::TokenError, make_terminal(scanned), -1, text);
            case LexStatus::CommentError:  // the lexer's copy dies with it: view the text instead
                scanned.data = text->slice(static_cast<std::size_t>(scanned.offset),
                                           static_cast<std::size_t>(scanned.end_offset - scanned.offset));
                return make_result(ParseStatus::CommentError, make_terminal(scanned), -1, text);
            default:
                break;
        }
        const Symbol& symbol = grammar_.symbols[static_cast<std::size_t>(scanned.symbol)];

        detail::trace_line(trace, u"Token Read: Lalr=", machine.state(), u" Symbol=", symbol.name, u"[",
                           scanned.symbol, u"] Value='",
                           scanned.data.value_or(std::u16string_view(u"(null)")), u"'");
        std::unique_ptr<Token> token = make_terminal(scanned);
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
