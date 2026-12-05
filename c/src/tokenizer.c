/* Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
 * The DFA tokenizer (RetrieveToken / ReadString of the C engine). */
#include "gold.h"

void gold_tokenizer_init(GoldTokenizer *tokenizer, const GoldFlatTables *tables, const uint16_t *units, size_t length,
                         uint32_t line, uint32_t column, uint32_t base, bool complete) {
    tokenizer->tables = tables;
    tokenizer->units = units;
    tokenizer->length = length;
    tokenizer->position = 0;
    tokenizer->base = base;
    tokenizer->line = line;
    tokenizer->column = column;
    tokenizer->complete = complete;
}

uint32_t gold_tokenizer_offset(const GoldTokenizer *tokenizer) { return tokenizer->base + (uint32_t)tokenizer->position; }

static GoldToken *make(GoldArena *arena, size_t symbol, const uint16_t *data, size_t data_length, uint32_t line,
                       uint32_t column, uint32_t offset, uint32_t end_line, uint32_t end_column, uint32_t end_offset,
                       GoldError *error) {
    GoldToken *token = gold_arena_alloc(arena, sizeof(GoldToken));
    if (token == NULL) {
        *error = GOLD_ERROR_NO_MEMORY;
        return NULL;
    }
    token->rule = -1;
    token->symbol = (uint32_t)symbol;
    token->line = line;
    token->column = column;
    token->offset = offset;
    token->end_line = end_line;
    token->end_column = end_column;
    token->end_offset = end_offset;
    token->data = data;
    token->data_length = data_length;
    token->children = NULL;
    token->child_count = 0;
    return token;
}

/* Consumes `count` units and returns their token. */
static GoldToken *read(GoldTokenizer *tk, GoldArena *arena, size_t symbol, size_t count, uint32_t start_line,
                       uint32_t start_column, GoldError *error) {
    const uint16_t *units = tk->units;
    size_t start = tk->position;
    for (size_t n = 0; n < count; n++) {
        uint16_t unit = units[tk->position];
        if (unit == 13 && tk->position + 1 < tk->length && units[tk->position + 1] != 10) {
            tk->line++;
            tk->column = 0;
        }
        if (unit == 10) {
            tk->line++;
            tk->column = 0;
        }
        tk->position++;
        tk->column++;
    }
    return make(arena, symbol, units + start, count, start_line, start_column, tk->base + (uint32_t)start, tk->line,
                tk->column, tk->base + (uint32_t)tk->position, error);
}

GoldToken *gold_tokenizer_next(GoldTokenizer *tk, GoldArena *arena, GoldError *error) {
    *error = GOLD_OK;
    uint32_t start_line = tk->line, start_column = tk->column;
    const uint16_t *units = tk->units;
    size_t length = tk->length;
    if (tk->position >= length) {
        if (!tk->complete) return NULL;
        uint32_t offset = gold_tokenizer_offset(tk);
        return make(arena, GOLD_EOF_SYMBOL, NULL, 0, start_line, start_column, offset, start_line, start_column, offset,
                    error);
    }

    const GoldFlatTables *tables = tk->tables;
    size_t dfa = tables->grammar->initial_dfa_state;
    size_t scanned = 0;
    int64_t accept_dfa = -1;
    size_t accept_length = 0;
    while (tk->position + scanned < length) {
        if (tables->dfa_accept[dfa] >= 0) {
            accept_dfa = (int64_t)dfa;
            accept_length = scanned;
        }
        int64_t next = gold_flat_dfa_next(tables, dfa, units[tk->position + scanned]);
        if (next < 0) break;
        dfa = (size_t)next;
        scanned++;
    }

    if (!tk->complete && tk->position + scanned >= length) return NULL; /* the match might still grow */
    if (tables->dfa_accept[dfa] >= 0) {
        return read(tk, arena, (size_t)tables->dfa_accept[dfa], scanned, start_line, start_column, error);
    }
    if (accept_dfa >= 0) {
        return read(tk, arena, (size_t)tables->dfa_accept[accept_dfa], accept_length, start_line, start_column, error);
    }
    return read(tk, arena, GOLD_ERROR_SYMBOL, 1, start_line, start_column, error);
}

bool gold_tokenizer_skip_line_comment(GoldTokenizer *tk) {
    const uint16_t *units = tk->units;
    size_t length = tk->length;
    while (tk->position < length && units[tk->position] != 13 && units[tk->position] != 10) tk->position++;
    if (!tk->complete &&
        (tk->position >= length || (units[tk->position] == 13 && tk->position + 1 >= length))) {
        return false;
    }
    if (tk->position < length && units[tk->position] == 13) tk->position++;
    if (tk->position < length && units[tk->position] == 10) tk->position++;
    tk->line++;
    tk->column = 1;
    return true;
}
