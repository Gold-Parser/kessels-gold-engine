// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
// Calc: a real parser + evaluator for the "Basic Calculator" GOLD grammar
// (integers, + - * / ( ), unary minus, whitespace) built on the C++ engine.
//
//   calc "1 + 2 * 3"            evaluate each argument
//   calc --file expr.txt        evaluate the whole file as ONE expression (zero-copy parse_file)
//   echo "(1+2)*3" | calc       evaluate stdin, one expression per line
//   calc --selftest             run the built-in test-suite
//   options: --tree (print parse tree), --trace (engine debug trace), --no-trim (keep all reductions)
#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <iostream>
#include <limits>
#include <stdexcept>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include "calc_grammar.hpp"
#include "kessels/gold/parser.hpp"
#include "kessels/gold/utf16_text.hpp"

namespace {

using namespace kessels::gold;
namespace rule = sample::calc::rule;
using Int = std::int64_t;

// ---------------------------------------------------------------------------------------------
// Checked integer arithmetic (the calculator never wraps silently).
// ---------------------------------------------------------------------------------------------
struct EvalError : std::runtime_error {
    using std::runtime_error::runtime_error;
};

namespace checked {

constexpr Int min = std::numeric_limits<Int>::min();
constexpr Int max = std::numeric_limits<Int>::max();

Int add(Int a, Int b) {
    if ((b > 0 && a > max - b) || (b < 0 && a < min - b)) throw EvalError("integer overflow in '+'");
    return a + b;
}

Int sub(Int a, Int b) {
    if ((b < 0 && a > max + b) || (b > 0 && a < min + b)) throw EvalError("integer overflow in '-'");
    return a - b;
}

Int mul(Int a, Int b) {
    bool overflow = false;
    if (a > 0) {
        overflow = b > 0 ? a > max / b : b < min / a;
    } else {
        overflow = b > 0 ? a < min / b : (a != 0 && b < max / a);
    }
    if (overflow) throw EvalError("integer overflow in '*'");
    return a * b;
}

Int div(Int a, Int b) {
    if (b == 0) throw EvalError("division by zero");
    if (a == min && b == -1) throw EvalError("integer overflow in '/'");
    return a / b;  // truncates toward zero
}

Int negate(Int a) {
    if (a == min) throw EvalError("integer overflow in unary '-'");
    return -a;
}

}  // namespace checked

// ---------------------------------------------------------------------------------------------
// Evaluator: walks the parse tree. It dispatches on Token::reduction_rule, so it gives the same
// answer with and without trim-reductions. Left-recursive chains are folded iteratively, so
// "1+1+...+1" with a million terms needs no deep recursion; only parentheses recurse (bounded).
// ---------------------------------------------------------------------------------------------
class Evaluator {
public:
    [[nodiscard]] Int evaluate(const Token& token) {
        switch (token.reduction_rule) {
            case rule::AddPlus:
            case rule::AddMinus: return fold_chain(token, rule::AddPlus, rule::AddMinus, checked::add, checked::sub);
            case rule::MultTimes:
            case rule::MultDivide:
                return fold_chain(token, rule::MultTimes, rule::MultDivide, checked::mul, checked::div);
            case rule::AddMult:
            case rule::MultNegate:
            case rule::NegateValue: return evaluate(*token.children[0]);
            case rule::NegateMinus: return checked::negate(evaluate(*token.children[1]));
            case rule::ValueNumber: return to_int(*token.children[0]);
            case rule::ValueParens: {
                if (depth_ >= max_nesting) throw EvalError("expression nested too deeply");
                ++depth_;
                const Int inner = evaluate(*token.children[1]);
                --depth_;
                return inner;
            }
            default: throw EvalError("unexpected rule in parse tree");
        }
    }

private:
    static constexpr int max_nesting = 1000;

