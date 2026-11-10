// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#include "kessels/gold/parser.hpp"

#include <new>
#include <stdexcept>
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
    ParseResult result;
    result.status = status;
    result.token = std::move(token);
    result.lalr_state = lalr_state;
    result.text = text;
    result.lalr_stack = std::move(lalr_stack);
    return result;
}

std::unique_ptr<Token> clone_terminal(const Token& source) {
    auto token = std::make_unique<Token>();
    token->symbol = source.symbol;
    token->data = source.data;
    token->line = source.line;
    token->column = source.column;
    token->offset = source.offset;
    token->end_line = source.end_line;
    token->end_column = source.end_column;
    token->end_offset = source.end_offset;
    return token;
}

}  // namespace

ParseResult Parser::parse(TextPtr text, const ParserOptions& options) const {
    try {
        return run(std::move(text), options);
    } catch (const std::bad_alloc&) {
        ParseResult result;
        result.status = ParseStatus::MemoryError;
        return result;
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
    const bool recover = !options.sync_tokens.empty();
    std::vector<bool> sync;
    if (recover) {
        sync.assign(grammar_.symbols.size(), false);
        for (const std::u16string& name : options.sync_tokens) {
            bool found = false;
            for (std::size_t i = 0; i < grammar_.symbols.size() && !found; ++i) {
                if (grammar_.symbols[i].kind == SymbolKind::Terminal && grammar_.symbols[i].name == name) {
                    sync[i] = found = true;
                }
            }
            if (!found) {
                std::string narrow;
                for (const char16_t c : name) narrow += c < 128 ? static_cast<char>(c) : '?';
                throw std::invalid_argument("unknown synchronizing token: " + narrow);
            }
        }
    }
    const std::size_t max_errors = static_cast<std::size_t>(options.max_errors);
    Lexer lexer(tables_, text, trace);
    LalrMachine machine(grammar_, *tables_, options.trim_reductions, trace);
    std::vector<ParseResult> errors;

    // The result of a recovering parse that found errors; the first error gives the status fields.
    const auto finish = [&](std::unique_ptr<Token> root, bool truncated) {
        ParseResult result;
        const ParseResult& first = errors.front();
        result.status = first.status;
        result.token = first.token ? clone_terminal(*first.token) : nullptr;
        result.lalr_state = first.lalr_state;
        result.text = text;
        result.lalr_stack = first.lalr_stack;
        result.errors = std::move(errors);
        result.tree_owner = std::move(root);
        result.tree = result.tree_owner.get();
        result.truncated = truncated;
        return result;
    };
    // Cuts the stack at the deepest entry that accepts `symbol`; false if no entry does.
    const auto resync = [&](int symbol) {
        for (std::size_t height = machine.height() + 1; height-- > 0;) {
            if (machine.accepts_at(height, symbol)) {
                machine.truncate(height);
                return true;
            }
        }
        return false;
    };

    std::unique_ptr<Token> pending;  // the offending token, looked at again after a syntax error
    bool skipping = false;           // after a syntax error: dropping tokens until a synchronizing token
    for (;;) {
        std::unique_ptr<Token> token = std::move(pending);
        if (!token) {
            ScannedToken scanned = *lexer.next();  // a whole text is always complete
            ParseStatus failed = ParseStatus::Accept;
            switch (lexer.status()) {
                case LexStatus::LexicalError: failed = ParseStatus::LexicalError; break;
                case LexStatus::TokenError: failed = ParseStatus::TokenError; break;
                case LexStatus::CommentError:  // the lexer's copy dies with it: view the text instead
                    failed = ParseStatus::CommentError;
                    scanned.data = text->slice(static_cast<std::size_t>(scanned.offset),
                                               static_cast<std::size_t>(scanned.end_offset - scanned.offset));
                    break;
                default: break;
            }
            if (failed != ParseStatus::Accept) {
                ParseResult failure = make_result(failed, make_terminal(scanned), -1, text);
                if (!recover || failed == ParseStatus::TokenError) {
                    if (errors.empty()) return failure;
                    errors.push_back(std::move(failure));
                    return finish(nullptr, false);
                }
                errors.push_back(std::move(failure));  // lexical and comment errors: report, drop the token, go on
                if (errors.size() >= max_errors) return finish(nullptr, true);
                continue;
            }
            token = make_terminal(scanned);
        }
        const int symbol_index = token->symbol;
        const Symbol& symbol = grammar_.symbols[static_cast<std::size_t>(symbol_index)];

        if (skipping) {
            // Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts.
            const bool at_end = symbol.kind == SymbolKind::Eof;
            if ((!sync[static_cast<std::size_t>(symbol_index)] && !at_end) || !resync(symbol_index)) {
                if (at_end) return finish(nullptr, false);
                continue;
            }
            skipping = false;
        }

        detail::trace_line(trace, u"Token Read: Lalr=", machine.state(), u" Symbol=", symbol.name, u"[",
                           symbol_index, u"] Value='", token->data.value_or(std::u16string_view(u"(null)")), u"'");
        switch (machine.feed(token)) {
            case FeedResult::SyntaxError: {
                ParseResult failure = make_result(ParseStatus::SyntaxError, clone_terminal(*token), machine.state(), text,
                                                  machine.error_stack());
                if (!recover) {
                    failure.token = std::move(token);
                    return failure;
                }
                errors.push_back(std::move(failure));
                if (errors.size() >= max_errors) return finish(nullptr, true);
                skipping = true;
                pending = std::move(token);  // it may be the synchronizing token
                break;
            }
            case FeedResult::Accept: {
                std::unique_ptr<Token> root = machine.release_top();
                if (!errors.empty()) return finish(std::move(root), false);
                ParseResult result = make_result(ParseStatus::Accept, std::move(root), -1, text);
                if (recover) result.tree = result.token.get();
                return result;
            }
            case FeedResult::Shift:
            case FeedResult::Goto:
                break;
        }
    }
}

}  // namespace kessels::gold
