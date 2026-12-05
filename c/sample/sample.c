/* Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
 * Runs the documented sample cases; output must equal docs/expected_output.txt. */
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "gold.h"
#include "sum_grammar.h"

static const GoldGrammar *const grammar = &sum_grammar;
static GoldParser parser;
static GoldArena scratch; /* strings made by the helpers below; freed at the end */

static void die(const char *what) {
    fprintf(stderr, "sample: %s failed\n", what);
    exit(2);
}

static char *fmt(const char *format, ...) {
    va_list args;
    va_start(args, format);
    va_list again;
    va_copy(again, args);
    int needed = vsnprintf(NULL, 0, format, args);
    va_end(args);
    char *text = gold_arena_alloc(&scratch, (size_t)needed + 1);
    if (text == NULL) die("memory");
    vsnprintf(text, (size_t)needed + 1, format, again);
    va_end(again);
    return text;
}

static const char *utf8(const uint16_t *units, size_t count) {
    GoldBuf buf;
    gold_buf_init(&buf);
    gold_buf_put_utf16(&buf, units, count);
    char *text = gold_arena_strndup(&scratch, gold_buf_cstr(&buf), buf.length);
    gold_buf_free(&buf);
    if (text == NULL) die("memory");
    return text;
}

static const char *data_of(const GoldToken *t) { return t->data ? utf8(t->data, t->data_length) : ""; }
static const char *name_of(const GoldToken *t) { return grammar->symbols[t->symbol].name; }

static const char *span_text(const GoldToken *t) {
    return fmt("%u:%u-%u:%u @%u..%u", t->line, t->column, t->end_line, t->end_column, t->offset, t->end_offset);
}

typedef struct {
    const char **items;
    size_t count, capacity;
} Lines;

static void lines_add(Lines *lines, const char *line) {
    if (lines->count == lines->capacity) {
        lines->capacity = lines->capacity ? lines->capacity * 2 : 32;
        lines->items = realloc(lines->items, lines->capacity * sizeof(char *));
        if (lines->items == NULL) die("memory");
    }
    lines->items[lines->count++] = line;
}

static const char *join(const Lines *lines, const char *separator) {
    GoldBuf buf;
    gold_buf_init(&buf);
    for (size_t i = 0; i < lines->count; i++) {
        if (i > 0) gold_buf_puts(&buf, separator);
        gold_buf_puts(&buf, lines->items[i]);
    }
    char *text = gold_arena_strndup(&scratch, gold_buf_cstr(&buf), buf.length);
    gold_buf_free(&buf);
    return text;
}

static const char *lex_line(GoldLexStatus status, const GoldToken *t) {
    const char *data = t->data ? fmt(" '%s'", utf8(t->data, t->data_length)) : "";
    return fmt("%s %s%s %s", gold_lex_status_name(status), name_of(t), data, span_text(t));
}

static bool is_eof(const GoldLexer *lexer, const GoldToken *t) {
    return lexer->status == GOLD_LEX_OK && grammar->symbols[t->symbol].kind == GOLD_SYMBOL_EOF;
}

static uint16_t *to_units(const char *input, size_t *count) {
    *count = gold_utf8_to_utf16(input, strlen(input), NULL);
    uint16_t *units = gold_arena_alloc(&scratch, (*count + 1) * sizeof(uint16_t));
    if (units == NULL) die("memory");
    gold_utf8_to_utf16(input, strlen(input), units);
    return units;
}

static Lines lex_whole(const char *input) {
    size_t count;
    uint16_t *units = to_units(input, &count);
    GoldLexer lexer;
    gold_lexer_init(&lexer, &parser.tables, units, count, NULL);
    Lines lines = {NULL, 0, 0};
    for (;;) {
        GoldToken *t = gold_lexer_next(&lexer);
        if (t == NULL) die("lexer");
        lines_add(&lines, lex_line(lexer.status, t));
        if (is_eof(&lexer, t)) break;
    }
    gold_lexer_free(&lexer);
    return lines;
}

