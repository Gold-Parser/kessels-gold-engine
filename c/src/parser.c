/* Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
 * The parser: tokenizer + LALR machine, with optional error recovery (synchronizing tokens). */
#include <stdlib.h>
#include <string.h>

#include "gold.h"
#include "trace.h"

GoldParserOptions gold_parser_options(void) {
    GoldParserOptions options;
    memset(&options, 0, sizeof options);
    options.max_errors = 100;
    return options;
}

GoldFailure gold_parse_result_failure(const GoldParseResult *result) {
    GoldFailure failure;
    failure.status = result->status;
    failure.token = result->token;
    failure.lalr_state = result->lalr_state;
    failure.lalr_stack = result->lalr_stack;
    failure.lalr_stack_count = result->lalr_stack_count;
    return failure;
}

void gold_parse_result_free(GoldParseResult *result) {
    gold_arena_free(&result->arena);
    memset(result, 0, sizeof *result);
    result->lalr_state = -1;
}

GoldError gold_parser_init(GoldParser *parser, const GoldGrammar *grammar) {
    parser->grammar = grammar;
    return gold_flat_tables_init(&parser->tables, grammar);
}

void gold_parser_free(GoldParser *parser) { gold_flat_tables_free(&parser->tables); }

static void result_init(GoldParseResult *result) {
    memset(result, 0, sizeof *result);
    result->status = GOLD_PARSE_ACCEPT;
    result->lalr_state = -1;
    gold_arena_init(&result->arena);
}

static GoldFailure make_failure(GoldParseStatus status, GoldToken *token) {
    GoldFailure failure;
    memset(&failure, 0, sizeof failure);
    failure.status = status;
    failure.token = token;
    failure.lalr_state = -1;
    return failure;
}

static void apply_single(GoldParseResult *result, const GoldFailure *failure) {
    result->status = failure->status;
    result->token = failure->token;
    result->lalr_state = failure->lalr_state;
    result->lalr_stack = failure->lalr_stack;
    result->lalr_stack_count = failure->lalr_stack_count;
}

typedef struct {
    GoldFailure *items;
    size_t count, capacity;
} FailureList;

static bool failure_append(FailureList *list, const GoldFailure *failure) {
    if (list->count == list->capacity) {
        size_t capacity = list->capacity ? list->capacity * 2 : 8;
        GoldFailure *grown = realloc(list->items, capacity * sizeof(GoldFailure));
        if (grown == NULL) return false;
        list->items = grown;
        list->capacity = capacity;
    }
    list->items[list->count++] = *failure;
    return true;
}

/* Several errors: the top-level fields are those of the first one; the list is copied into the arena. */
static GoldError finish_errors(GoldParseResult *result, const FailureList *errors, GoldToken *tree, bool truncated) {
    GoldFailure *copy = gold_arena_dup(&result->arena, errors->items, errors->count * sizeof(GoldFailure));
    if (copy == NULL) return GOLD_ERROR_NO_MEMORY;
    apply_single(result, &errors->items[0]);
    result->errors = copy;
    result->error_count = errors->count;
    result->tree = tree;
    result->truncated = truncated;
    return GOLD_OK;
}

/* Cuts the stack at the deepest entry that accepts `symbol`; false if no entry does (or out of memory: *ok). */
static bool resync(GoldLalrMachine *machine, size_t symbol, bool *ok) {
    size_t height = machine->height;
    for (;;) {
        if (gold_lalr_accepts_at(machine, height, symbol, ok)) {
            gold_lalr_truncate(machine, height);
            return true;
        }
        if (!*ok || height == 0) return false;
        height--;
    }
}