    template <class First, class Second>
    Int fold_chain(const Token& top, int first_rule, int second_rule, First first, Second second) {
        std::vector<const Token*> spine;  // top-down: each node is "<lhs> op <rhs>"
        const Token* node = &top;
        while (node->reduction_rule == first_rule || node->reduction_rule == second_rule) {
            spine.push_back(node);
            node = node->children[0].get();
        }
        Int acc = evaluate(*node);
        for (auto it = spine.rbegin(); it != spine.rend(); ++it) {
            const Token& n = **it;
            const Int rhs = evaluate(*n.children[2]);
            acc = n.reduction_rule == first_rule ? first(acc, rhs) : second(acc, rhs);
        }
        return acc;
    }

    static Int to_int(const Token& number) {
        const std::u16string_view digits = number.data.value_or(std::u16string_view());
        Int value = 0;
        for (const char16_t c : digits) {
            const Int digit = c - u'0';
            if (value > (checked::max - digit) / 10) {
                throw EvalError("number too large: " + utf16_to_utf8(digits));
            }
            value = value * 10 + digit;
        }
        return value;
    }

    int depth_{0};
};

// ---------------------------------------------------------------------------------------------
// Result interpretation and diagnostics.
// ---------------------------------------------------------------------------------------------
struct Outcome {
    enum class Kind { Value, Empty, Lexical, Syntax, Eval } kind{Kind::Value};
    Int value{0};
    std::string message;  ///< Diagnostic for every kind except Value.

    [[nodiscard]] bool ok() const noexcept { return kind == Kind::Value; }
};

std::string position(const Token& token) {
    return std::to_string(token.line) + ":" + std::to_string(token.column);
}

std::string quoted(const Grammar& grammar, int symbol) {
    const auto& s = grammar.symbols[static_cast<std::size_t>(symbol)];
    if (s.kind == SymbolKind::Eof) return "end of input";
    const std::string name = utf16_to_utf8(s.name);
    return name == "Number" ? name : "'" + name + "'";
}

/// "expected Number, '-' or '('" built from the terminals the failing LALR state accepts.
std::string expected_list(const Grammar& grammar, int lalr_state) {
    std::vector<std::string> names;
    for (const auto& action : grammar.lalr_states[static_cast<std::size_t>(lalr_state)].actions) {
        if (grammar.symbols[static_cast<std::size_t>(action.entry)].kind != SymbolKind::NonTerminal) {
            names.push_back(quoted(grammar, action.entry));
        }
    }
    std::string text = "expected ";
    for (std::size_t i = 0; i < names.size(); ++i) {
        text += i == 0 ? "" : (i + 1 == names.size() ? " or " : ", ");
        text += names[i];
    }
    return text;
}

Outcome interpret(const Grammar& grammar, const ParseResult& result) {
    Outcome out;
    switch (result.status) {
        case ParseStatus::Accept:
            if (!result.token) {
                out.kind = Outcome::Kind::Empty;
                out.message = "empty expression";
                return out;
            }
            try {
                out.value = Evaluator{}.evaluate(*result.token);
            } catch (const EvalError& e) {
                out.kind = Outcome::Kind::Eval;
                out.message = e.what();
            }
            return out;
        case ParseStatus::LexicalError:
            out.kind = Outcome::Kind::Lexical;
            out.message = "lexical error at " + position(*result.token) + ": unexpected character '" +
                          utf16_to_utf8(result.token->data.value_or(std::u16string_view())) + "'";
            return out;
        case ParseStatus::SyntaxError: {
            out.kind = Outcome::Kind::Syntax;
            const Token& t = *result.token;
            const std::string found = quoted(grammar, t.symbol);
            out.message = "syntax error at " + position(t) + ": unexpected " + found + ", " +
                          expected_list(grammar, result.lalr_state);
            return out;
        }
        default:
            out.kind = Outcome::Kind::Syntax;
            out.message = "parse failed";
            return out;
    }
}

void print(std::string_view text) { std::fwrite(text.data(), 1, text.size(), stdout); }

void dump_tree(const Grammar& grammar, const Token& token, int depth) {
    print(std::string(static_cast<std::size_t>(depth) * 2, ' '));
    print(utf16_to_utf8(grammar.symbols[static_cast<std::size_t>(token.symbol)].name));
    if (token.is_reduction()) {
        print(" [" + utf16_to_utf8(grammar.rules[static_cast<std::size_t>(token.reduction_rule)].description) + "]");
    } else {
        print(" '" + utf16_to_utf8(token.data.value_or(std::u16string_view())) + "'");
    }
    print(" @" + position(token) + "\n");
    for (const auto& child : token.children) dump_tree(grammar, *child, depth + 1);
}

// ---------------------------------------------------------------------------------------------
// Calculator: grammar + parser + evaluation behind one small interface.
// ---------------------------------------------------------------------------------------------
struct Options {
    bool trim{true};
    bool tree{false};
    bool trace{false};
};

class Calculator {
public:
    Calculator() : grammar_(sample::calc::make_grammar()), parser_(grammar_) {}