static void drain(GoldLexer *lexer, Lines *lines) {
    for (;;) {
        GoldToken *t = gold_lexer_next(lexer);
        if (lexer->status == GOLD_LEX_NEED_MORE) return;
        if (t == NULL) die("lexer");
        lines_add(lines, lex_line(lexer->status, t));
        if (is_eof(lexer, t)) return;
    }
}

static Lines lex_chunked(const char *input, size_t size) {
    size_t count;
    uint16_t *units = to_units(input, &count);
    GoldLexer lexer;
    gold_lexer_init_streaming(&lexer, &parser.tables, NULL);
    Lines lines = {NULL, 0, 0};
    for (size_t start = 0; start < count; start += size) {
        size_t n = count - start < size ? count - start : size;
        if (gold_lexer_feed_units(&lexer, units + start, n) != GOLD_OK) die("feed");
        drain(&lexer, &lines);
    }
    gold_lexer_finish(&lexer);
    drain(&lexer, &lines);
    gold_lexer_free(&lexer);
    return lines;
}

static bool same_lines(const Lines *a, const Lines *b) {
    if (a->count != b->count) return false;
    for (size_t i = 0; i < a->count; i++) {
        if (strcmp(a->items[i], b->items[i]) != 0) return false;
    }
    return true;
}

static void indent_by(size_t depth) { printf("%*s", (int)(2 * depth), ""); }

static void dump_spans(const GoldToken *t, size_t depth) {
    indent_by(depth);
    printf("%s", name_of(t));
    if (!gold_token_is_reduction(t)) printf(" '%s'", data_of(t));
    printf(" %s\n", span_text(t));
    for (size_t i = 0; i < t->child_count; i++) dump_spans(t->children[i], depth + 1);
}

static void dump(const GoldToken *t, size_t depth) {
    indent_by(depth);
    printf("%s", name_of(t));
    if (gold_token_is_reduction(t)) {
        printf(" [rule %d: %s]", t->rule, grammar->rules[t->rule].description);
    } else {
        printf(" '%s'", data_of(t));
    }
    printf(" @%u:%u\n", t->line, t->column);
    for (size_t i = 0; i < t->child_count; i++) dump(t->children[i], depth + 1);
}

static void report(GoldParseResult *result) {
    printf("status: %s\n", gold_parse_status_name(result->status));
    if (result->status == GOLD_PARSE_SYNTAX_ERROR) printf("lalr state: %ld\n", result->lalr_state);
    if (result->status == GOLD_PARSE_ACCEPT) {
        if (result->token) dump(result->token, 0); else printf("(no tokens)\n");
    } else if (result->token) {
        printf("token: '%s' @%u:%u\n", data_of(result->token), result->token->line, result->token->column);
    }
    printf("\n");
    gold_parse_result_free(result);
}

static void run(const char *title, const char *source, const GoldParserOptions *options) {
    GoldParseResult result;
    printf("== %s ==\n", title);
    if (gold_parser_parse_utf8(&parser, source, strlen(source), options, &result) != GOLD_OK) die("parse");
    report(&result);
}

static bool name_is(void *context, const GoldToken *t) { return strcmp(name_of(t), (const char *)context) == 0; }

typedef struct {
    Lines events;
} Events;

static bool on_enter(void *context, const GoldToken *t) {
    lines_add(&((Events *)context)->events, fmt(">%s", name_of(t)));
    return strcmp(name_of(t), "Expr") != 0;
}

static void on_leave(void *context, const GoldToken *t) { lines_add(&((Events *)context)->events, fmt("<%s", name_of(t))); }

static const char *sexp(const GoldToken *t, bool pretty) {
    GoldBuf buf;
    gold_buf_init(&buf);
    gold_tree_to_sexp(grammar, t, pretty, &buf);
    char *text = gold_arena_strndup(&scratch, gold_buf_cstr(&buf), buf.length);
    gold_buf_free(&buf);
    return text;
}

static const char *atom(const char *value) {
    GoldBuf buf;
    gold_buf_init(&buf);
    gold_tree_atom(value, strlen(value), &buf);
    char *text = gold_arena_strndup(&scratch, gold_buf_cstr(&buf), buf.length);
    gold_buf_free(&buf);
    return text;
}

