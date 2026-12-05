/* Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (run by run_test.sh).
 * The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
 * The two grammar headers define the same static names, so each lives in its own file (see run_test.sh). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "gold.h"

const GoldGrammar *stmts_create(void);
const GoldGrammar *kw_create(void);

typedef struct {
    const char *source;
    const char *const *sync;
    size_t sync_count;
    size_t limit;
} Case;

static void die(void) {
    fprintf(stderr, "recover_test: out of memory\n");
    exit(2);
}

static void show_source(const char *source) {
    for (const char *p = source; *p; p++) {
        if (*p == '\n') fputs("\\n", stdout); else putchar(*p);
    }
}

int main(void) {
    GoldArena arena;
    gold_arena_init(&arena);
    const GoldGrammar *grammar = stmts_create();
    static const char *const sync[] = {";", "}"};
    const Case cases[] = {
        {"1 + 2; 3 * 4;", sync, 2, 100},
        {"1 + ; 2 * 3;", sync, 2, 100},
        {"1 2; 3 + ; 4 * ; 5;", sync, 2, 100},
        {"{ 1 + ; 2; } 3;", sync, 2, 100},
        {"1 + 2; $ 3; 4 @ 5;", sync, 2, 100},
        {"(1 +; 2; 3;", sync, 2, 100},
        {"4; (1 + ; 5;", sync, 2, 100},
        {"1 + 2", sync, 2, 100},
        {"1; 2 + 3", sync, 2, 100},
        {"1 +\n;\n2 * ;\n3;", sync, 2, 100},
        {"1 2; 3 + ; 4 * ; 5;", sync, 2, 2},
        {"1 + ; 2;", NULL, 0, 100},
    };
    GoldParser parser;
    if (gold_parser_init(&parser, grammar) != GOLD_OK) die();
    for (size_t n = 0; n < sizeof(cases) / sizeof(cases[0]); n++) {
        const Case *c = &cases[n];
        GoldParserOptions options = gold_parser_options();
        options.trim_reductions = true;
        options.sync_tokens = c->sync;
        options.sync_token_count = c->sync_count;
        options.max_errors = c->limit;
        GoldParseResult result;
        if (gold_parser_parse_utf8(&parser, c->source, strlen(c->source), &options, &result) != GOLD_OK) die();
        GoldText text;
        if (gold_text_from_utf8(&text, c->source, strlen(c->source)) != GOLD_OK) die();
        const char *label = c->limit != 100 ? "max_errors=2" : c->sync_count == 0 ? "no recovery" : "sync ; }";
        printf("== %zu: ", n + 1);
        show_source(c->source);
        printf("  [%s] ==\n", label);
        printf("status: %s\n", gold_parse_status_name(result.status));
        printf("errors: %zu\n", result.error_count);
        printf("truncated: %s\n", result.truncated ? "true" : "false");
        if (result.tree != NULL) {
            GoldBuf sexp;
            gold_buf_init(&sexp);
            gold_tree_to_sexp(grammar, result.tree, false, &sexp);
            printf("tree: %s\n", gold_buf_cstr(&sexp));
            gold_buf_free(&sexp);
        } else {
            printf("tree: (none)\n");
        }
        GoldBuf message;
        gold_buf_init(&message);
        if (gold_format_errors(&message, &arena, grammar, &result, text.units, text.length, "input.txt")) {
            printf("diagnostics:\n%s\n", gold_buf_cstr(&message));
            GoldError error = GOLD_OK;
            size_t count = 0;
            GoldDiagnostic *errors = gold_diagnose_all(&arena, grammar, &result, "input.txt", &count, &error);
            if (errors == NULL && count > 0) die();
            GoldBuf json, lsp;
            gold_buf_init(&json);
            gold_buf_init(&lsp);
            gold_render_json_list(&json, errors, count, false);
            gold_render_lsp_list(&lsp, errors, count, false, GOLD_DEFAULT_TOOL);
            printf("json:\n%s\nlsp:\n%s\n", gold_buf_cstr(&json), gold_buf_cstr(&lsp));
            gold_buf_free(&json);
            gold_buf_free(&lsp);
        }
        printf("\n");
        gold_buf_free(&message);
        gold_text_free(&text);
        gold_parse_result_free(&result);
    }
    {
        static const char *const bad[] = {"nope"};
        GoldParserOptions options = gold_parser_options();
        options.sync_tokens = bad;
        options.sync_token_count = 1;
        GoldParseResult result;
        GoldError error = gold_parser_parse_utf8(&parser, "1;", 2, &options, &result);
        if (error == GOLD_OK) {
            gold_parse_result_free(&result);
            printf("unknown sync token: accepted (wrong)\n");
        } else {
            printf(error == GOLD_ERROR_UNKNOWN_SYNC_TOKEN ? "unknown sync token: rejected\n"
                                                           : "unknown sync token: wrong error\n");
        }
    }

    /* "did you mean": the Kw grammar has keywords next to an identifier class (see tools/pgt/make_kw_grammar.py) */
    const GoldGrammar *kw = kw_create();
    GoldParser kw_parser;
    if (gold_parser_init(&kw_parser, kw) != GOLD_OK) die();
    const char *hint_cases[] = {
        "if x thne y = 1;",
        "while x dp y = 1;",
        "if x THEN y = 1;",
        "if x thn y = 1;",
        "if x thenn y = 1;",
        "if x qqqq y = 1;",
        "if x then;",
        "print 1",
        "while x d y = 1;",
        "pritn 1;",
        "print if;",
        "if x then y = 1; while (x dooo",
    };
    for (size_t n = 0; n < sizeof(hint_cases) / sizeof(hint_cases[0]); n++) {
        const char *source = hint_cases[n];
        GoldText text;
        if (gold_text_from_utf8(&text, source, strlen(source)) != GOLD_OK) die();
        GoldParserOptions options = gold_parser_options();
        options.trim_reductions = true;
        GoldParseResult result;
        if (gold_parser_parse_utf8(&kw_parser, source, strlen(source), &options, &result) != GOLD_OK) die();
        GoldFailure failure = gold_parse_result_failure(&result);
        GoldDiagnostic diagnostic;
        GoldError error = GOLD_OK;
        if (!gold_diagnose(&arena, kw, &failure, "input.txt", &diagnostic, &error)) die();
        GoldBuf out;
        gold_buf_init(&out);
        printf("== hint %zu: %s ==\n", n + 1, source);
        gold_render_text(&out, &diagnostic, text.units, text.length);
        printf("%s\njson:\n", gold_buf_cstr(&out));
        gold_buf_free(&out);
        gold_buf_init(&out);
        gold_render_json(&out, &diagnostic, false);
        printf("%s\nlsp:\n", gold_buf_cstr(&out));
        gold_buf_free(&out);
        gold_buf_init(&out);
        gold_render_lsp(&out, &diagnostic, false, GOLD_DEFAULT_TOOL);
        printf("%s\n\n", gold_buf_cstr(&out));
        gold_buf_free(&out);
        gold_text_free(&text);
        gold_parse_result_free(&result);
    }
    gold_parser_free(&kw_parser);
    gold_parser_free(&parser);
    gold_arena_free(&arena);
    return 0;
}