    Outcome run(const TextPtr& text, const Options& options) const {
        ConsoleTrace console;
        ParserOptions parser_options;
        parser_options.trim_reductions = options.trim;
        parser_options.trace = options.trace ? &console : nullptr;
        return finish(parser_.parse(text, parser_options), options);
    }

    Outcome run_file(const std::filesystem::path& path, const Options& options) const {
        ConsoleTrace console;
        ParserOptions parser_options;
        parser_options.trim_reductions = options.trim;
        parser_options.trace = options.trace ? &console : nullptr;
        return finish(parser_.parse_file(path, parser_options), options);
    }

    Outcome run_utf8(std::string_view expression, const Options& options) const {
        return run(Utf16Text::from_utf8(expression), options);
    }

private:
    Outcome finish(const ParseResult& result, const Options& options) const {
        if (options.tree && result.is_accepted() && result.token) dump_tree(grammar_, *result.token, 0);
        return interpret(grammar_, result);
    }

    Grammar grammar_;
    Parser parser_;
};

// ---------------------------------------------------------------------------------------------
// Self-test.
// ---------------------------------------------------------------------------------------------
int self_test(const Calculator& calc) {
    using K = Outcome::Kind;
    struct Case {
        std::string expression;
        K kind;
        Int value;
    };
    const std::vector<Case> cases = {
        {"1+2*3", K::Value, 7},
        {"(1+2)*3", K::Value, 9},
        {"10/3", K::Value, 3},
        {"-7/2", K::Value, -3},
        {"2*-3", K::Value, -6},
        {"1 - -2", K::Value, 3},
        {"-(1+2)", K::Value, -3},
        {"8/4/2", K::Value, 1},
        {"2-3-4", K::Value, -5},
        {"100 - 3 * (2 + 4) / 2", K::Value, 91},
        {"  42  ", K::Value, 42},
        {"1\n+\r\n2", K::Value, 3},
        {"1\xC2\xA0+\xC2\xA0" "2", K::Value, 3},  // NBSP is {Whitespace}
        {"((((7))))", K::Value, 7},
        {"-0", K::Value, 0},
        {"007 + 1", K::Value, 8},
        {"9223372036854775807", K::Value, std::numeric_limits<Int>::max()},
        {"9223372036854775807 - 1 + 1", K::Value, std::numeric_limits<Int>::max()},
        {"9223372036854775808", K::Eval, 0},
        {"9223372036854775807 + 1", K::Eval, 0},
        {"4611686018427387904 * 2", K::Eval, 0},
        {"1 / 0", K::Eval, 0},
        {"5 / (2 - 2)", K::Eval, 0},
        {"", K::Empty, 0},
        {"   ", K::Syntax, 0},  // whitespace only is not zero-length input
        {"1 +", K::Syntax, 0},
        {"()", K::Syntax, 0},
        {"1 2", K::Syntax, 0},
        {"(1", K::Syntax, 0},
        {"1)", K::Syntax, 0},
        {"--3", K::Syntax, 0},
        {"3 +* 4", K::Syntax, 0},
        {"* 3", K::Syntax, 0},
        {"1 $ 2", K::Lexical, 0},
        {"1.5", K::Lexical, 0},
        {"abc", K::Lexical, 0},
    };

    int failures = 0, total = 0;
    for (const bool trim : {true, false}) {
        Options options;
        options.trim = trim;
        for (const Case& c : cases) {
            ++total;
            const Outcome got = calc.run_utf8(c.expression, options);
            if (got.kind != c.kind || (c.kind == K::Value && got.value != c.value)) {
                ++failures;
                std::printf("FAIL (trim=%d) \"%s\": got kind %d value %lld (%s)\n", trim, c.expression.c_str(),
                            static_cast<int>(got.kind), static_cast<long long>(got.value), got.message.c_str());
            }
        }
    }

    // Stress: a 300000-term left-recursive chain (iterative evaluator + non-recursive stacks).
    {
        std::string chain = "0";
        for (int i = 0; i < 300000; ++i) chain += "+1";
        ++total;
        const Outcome got = calc.run_utf8(chain, Options{});
        if (!got.ok() || got.value != 300000) {
            ++failures;
            std::printf("FAIL long chain: %s\n", got.message.c_str());
        }
    }
    // Nesting depth: 500 levels fine, 5000 levels rejected cleanly by the evaluator guard.
    for (const auto& [depth, expect_ok] : {std::pair{500, true}, std::pair{5000, false}}) {
        const std::string nested = std::string(static_cast<std::size_t>(depth), '(') + "1" +
                                   std::string(static_cast<std::size_t>(depth), ')');
        ++total;
        const Outcome got = calc.run_utf8(nested, Options{});
        if (got.ok() != expect_ok) {
            ++failures;
            std::printf("FAIL nesting %d: kind %d\n", depth, static_cast<int>(got.kind));
        }
    }

    std::printf("%d/%d checks passed\n", total - failures, total);
    return failures == 0 ? 0 : 1;
}

int report(const std::string& label, const Outcome& outcome) {
    if (outcome.ok()) {
        print(std::to_string(outcome.value) + "\n");
        return 0;
    }
    std::fprintf(stderr, "%s%s\n", label.c_str(), outcome.message.c_str());
    return 1;
}

}  // namespace