static const char *tokens_joined(const GoldTokenList *list, const char *separator, bool by_name) {
    Lines lines = {NULL, 0, 0};
    for (size_t i = 0; i < list->count; i++) lines_add(&lines, by_name ? name_of(list->items[i]) : data_of(list->items[i]));
    const char *text = join(&lines, separator);
    free(lines.items);
    return text;
}

static void tree_cases(const GoldParserOptions *trim) {
    GoldParseResult result;
    if (gold_parser_parse_utf8(&parser, "1 +\n 22 + 3", 11, trim, &result) != GOLD_OK) die("parse");
    const GoldToken *root = result.token;
    printf("== Q: tree utilities ==\n");
    printf("sexp: %s\n", sexp(root, false));
    printf("pretty:\n%s\n", sexp(root, true));
    GoldBuf text;
    gold_buf_init(&text);
    gold_tree_text(root, &text);
    printf("text: %s\n", gold_buf_cstr(&text));
    gold_buf_free(&text);

    GoldTokenList terminals;
    gold_token_list_init(&terminals);
    gold_tree_terminals(root, &terminals);
    printf("terminals: %s\n", tokens_joined(&terminals, " | ", false));
    gold_token_list_free(&terminals);

    Lines names = {NULL, 0, 0};
    GoldWalker walker;
    gold_walker_init(&walker, root);
    const GoldToken *t;
    while ((t = gold_walker_next(&walker)) != NULL) lines_add(&names, name_of(t));
    gold_walker_free(&walker);
    printf("walk: %s\n", join(&names, " "));
    free(names.items);

    GoldTokenList found;
    gold_token_list_init(&found);
    gold_tree_find_all(root, name_is, (void *)"Number", &found);
    printf("find_all Number: %s\n", tokens_joined(&found, " ", false));
    gold_token_list_free(&found);
    const GoldToken *plus = gold_tree_find_first(root, name_is, (void *)"+");
    printf("find_first +: %s\n", span_text(plus));
    printf("find_first Nope: %s\n", gold_tree_find_first(root, name_is, (void *)"Nope") ? "found" : "(none)");
    printf("child_named Expr: %s\n", sexp(gold_tree_child_named(grammar, root, "Expr"), false));
    GoldTokenList plus_children;
    gold_token_list_init(&plus_children);
    gold_tree_children_named(grammar, root, "+", &plus_children);
    printf("children_named +: %zu\n", plus_children.count);
    gold_token_list_free(&plus_children);
    printf("child_named Nope: %s\n", gold_tree_child_named(grammar, root, "Nope") ? "found" : "(none)");
    Events events = {{NULL, 0, 0}};
    gold_tree_visit(root, on_enter, on_leave, &events);
    printf("visit (skip Expr children): %s\n", join(&events.events, " "));
    free(events.events.items);
    printf("quoting: %s %s %s %s\n", atom("a \"b\"\\"), atom(""), atom("x;y"), atom("tab\there"));

    /* a very deep tree: 20001 terminals in a left-recursive chain */
    size_t n = 20000;
    char *deep_source = malloc(1 + n * 4 + 1);
    if (deep_source == NULL) die("memory");
    strcpy(deep_source, "1");
    for (size_t i = 0; i < n; i++) strcat(deep_source, " + 1");
    GoldParseResult deep_result;
    if (gold_parser_parse_utf8(&parser, deep_source, strlen(deep_source), trim, &deep_result) != GOLD_OK) die("parse");
    free(deep_source);
    size_t count = 0;
    gold_walker_init(&walker, deep_result.token);
    while (gold_walker_next(&walker) != NULL) count++;
    gold_walker_free(&walker);
    GoldTokenList deep_terminals;
    gold_token_list_init(&deep_terminals);
    gold_tree_terminals(deep_result.token, &deep_terminals);
    GoldBuf deep_sexp, deep_text;
    gold_buf_init(&deep_sexp);
    gold_buf_init(&deep_text);
    gold_tree_to_sexp(grammar, deep_result.token, false, &deep_sexp);
    gold_tree_text(deep_result.token, &deep_text);
    printf("deep: %zu tokens, %zu terminals, sexp %zu chars, text %zu chars\n\n", count, deep_terminals.count,
           deep_sexp.length, deep_text.length);
    gold_token_list_free(&deep_terminals);
    gold_buf_free(&deep_sexp);
    gold_buf_free(&deep_text);
    gold_parse_result_free(&deep_result);
    gold_parse_result_free(&result);
}