static GoldError resolve_sync_tokens(const GoldGrammar *grammar, const GoldParserOptions *options, bool **flags_out) {
    *flags_out = NULL;
    if (options->sync_token_count == 0) return GOLD_OK;
    bool *flags = calloc(grammar->symbol_count, sizeof(bool));
    if (flags == NULL) return GOLD_ERROR_NO_MEMORY;
    for (size_t n = 0; n < options->sync_token_count; n++) {
        bool found = false;
        for (size_t i = 0; i < grammar->symbol_count; i++) {
            if (grammar->symbols[i].kind == GOLD_SYMBOL_TERMINAL && strcmp(grammar->symbols[i].name, options->sync_tokens[n]) == 0) {
                flags[i] = true;
                found = true;
                break;
            }
        }
        if (!found) {
            free(flags);
            return GOLD_ERROR_UNKNOWN_SYNC_TOKEN;
        }
    }
    *flags_out = flags;
    return GOLD_OK;
}

static GoldError run(GoldParser *parser, const uint16_t *units, size_t length, const GoldParserOptions *options,
                     GoldParseResult *result) {
    if (length == 0) return GOLD_OK; /* accept, no tokens */

    const GoldGrammar *grammar = parser->grammar;
    const GoldTrace *trace = &options->trace;
    bool *sync = NULL;
    GoldError error = resolve_sync_tokens(grammar, options, &sync);
    if (error != GOLD_OK) return error;
    bool recover = sync != NULL;

    GoldLexer lexer;
    gold_lexer_init_in(&lexer, &result->arena, &parser->tables, units, length, trace);
    GoldLalrMachine machine;
    gold_lalr_init(&machine, &result->arena, &parser->tables, options->trim_reductions, trace);
    FailureList errors = {NULL, 0, 0};

    bool skipping = false; /* after a syntax error: dropping tokens until a synchronizing token */
    GoldToken *pending = NULL;
    error = GOLD_OK;
    for (;;) {
        if (pending == NULL) {
            GoldToken *read = gold_lexer_next(&lexer);
            if (read == NULL) { /* out of memory (a complete text never needs more) */
                error = GOLD_ERROR_NO_MEMORY;
                break;
            }
            pending = read;
            if (lexer.status != GOLD_LEX_OK) {
                GoldParseStatus status = lexer.status == GOLD_LEX_LEXICAL_ERROR ? GOLD_PARSE_LEXICAL_ERROR
                                         : lexer.status == GOLD_LEX_TOKEN_ERROR ? GOLD_PARSE_TOKEN_ERROR
                                                                                : GOLD_PARSE_COMMENT_ERROR;
                GoldFailure failure = make_failure(status, read);
                bool broken = lexer.status == GOLD_LEX_TOKEN_ERROR;
                pending = NULL;
                if (!recover || broken) {
                    if (errors.count > 0) {
                        if (!failure_append(&errors, &failure)) error = GOLD_ERROR_NO_MEMORY;
                        else error = finish_errors(result, &errors, NULL, false);
                    } else {
                        apply_single(result, &failure);
                    }
                    break;
                }
                /* lexical and comment errors: report, drop the token, go on */
                if (!failure_append(&errors, &failure)) {
                    error = GOLD_ERROR_NO_MEMORY;
                    break;
                }
                if (errors.count >= options->max_errors) {
                    error = finish_errors(result, &errors, NULL, true);
                    break;
                }
                continue;
            }
        }
        GoldToken *token = pending;
        size_t symbol = token->symbol;
        bool at_end = grammar->symbols[symbol].kind == GOLD_SYMBOL_EOF;

        if (skipping) {
            /* Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts. */
            bool ok = true;
            bool resumed = (sync[symbol] || at_end) && resync(&machine, symbol, &ok);
            if (!ok) {
                error = GOLD_ERROR_NO_MEMORY;
                break;
            }
            if (!resumed) {
                if (at_end) {
                    error = finish_errors(result, &errors, NULL, false);
                    break;
                }
                pending = NULL;
                continue;
            }
            skipping = false;
        }

        if (trace->write != NULL) {
            GoldBuf value;
            gold_buf_init(&value);
            if (token->data != NULL) gold_buf_put_utf16(&value, token->data, token->data_length);
            GOLD_TRACE(trace, "Token Read: Lalr=%zu Symbol=%s[%zu] Value='%s'", machine.state, grammar->symbols[symbol].name,
                       symbol, token->data != NULL ? gold_buf_cstr(&value) : "(null)");
            gold_buf_free(&value);
        }
        GoldLalrStep step = gold_lalr_feed(&machine, token);
        if (step == GOLD_LALR_NO_MEMORY) {
            error = GOLD_ERROR_NO_MEMORY;
            break;
        }
        if (step == GOLD_LALR_SYNTAX_ERROR) {
            GoldFailure failure = make_failure(GOLD_PARSE_SYNTAX_ERROR, token);
            failure.lalr_state = (long)machine.state;
            size_t count = 0;
            size_t *stack = gold_lalr_error_stack(&machine, &result->arena, &count);
            if (stack == NULL) {
                error = GOLD_ERROR_NO_MEMORY;
                break;
            }
            failure.lalr_stack = stack;
            failure.lalr_stack_count = count;
            if (!recover) {
                apply_single(result, &failure);
                break;
            }
            if (!failure_append(&errors, &failure)) {
                error = GOLD_ERROR_NO_MEMORY;
                break;
            }
            if (errors.count >= options->max_errors) {
                error = finish_errors(result, &errors, NULL, true);
                break;
            }
            skipping = true; /* the offending token is looked at again: it may be the synchronizing token */
            continue;
        }
        pending = NULL;
        if (step == GOLD_LALR_ACCEPT) {
            GoldToken *root = gold_lalr_top(&machine);
            if (errors.count > 0) {
                error = finish_errors(result, &errors, root, false);
            } else {
                result->status = GOLD_PARSE_ACCEPT;
                result->token = root;
                result->tree = recover ? root : NULL;
            }
            break;
        }
    }

    free(errors.items);
    free(sync);
    gold_lalr_free(&machine);
    gold_lexer_free(&lexer); /* its tokens live in the result arena; only the comment stack is freed */
    return error;
}