int main(int argc, char** argv) {
    Calculator calc;
    Options options;
    std::vector<std::string> expressions;
    std::string file;
    bool selftest = false;

    for (int i = 1; i < argc; ++i) {
        const std::string arg = argv[i];
        if (arg == "--selftest") selftest = true;
        else if (arg == "--tree") options.tree = true;
        else if (arg == "--trace") options.trace = true;
        else if (arg == "--no-trim") options.trim = false;
        else if (arg == "--file" && i + 1 < argc) file = argv[++i];
        else if (arg == "--help" || arg == "-h") {
            std::puts("usage: calc [--tree] [--trace] [--no-trim] (--selftest | --file PATH | EXPR... | < stdin)");
            return 0;
        } else expressions.push_back(arg);
    }

    if (selftest) return self_test(calc);

    int status = 0;
    try {
        if (!file.empty()) {
            status |= report(file + ": ", calc.run_file(file, options));
        } else if (!expressions.empty()) {
            for (const auto& e : expressions) status |= report("'" + e + "': ", calc.run_utf8(e, options));
        } else {
            std::string line;
            while (std::getline(std::cin, line)) {
                if (line.find_first_not_of(" \t\r") == std::string::npos) continue;
                status |= report("'" + line + "': ", calc.run_utf8(line, options));
            }
        }
    } catch (const std::exception& e) {
        std::fprintf(stderr, "error: %s\n", e.what());
        return 2;
    }
    return status;
}
