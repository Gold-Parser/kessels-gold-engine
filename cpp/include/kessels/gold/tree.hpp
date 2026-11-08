// Tree utilities: walking, visiting, searching, text extraction and S-expressions.
//
// An add-on: nothing in the engine core includes it (#include "kessels/gold/tree.hpp"). Every function is
// iterative, so very deep trees (long left-recursive chains) are safe. Identical in design in every language
// port; see docs/TREE.md. Names, texts and the S-expression are UTF-16 (std::u16string), like the engine.
#pragma once

#include <algorithm>
#include <functional>
#include <string>
#include <string_view>
#include <vector>

#include "kessels/gold/grammar.hpp"
#include "kessels/gold/token.hpp"

namespace kessels::gold::tree {

/// Every token of the tree, parents before children, children in order (pre-order).
[[nodiscard]] inline std::vector<const Token*> walk(const Token& root) {
    std::vector<const Token*> order;
    std::vector<const Token*> stack{&root};
    while (!stack.empty()) {
        const Token* token = stack.back();
        stack.pop_back();
        order.push_back(token);
        for (auto it = token->children.rbegin(); it != token->children.rend(); ++it) stack.push_back(it->get());
    }
    return order;
}

/// Depth-first visit with callbacks. `enter` runs before the children; returning false skips them (`leave` still
/// runs). `leave` runs after the children. Either may be empty.
inline void visit(const Token& root, const std::function<bool(const Token&)>& enter,
                  const std::function<void(const Token&)>& leave = nullptr) {
    struct Frame {
        const Token* token;
        bool leaving;
    };
    std::vector<Frame> stack{{&root, false}};
    while (!stack.empty()) {
        const Frame frame = stack.back();
        stack.pop_back();
        if (frame.leaving) {
            if (leave) leave(*frame.token);
            continue;
        }
        const bool descend = !enter || enter(*frame.token);
        stack.push_back({frame.token, true});
        if (descend) {
            for (auto it = frame.token->children.rbegin(); it != frame.token->children.rend(); ++it) {
                stack.push_back({it->get(), false});
            }
        }
    }
}

/// The terminals of the tree in source order.
[[nodiscard]] inline std::vector<const Token*> terminals(const Token& root) {
    std::vector<const Token*> found = walk(root);
    std::erase_if(found, [](const Token* token) { return token->is_reduction(); });
    return found;
}

/// The texts of all terminals concatenated (no separators).
[[nodiscard]] inline std::u16string text(const Token& root) {
    std::u16string out;
    for (const Token* token : terminals(root)) out += token->data.value_or(std::u16string_view());
    return out;
}

/// Name of the token's symbol (for a reduction: the rule's nonterminal).
[[nodiscard]] inline const std::u16string& symbol_name(const Grammar& grammar, const Token& token) {
    return grammar.symbols[static_cast<std::size_t>(token.symbol)].name;
}

/// All tokens (pre-order) for which the predicate is true.
[[nodiscard]] inline std::vector<const Token*> find_all(const Token& root,
                                                        const std::function<bool(const Token&)>& predicate) {
    std::vector<const Token*> found = walk(root);
    std::erase_if(found, [&](const Token* token) { return !predicate(*token); });
    return found;
}

/// The first token (pre-order) for which the predicate is true, else nullptr.
[[nodiscard]] inline const Token* find_first(const Token& root, const std::function<bool(const Token&)>& predicate) {
    for (const Token* token : walk(root)) {
        if (predicate(*token)) return token;
    }
    return nullptr;
}

/// The direct children whose symbol is called `name`.
[[nodiscard]] inline std::vector<const Token*> children_named(const Grammar& grammar, const Token& token,
                                                              std::u16string_view name) {
    std::vector<const Token*> found;
    for (const auto& child : token.children) {
        if (symbol_name(grammar, *child) == name) found.push_back(child.get());
    }
    return found;
}

/// The first direct child whose symbol is called `name`, else nullptr.
[[nodiscard]] inline const Token* child_named(const Grammar& grammar, const Token& token, std::u16string_view name) {
    for (const auto& child : token.children) {
        if (symbol_name(grammar, *child) == name) return child.get();
    }
    return nullptr;
}

/// `value` as an S-expression atom: bare when safe, otherwise quoted and escaped (see to_sexp).
[[nodiscard]] inline std::u16string atom(std::u16string_view value) {
    const auto safe = [](char16_t c) {
        return c >= u'!' && c <= u'~' && c != u'(' && c != u')' && c != u'"' && c != u';' && c != u'\\';
    };
    if (!value.empty() && std::all_of(value.begin(), value.end(), safe)) return std::u16string(value);
    std::u16string out = u"\"";
    for (char16_t c : value) {
        switch (c) {
            case u'\\': out += u"\\\\"; break;
            case u'"': out += u"\\\""; break;
            case u'\n': out += u"\\n"; break;
            case u'\r': out += u"\\r"; break;
            case u'\t': out += u"\\t"; break;
            default: out += c;
        }
    }
    return out + u'"';
}

/// The tree as an S-expression. A reduction is `(Name child ...)` with spaces in the name written as `_`; a
/// terminal is its text. Text is written bare when it is non-empty and made of the characters `!`..`~` except
/// `( ) " ; \`; otherwise it is double-quoted with `\"`, `\\`, `\n`, `\r` and `\t` escapes.
///
/// `pretty` puts every child of a reduction that has a reduction child on its own line, indented two spaces per
/// level; a reduction whose children are all terminals stays on one line.
[[nodiscard]] inline std::u16string to_sexp(const Grammar& grammar, const Token& root, bool pretty = false) {
    struct Frame {
        const Token* token;
        std::size_t next;
        std::size_t indent;
        bool block;  // children on their own lines
    };
    const auto text_of = [](const Token& token) { return std::u16string(token.data.value_or(std::u16string_view())); };
    std::u16string out;
    std::vector<Frame> stack;
    const auto open = [&](const Token& token, std::size_t indent, bool newline) {
        const bool block = pretty && std::any_of(token.children.begin(), token.children.end(),
                                                 [](const auto& child) { return child->is_reduction(); });
        if (newline) out += u'\n' + std::u16string(indent * 2, u' ');
        std::u16string name = symbol_name(grammar, token);
        std::replace(name.begin(), name.end(), u' ', u'_');
        out += u'(' + atom(name);
        stack.push_back({&token, 0, indent, block});
    };
    if (root.is_reduction()) {
        open(root, 0, false);
    } else {
        out += atom(text_of(root));
    }
    while (!stack.empty()) {
        Frame& frame = stack.back();
        if (frame.next >= frame.token->children.size()) {
            out += u')';
            stack.pop_back();
            continue;
        }
        const Token& child = *frame.token->children[frame.next++];
        const std::size_t indent = frame.indent;
        const bool block = frame.block;
        if (child.is_reduction()) {
            if (!block) out += u' ';
            open(child, indent + 1, block);  // may reallocate the stack: `frame` is not used afterwards
        } else if (block) {
            out += u'\n' + std::u16string((indent + 1) * 2, u' ') + atom(text_of(child));
        } else {
            out += u' ' + atom(text_of(child));
        }
    }
    return out;
}

}  // namespace kessels::gold::tree
