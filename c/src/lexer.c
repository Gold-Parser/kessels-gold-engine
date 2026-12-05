/* Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
 * Lexer-only and chunked access to the tokenizer (comments and white space handled). The parser reads its tokens
 * through this struct, so both always agree. */
#include <stdlib.h>
#include <string.h>

#include "gold.h"
#include "trace.h"

static void lexer_setup(GoldLexer *lexer, GoldArena *arena, const GoldFlatTables *tables, const GoldTrace *trace) {
    memset(lexer, 0, sizeof *lexer);
    lexer->tables = tables;
    gold_arena_init(&lexer->own_arena);
    lexer->arena = arena != NULL ? arena : &lexer->own_arena;
    if (trace != NULL) lexer->trace = *trace;
    lexer->status = GOLD_LEX_OK;
}

void gold_lexer_init_in(GoldLexer *lexer, GoldArena *arena, const GoldFlatTables *tables, const uint16_t *units,
                        size_t length, const GoldTrace *trace) {
    lexer_setup(lexer, arena, tables, trace);
    gold_tokenizer_init(&lexer->tokenizer, tables, units, length, 1, 1, 0, true);
}

void gold_lexer_init(GoldLexer *lexer, const GoldFlatTables *tables, const uint16_t *units, size_t length,
                     const GoldTrace *trace) {
    gold_lexer_init_in(lexer, NULL, tables, units, length, trace);
}

void gold_lexer_init_streaming(GoldLexer *lexer, const GoldFlatTables *tables, const GoldTrace *trace) {
    lexer_setup(lexer, NULL, tables, trace);
    lexer->streaming = true;
    gold_tokenizer_init(&lexer->tokenizer, tables, NULL, 0, 1, 1, 0, false);
}

void gold_lexer_free(GoldLexer *lexer) {
    free(lexer->comments);
    lexer->comments = NULL;
    lexer->comment_count = lexer->comment_capacity = 0;
    gold_arena_free(&lexer->own_arena);
}

GoldError gold_lexer_feed_units(GoldLexer *lexer, const uint16_t *chunk, size_t count) {
    if (!lexer->streaming) return GOLD_ERROR_NOT_STREAMING;
    const GoldTokenizer *old = &lexer->tokenizer;
    if (old->complete) return GOLD_ERROR_FEED_AFTER_FINISH;
    size_t rest = old->length - old->position;
    uint16_t *joined = gold_arena_alloc(lexer->arena, (rest + count + 1) * sizeof(uint16_t));
    if (joined == NULL) return GOLD_ERROR_NO_MEMORY;
    memcpy(joined, old->units + old->position, rest * sizeof(uint16_t));
    memcpy(joined + rest, chunk, count * sizeof(uint16_t));
    gold_tokenizer_init(&lexer->tokenizer, lexer->tables, joined, rest + count, old->line, old->column,
                        gold_tokenizer_offset(old), false);
    return GOLD_OK;
}

GoldError gold_lexer_feed_utf8(GoldLexer *lexer, const char *chunk, size_t length) {
    size_t count = gold_utf8_to_utf16(chunk, length, NULL);
    uint16_t *units = malloc((count + 1) * sizeof(uint16_t));
    if (units == NULL) return GOLD_ERROR_NO_MEMORY;
    gold_utf8_to_utf16(chunk, length, units);
    GoldError error = gold_lexer_feed_units(lexer, units, count);
    free(units);
    return error;
}

void gold_lexer_finish(GoldLexer *lexer) {
    if (lexer->streaming) lexer->tokenizer.complete = true;
}

static GoldToken *fail(GoldLexer *lexer, GoldLexStatus status, GoldToken *token) {
    lexer->status = status;
    lexer->error_token = token;
    return token;
}

static bool push_comment(GoldLexer *lexer, GoldToken *token) {
    if (lexer->comment_count == lexer->comment_capacity) {
        size_t capacity = lexer->comment_capacity ? lexer->comment_capacity * 2 : 8;
        GoldToken **grown = realloc(lexer->comments, capacity * sizeof(GoldToken *));
        if (grown == NULL) return false;
        lexer->comments = grown;
        lexer->comment_capacity = capacity;
    }
    lexer->comments[lexer->comment_count++] = token;
    return true;
}

GoldToken *gold_lexer_next(GoldLexer *lexer) {
    const GoldGrammar *grammar = lexer->tables->grammar;
    for (;;) {
        if (lexer->skipping_line) {
            if (!gold_tokenizer_skip_line_comment(&lexer->tokenizer)) {
                lexer->status = GOLD_LEX_NEED_MORE;
                return NULL;
            }
            lexer->skipping_line = false;
        }

        GoldError error;
        GoldToken *token = gold_tokenizer_next(&lexer->tokenizer, lexer->arena, &error);
        if (token == NULL) {
            lexer->status = error == GOLD_OK ? GOLD_LEX_NEED_MORE : GOLD_LEX_MEMORY_ERROR;
            return NULL;
        }
        GoldSymbolKind kind = grammar->symbols[token->symbol].kind;

        if (lexer->comment_count > 0) {
            switch (kind) {
            case GOLD_SYMBOL_COMMENT_START:
                if (!push_comment(lexer, token)) {
                    lexer->status = GOLD_LEX_MEMORY_ERROR;
                    return NULL;
                }
                break;
            case GOLD_SYMBOL_COMMENT_END: lexer->comment_count--; break;
            case GOLD_SYMBOL_EOF: {
                GoldToken *start = lexer->comments[lexer->comment_count - 1];
                lexer->comment_count = 0;
                return fail(lexer, GOLD_LEX_COMMENT_ERROR, start);
            }
            default: break;
            }
            continue;
        }

        switch (kind) {
        case GOLD_SYMBOL_COMMENT_START:
            gold_trace_line(&lexer->trace, "Parse: skipping comment.");
            if (!push_comment(lexer, token)) {
                lexer->status = GOLD_LEX_MEMORY_ERROR;
                return NULL;
            }
            break;
        case GOLD_SYMBOL_COMMENT_LINE: lexer->skipping_line = true; break;
        case GOLD_SYMBOL_ERROR: return fail(lexer, GOLD_LEX_LEXICAL_ERROR, token);
        case GOLD_SYMBOL_WHITESPACE: break;
        case GOLD_SYMBOL_NONTERMINAL: {
            if (lexer->trace.write != NULL) {
                GoldBuf shown;
                gold_buf_init(&shown);
                gold_buf_put_utf16(&shown, token->data, token->data_length);
                GOLD_TRACE(&lexer->trace, "Error: tokenizer returned SYMBOLNONTERMINAL '%s'.", gold_buf_cstr(&shown));
                gold_buf_free(&shown);
            }
            return fail(lexer, GOLD_LEX_TOKEN_ERROR, token);
        }
        default: lexer->status = GOLD_LEX_OK; return token;
        }
    }
}

GoldToken *gold_lexer_next_terminal(GoldLexer *lexer) {
    GoldToken *token = gold_lexer_next(lexer);
    if (token == NULL || lexer->status != GOLD_LEX_OK) return NULL;
    if (lexer->tables->grammar->symbols[token->symbol].kind == GOLD_SYMBOL_EOF) return NULL;
    return token;
}
