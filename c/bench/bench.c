/* Benchmark: tokenizer-only and full parse of a large Calc input. Usage: bench FILE [rounds] */
#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

#include "Calc_grammar.h"

static double now(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec / 1e9;
}

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "usage: bench FILE [rounds]\n");
        return 2;
    }
    int rounds = argc > 2 ? atoi(argv[2]) : 5;
    GoldText text;
    if (gold_text_from_file(&text, argv[1]) != GOLD_OK) {
        fprintf(stderr, "cannot read %s\n", argv[1]);
        return 2;
    }
    const GoldGrammar *grammar = Calc_grammar_create();
    GoldParser parser;
    if (gold_parser_init(&parser, grammar) != GOLD_OK) return 2;
    double mb = (double)text.length / 1e6, best_lex = 1e9, best_parse = 1e9;
    size_t tokens = 0;
    for (int round = 0; round < rounds; round++) {
        double start = now();
        {
            GoldArena arena;
            gold_arena_init(&arena);
            GoldTokenizer tokenizer;
            gold_tokenizer_init(&tokenizer, &parser.tables, text.units, text.length, 1, 1, 0, true);
            size_t count = 0;
            GoldError error = GOLD_OK;
            GoldToken *token;
            while ((token = gold_tokenizer_next(&tokenizer, &arena, &error)) != NULL && token->symbol != 0) count++;
            tokens = count;
            gold_arena_free(&arena);
            double elapsed = now() - start;
            if (elapsed < best_lex) best_lex = elapsed;
        }
        start = now();
        GoldParserOptions options = gold_parser_options();
        options.trim_reductions = true;
        GoldParseResult result;
        if (gold_parser_parse(&parser, text.units, text.length, &options, &result) != GOLD_OK ||
            result.status != GOLD_PARSE_ACCEPT) {
            fprintf(stderr, "parse failed\n");
            return 1;
        }
        double elapsed = now() - start;
        if (elapsed < best_parse) best_parse = elapsed;
        gold_parse_result_free(&result);
    }
    printf("input %.1f MB, %zu tokens | tokenize %.3f s (%.0f MB/s) | parse %.3f s (%.0f MB/s)\n", mb, tokens, best_lex,
           mb / best_lex, best_parse, mb / best_parse);
    gold_parser_free(&parser);
    gold_text_free(&text);
    return 0;
}
