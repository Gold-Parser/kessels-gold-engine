// Benchmark: tokenizer-only and full parse of a large Calc input. Usage: bench FILE [rounds]
#include <chrono>
#include <cstdio>
#include <cstdlib>

#include "Calc_grammar.hpp"
#include "kessels/gold/parser.hpp"
#include "kessels/gold/tokenizer.hpp"

using Clock = std::chrono::steady_clock;

int main(int argc, char** argv) {
    if (argc < 2) return 2;
    const int rounds = argc > 2 ? std::atoi(argv[2]) : 5;
    const auto text = kessels::gold::Utf16Text::from_file(argv[1]);
    const auto grammar = CalcGrammar::create();
    const double mb = static_cast<double>(text->view().size()) / 1e6;

    const kessels::gold::Parser parser(grammar);
    const auto tables = std::make_shared<const kessels::gold::FlatTables>(grammar);
    double best_lex = 1e9, best_parse = 1e9;
    long tokens = 0;
    for (int r = 0; r < rounds; ++r) {
        auto t0 = Clock::now();
        kessels::gold::DfaTokenizer tokenizer(tables, text->view());
        long count = 0;
        for (;;) {
            const auto scanned = tokenizer.next_token();
            if (scanned->symbol == 0) break;
            ++count;
        }
        tokens = count;
        best_lex = std::min(best_lex, std::chrono::duration<double>(Clock::now() - t0).count());

        t0 = Clock::now();
        const auto result = parser.parse(text, {true, nullptr});
        if (result.status != kessels::gold::ParseStatus::Accept) { std::puts("parse failed"); return 1; }
        best_parse = std::min(best_parse, std::chrono::duration<double>(Clock::now() - t0).count());
    }
    std::printf("input %.1f MB, %ld tokens | tokenize %.3f s (%.0f MB/s) | parse %.3f s (%.0f MB/s)\n", mb, tokens,
                best_lex, mb / best_lex, best_parse, mb / best_parse);
}