static GoldError finish(GoldError error, GoldParseResult *result) {
    if (error != GOLD_OK) {
        gold_parse_result_free(result);
        if (error == GOLD_ERROR_NO_MEMORY) result->status = GOLD_PARSE_MEMORY_ERROR;
    }
    return error;
}

GoldError gold_parser_parse(GoldParser *parser, const uint16_t *units, size_t length, const GoldParserOptions *options,
                            GoldParseResult *result) {
    result_init(result);
    return finish(run(parser, units, length, options, result), result);
}

GoldError gold_parser_parse_utf8(GoldParser *parser, const char *text, size_t length, const GoldParserOptions *options,
                                 GoldParseResult *result) {
    result_init(result);
    size_t count = gold_utf8_to_utf16(text, length, NULL);
    uint16_t *units = gold_arena_alloc(&result->arena, (count + 1) * sizeof(uint16_t));
    if (units == NULL) return finish(GOLD_ERROR_NO_MEMORY, result);
    gold_utf8_to_utf16(text, length, units);
    return finish(run(parser, units, count, options, result), result);
}

GoldError gold_parser_parse_file(GoldParser *parser, const char *path, const GoldParserOptions *options,
                                 GoldParseResult *result) {
    GoldText text;
    GoldError error = gold_text_from_file(&text, path);
    if (error != GOLD_OK) {
        result_init(result);
        return error;
    }
    result_init(result);
    uint16_t *units = gold_arena_alloc(&result->arena, (text.length + 1) * sizeof(uint16_t));
    size_t length = text.length;
    if (units != NULL && length > 0) memcpy(units, text.units, length * sizeof(uint16_t));
    gold_text_free(&text);
    if (units == NULL) return finish(GOLD_ERROR_NO_MEMORY, result);
    return finish(run(parser, units, length, options, result), result);
}
