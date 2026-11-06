// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#pragma once

#include <memory>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace kessels::gold {

/// Output of the parser: a tree of terminals and reductions. RAII frees the whole tree
/// (replaces DeleteTokens()). `data` is a zero-copy view into the input text.
struct Token {
    int reduction_rule{-1};  ///< -1 for terminals, else index into Grammar::rules.
    std::vector<std::unique_ptr<Token>> children;
    int symbol{0};
    std::optional<std::u16string_view> data;
    long line{0};
    long column{0};

    /// Frees the subtree iteratively: a long left-recursive chain ("1+1+...+1") makes a tree
    /// hundreds of thousands of levels deep, which the default recursive destructor would overflow.
    ~Token() {
        if (children.empty()) return;
        std::vector<std::unique_ptr<Token>> pending = std::move(children);
        while (!pending.empty()) {
            std::unique_ptr<Token> node = std::move(pending.back());
            pending.pop_back();
            for (auto& child : node->children) pending.push_back(std::move(child));
            node->children.clear();  // node is destroyed here with no children: no recursion
        }
    }

    [[nodiscard]] bool is_reduction() const noexcept { return reduction_rule >= 0; }
    [[nodiscard]] std::u16string data_text() const {
        return data ? std::u16string(*data) : std::u16string();
    }
};

}  // namespace kessels::gold