static void lexer_cases(const GoldParserOptions *trim) {
    const char *mixed = "40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4";
    printf("== N: lexer-only token list with positions ==\n");
    Lines whole_mixed = lex_whole(mixed);
    printf("%s\n\n", join(&whole_mixed, "\n"));
    free(whole_mixed.items);

    printf("== O: chunked lexing equals whole-text lexing ==\n");
    const char *sources[] = {mixed, "1 $ 2", "1 + /* never closed", "7 // tail\r\n+ 8"};
    for (size_t index = 0; index < 4; index++) {
        const char *input = sources[index];
        Lines whole = lex_whole(input);
        size_t length;
        to_units(input, &length);
        bool same = true;
        for (size_t size = 1; size <= length; size++) {
            Lines chunked = lex_chunked(input, size);
            same = same && same_lines(&chunked, &whole);
            free(chunked.items);
        }
        printf("input %zu: %zu tokens, chunk sizes 1..%zu %s\n", index + 1, whole.count, length, same ? "identical" : "DIFFER");
        for (size_t i = 0; i < whole.count; i++) {
            if (strncmp(whole.items[i], "Ok ", 3) != 0) printf("  problem: %s\n", whole.items[i]);
        }
        free(whole.items);
    }
    printf("\n");

    printf("== P: parse tree spans ==\n");
    GoldParseResult spans;
    if (gold_parser_parse_utf8(&parser, "1 +\n 22 + 3", 11, trim, &spans) != GOLD_OK) die("parse");
    dump_spans(spans.token, 0);
    gold_parse_result_free(&spans);
    printf("\n");

    tree_cases(trim);
}

static GoldError parse_temp_file(const GoldParserOptions *options, GoldParseResult *result) {
    const char *path = "/tmp/kessels_gold_c_sample.tmp";
    FILE *file = fopen(path, "wb");
    if (file == NULL) die("temp file");
    fputs("40 +\r\n  2\r\n", file);
    fclose(file);
    GoldError error = gold_parser_parse_file(&parser, path, options, result);
    remove(path);
    return error;
}

int main(void) {
    gold_arena_init(&scratch);
    if (gold_parser_init(&parser, grammar) != GOLD_OK) die("parser");

    GoldParserOptions no_trim = gold_parser_options();
    GoldParserOptions trim = gold_parser_options();
    trim.trim_reductions = true;

    run("A: string, trim=off", "1 + 2 /* block */ + 3 // trailing\n", &no_trim);
    run("B: string, trim=on", "1 + 2 /* block */ + 3 // trailing\n", &trim);
    {
        GoldParseResult result;
        printf("== C: file with CRLF, trim=on ==\n");
        if (parse_temp_file(&trim, &result) != GOLD_OK) die("file");
        report(&result);
    }
    run("D: syntax error", "1 + + 2", &no_trim);
    run("E: lexical error", "1 $ 2", &no_trim);
    run("F: unterminated comment", "1 + /* never closed", &no_trim);
    run("G: empty input", "", &no_trim);
    run("H: unicode whitespace", "1\xC2\xA0+\xE3\x80\x80" "2", &no_trim);
    {
        GoldParserOptions traced = trim;
        traced.trace.write = gold_trace_to_file;
        traced.trace.context = stdout;
        run("I: trace, trim=on", "1 + 2", &traced);
    }
    run("J: syntax error at first token", "+ 1", &no_trim);
    run("K: nested comments", "1 /* a /* b */ c */ + 2", &trim);
    run("L: line comment at EOF", "1 + 2 // no newline", &trim);
    run("M: lone CR and CRLF line breaks", "1\r+\r\n2", &trim);
    lexer_cases(&trim);

    gold_parser_free(&parser);
    gold_arena_free(&scratch);
    return 0;
}
