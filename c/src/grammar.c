/* Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
 * Character sets, table lookups and the flat lookup tables. */
#include <stdlib.h>
#include <string.h>

#include "gold.h"

#define LINEAR_LIMIT 11
#define ASCII_LIMIT 256
#define MAX_DENSE_LALR_CELLS 4000000u

bool gold_charset_contains(const GoldCharSet *set, uint16_t unit) {
    const uint16_t *units = set->units;
    size_t count = set->count;
    if (count < LINEAR_LIMIT) {
        for (size_t i = 0; i < count; i++) {
            if (units[i] == unit) return true;
        }
        return false;
    }
    size_t low = 0, high = count;
    while (low < high) {
        size_t mid = (low + high) >> 1;
        if (units[mid] < unit) {
            low = mid + 1;
        } else {
            high = mid;
        }
    }
    return low < count && units[low] == unit;
}

static int compare_units(const void *a, const void *b) {
    uint16_t x = *(const uint16_t *)a, y = *(const uint16_t *)b;
    return (x > y) - (x < y);
}

void gold_grammar_prepare(const GoldGrammar *grammar) {
    for (size_t s = 0; s < grammar->dfa_state_count; s++) {
        const GoldDfaState *state = &grammar->dfa_states[s];
        for (size_t e = 0; e < state->edge_count; e++) {
            const GoldCharSet *set = &state->edges[e].character_set;
            bool sorted = true;
            for (size_t i = 1; i < set->count && sorted; i++) sorted = set->units[i - 1] <= set->units[i];
            /* the generated arrays are writable; sorting is what makes the binary search valid */
            if (!sorted) qsort((uint16_t *)(uintptr_t)set->units, set->count, sizeof(uint16_t), compare_units);
        }
    }
}

const GoldDfaEdge *gold_dfa_find_edge(const GoldDfaState *state, uint16_t unit) {
    for (size_t i = 0; i < state->edge_count; i++) {
        if (gold_charset_contains(&state->edges[i].character_set, unit)) return &state->edges[i];
    }
    return NULL;
}

const GoldLalrAction *gold_lalr_find_action(const GoldLalrState *state, size_t symbol) {
    for (size_t i = 0; i < state->action_count; i++) {
        if (state->actions[i].entry == symbol) return &state->actions[i];
    }
    return NULL;
}

static int32_t encode(const GoldLalrAction *action) { return (int32_t)((action->target << 3) | (size_t)action->kind); }

int32_t gold_flat_lalr_cell_slow(const GoldFlatTables *tables, size_t state, size_t symbol) {
    const GoldLalrAction *action = gold_lalr_find_action(&tables->grammar->lalr_states[state], symbol);
    return action ? encode(action) : 0;
}

GoldError gold_flat_tables_init(GoldFlatTables *tables, const GoldGrammar *grammar) {
    gold_grammar_prepare(grammar);
    size_t dfa_count = grammar->dfa_state_count;
    tables->grammar = grammar;
    tables->symbol_count = grammar->symbol_count;
    tables->dfa_ascii = malloc((dfa_count * ASCII_LIMIT + 1) * sizeof(int32_t));
    tables->dfa_accept = malloc((dfa_count + 1) * sizeof(int32_t));
    tables->lalr_dense = NULL;
    if (tables->dfa_ascii == NULL || tables->dfa_accept == NULL) {
        gold_flat_tables_free(tables);
        return GOLD_ERROR_NO_MEMORY;
    }
    for (size_t i = 0; i < dfa_count * ASCII_LIMIT; i++) tables->dfa_ascii[i] = -1;
    for (size_t s = 0; s < dfa_count; s++) {
        const GoldDfaState *state = &grammar->dfa_states[s];
        tables->dfa_accept[s] = state->accept_symbol;
        for (size_t e = 0; e < state->edge_count; e++) {
            for (size_t unit = 0; unit < ASCII_LIMIT; unit++) {
                int32_t *cell = &tables->dfa_ascii[s * ASCII_LIMIT + unit];
                /* the first matching edge wins, like the scan */
                if (*cell < 0 && gold_charset_contains(&state->edges[e].character_set, (uint16_t)unit)) {
                    *cell = (int32_t)state->edges[e].target_state;
                }
            }
        }
    }
    size_t cells = grammar->lalr_state_count * grammar->symbol_count;
    if (cells <= MAX_DENSE_LALR_CELLS) {
        tables->lalr_dense = calloc(cells + 1, sizeof(int32_t));
        if (tables->lalr_dense == NULL) {
            gold_flat_tables_free(tables);
            return GOLD_ERROR_NO_MEMORY;
        }
        for (size_t s = 0; s < grammar->lalr_state_count; s++) {
            const GoldLalrState *state = &grammar->lalr_states[s];
            for (size_t a = 0; a < state->action_count; a++) {
                int32_t *cell = &tables->lalr_dense[s * grammar->symbol_count + state->actions[a].entry];
                if (*cell == 0) *cell = encode(&state->actions[a]); /* the first action wins */
            }
        }
    }
    return GOLD_OK;
}

void gold_flat_tables_free(GoldFlatTables *tables) {
    free(tables->dfa_ascii);
    free(tables->dfa_accept);
    free(tables->lalr_dense);
    tables->dfa_ascii = NULL;
    tables->dfa_accept = NULL;
    tables->lalr_dense = NULL;
}
