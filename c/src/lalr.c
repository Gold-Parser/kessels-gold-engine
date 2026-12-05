/* Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
 * The LALR(1) machine (the C engine's ParseToken), iterative. */
#include <stdlib.h>
#include <string.h>

#include "gold.h"
#include "trace.h"

void gold_lalr_init(GoldLalrMachine *machine, GoldArena *arena, const GoldFlatTables *tables, bool trim_reductions,
                    const GoldTrace *trace) {
    memset(machine, 0, sizeof *machine);
    machine->tables = tables;
    machine->grammar = tables->grammar;
    machine->trim_reductions = trim_reductions;
    if (trace != NULL) machine->trace = *trace;
    machine->arena = arena;
    machine->state = tables->grammar->initial_lalr_state;
    machine->start_state = machine->state;
}

void gold_lalr_free(GoldLalrMachine *machine) {
    free(machine->stack);
    free(machine->journal);
    machine->stack = NULL;
    machine->journal = NULL;
    machine->height = machine->capacity = machine->journal_count = machine->journal_capacity = 0;
}

GoldToken *gold_lalr_top(const GoldLalrMachine *machine) {
    return machine->height == 0 ? NULL : machine->stack[machine->height - 1].token;
}

size_t *gold_lalr_error_stack(const GoldLalrMachine *machine, GoldArena *arena, size_t *count) {
    size_t total = machine->low + machine->journal_count + 1;
    size_t *states = gold_arena_alloc(arena, total * sizeof(size_t));
    if (states == NULL) {
        *count = 0;
        return NULL;
    }
    size_t n = 0;
    for (size_t i = 0; i < machine->low; i++) states[n++] = machine->stack[i].state_before_shift;
    for (size_t i = machine->journal_count; i > 0; i--) states[n++] = machine->journal[i - 1];
    states[n++] = machine->start_state;
    *count = n;
    return states;
}

#define CYCLE_GUARD 10000

bool gold_lalr_accepts(const GoldGrammar *grammar, const size_t *states, size_t count, size_t symbol, bool *ok) {
    *ok = true;
    size_t capacity = count + 64;
    size_t *stack = malloc(capacity * sizeof(size_t));
    if (stack == NULL) {
        *ok = false;
        return false;
    }
    memcpy(stack, states, count * sizeof(size_t));
    size_t height = count;
    bool result = false;
    for (int guard = 0; guard < CYCLE_GUARD; guard++) { /* guards against cyclic (malformed) tables */
        const GoldLalrAction *action = gold_lalr_find_action(&grammar->lalr_states[stack[height - 1]], symbol);
        if (action == NULL) break;
        if (action->kind != GOLD_ACTION_REDUCE) { /* shift or accept */
            result = true;
            break;
        }
        const GoldRule *rule = &grammar->rules[action->target];
        if (height <= rule->symbol_count) break;
        height -= rule->symbol_count;
        const GoldLalrAction *go = gold_lalr_find_action(&grammar->lalr_states[stack[height - 1]], rule->head);
        if (go == NULL || (go->kind != GOLD_ACTION_SHIFT && go->kind != GOLD_ACTION_GOTO)) break;
        if (height == capacity) {
            size_t *grown = realloc(stack, capacity * 2 * sizeof(size_t));
            if (grown == NULL) {
                *ok = false;
                break;
            }
            stack = grown;
            capacity *= 2;
        }
        stack[height++] = go->target;
    }
    free(stack);
    return result;
}

static size_t state_at(const GoldLalrMachine *machine, size_t i) {
    return i < machine->height ? machine->stack[i].state_before_shift : machine->state;
}

bool gold_lalr_accepts_at(const GoldLalrMachine *machine, size_t cut, size_t symbol, bool *ok) {
    *ok = true;
    size_t base_height = cut;
    size_t *extra = NULL;
    size_t extra_count = 0, extra_capacity = 0;
    bool result = false;
    for (int guard = 0; guard < CYCLE_GUARD; guard++) { /* guards against cyclic (malformed) tables */
        size_t top_state = extra_count > 0 ? extra[extra_count - 1] : state_at(machine, base_height);
        int32_t cell = gold_flat_lalr_cell(machine->tables, top_state, symbol);
        if (cell == 0) break;
        if ((cell & 7) != GOLD_ACTION_REDUCE) { /* shift or accept */
            result = true;
            break;
        }
        const GoldRule *rule = &machine->grammar->rules[(size_t)cell >> 3];
        size_t pops = rule->symbol_count;
        while (pops > 0 && extra_count > 0) {
            extra_count--;
            pops--;
        }
        if (pops > base_height) break;
        base_height -= pops;
        size_t go_state = extra_count > 0 ? extra[extra_count - 1] : state_at(machine, base_height);
        int32_t go = gold_flat_lalr_cell(machine->tables, go_state, rule->head);
        int32_t go_kind = go & 7;
        if (go == 0 || (go_kind != GOLD_ACTION_SHIFT && go_kind != GOLD_ACTION_GOTO)) break;
        if (extra_count == extra_capacity) {
            size_t capacity = extra_capacity ? extra_capacity * 2 : 16;
            size_t *grown = realloc(extra, capacity * sizeof(size_t));
            if (grown == NULL) {
                *ok = false;
                break;
            }
            extra = grown;
            extra_capacity = capacity;
        }
        extra[extra_count++] = (size_t)go >> 3;
    }
    free(extra);
    return result;
}

void gold_lalr_truncate(GoldLalrMachine *machine, size_t cut) {
    if (cut < machine->height) {
        machine->state = machine->stack[cut].state_before_shift;
        machine->height = cut;
    }
}

static bool push_entry(GoldLalrMachine *machine, GoldToken *token, size_t state) {
    if (machine->height == machine->capacity) {
        size_t capacity = machine->capacity ? machine->capacity * 2 : 256;
        GoldLalrEntry *grown = realloc(machine->stack, capacity * sizeof(GoldLalrEntry));
        if (grown == NULL) return false;
        machine->stack = grown;
        machine->capacity = capacity;
    }
    machine->stack[machine->height].token = token;
    machine->stack[machine->height].state_before_shift = state;
    machine->height++;
    return true;
}

/* Remembers the state popped below the starting height, for exact expected symbols. */
static bool journal_pop(GoldLalrMachine *machine) {
    if (machine->height <= machine->low) {
        machine->low = machine->height - 1;
        if (machine->journal_count == machine->journal_capacity) {
            size_t capacity = machine->journal_capacity ? machine->journal_capacity * 2 : 16;
            size_t *grown = realloc(machine->journal, capacity * sizeof(size_t));
            if (grown == NULL) return false;
            machine->journal = grown;
            machine->journal_capacity = capacity;
        }
        machine->journal[machine->journal_count++] = machine->stack[machine->height - 1].state_before_shift;
    }
    return true;
}

static GoldLalrStep advance(GoldLalrMachine *machine, GoldToken *token, size_t target, bool shift) {
    size_t previous = machine->state;
    machine->state = target;
    GOLD_TRACE(&machine->trace, "%s: Lalr=%zu", shift ? "LALR Shift" : "LALR Goto", machine->state);
    if (!push_entry(machine, token, previous)) return GOLD_LALR_NO_MEMORY;
    return shift ? GOLD_LALR_SHIFT : GOLD_LALR_GOTO;
}

/* A goto/shift of a nonterminal; returns the step, or GOLD_LALR_SYNTAX_ERROR when the table has no such action. */
static GoldLalrStep step_nonterminal(GoldLalrMachine *machine, GoldToken *token) {
    int32_t cell = gold_flat_lalr_cell(machine->tables, machine->state, token->symbol);
    int32_t kind = cell & 7;
    if (cell == 0 || (kind != GOLD_ACTION_GOTO && kind != GOLD_ACTION_SHIFT)) return GOLD_LALR_SYNTAX_ERROR;
    return advance(machine, token, (size_t)cell >> 3, kind == GOLD_ACTION_SHIFT);
}

static void trace_pop(const GoldLalrMachine *machine, const GoldLalrEntry *popped, size_t rule_symbol) {
    if (machine->trace.write == NULL) return;
    const GoldGrammar *grammar = machine->grammar;
    const GoldToken *token = popped->token;
    const char *name = grammar->symbols[token->symbol].name;
    const char *rule_name = grammar->symbols[rule_symbol].name;
    if (token->data != NULL) {
        GoldBuf value;
        gold_buf_init(&value);
        gold_buf_put_utf16(&value, token->data, token->data_length);
        GOLD_TRACE(&machine->trace, "  + Symbol=%s[%u] RuleSymbol=%s[%zu] Value='%s' Lalr=%zu", name, token->symbol,
                   rule_name, rule_symbol, gold_buf_cstr(&value), popped->state_before_shift);
        gold_buf_free(&value);
    } else {
        GOLD_TRACE(&machine->trace, "  + Symbol=%s[%u] RuleSymbol=%s[%zu] Lalr=%zu", name, token->symbol, rule_name,
                   rule_symbol, popped->state_before_shift);
    }
}

/* Performs one reduction; returns SYNTAX_ERROR when the stack or the tables are corrupt, NO_MEMORY, or SHIFT/GOTO. */
static GoldLalrStep reduce(GoldLalrMachine *machine, GoldToken *input, size_t rule_index) {
    const GoldGrammar *grammar = machine->grammar;
    const GoldRule *rule = &grammar->rules[rule_index];
    GOLD_TRACE(&machine->trace, "LALR Reduce: Lalr=%zu TargetRule=%s[%zu] ==> %s", machine->state,
               grammar->symbols[rule->head].name, rule->head, rule->description);
    size_t count = rule->symbol_count;

    if (machine->trim_reductions && count == 1 && grammar->symbols[rule->symbols[0]].kind == GOLD_SYMBOL_NONTERMINAL) {
        gold_trace_line(&machine->trace, "LALR TrimReduction.");
        if (machine->height == 0) return GOLD_LALR_SYNTAX_ERROR;
        if (!journal_pop(machine)) return GOLD_LALR_NO_MEMORY;
        GoldLalrEntry entry = machine->stack[--machine->height];
        machine->state = entry.state_before_shift;
        entry.token->symbol = (uint32_t)rule->head;
        return step_nonterminal(machine, entry.token);
    }

    if (machine->height < count) return GOLD_LALR_SYNTAX_ERROR;
    GoldToken *reduction = gold_arena_alloc(machine->arena, sizeof(GoldToken));
    GoldToken **children = gold_arena_alloc(machine->arena, count * sizeof(GoldToken *) + 1);
    if (reduction == NULL || children == NULL) return GOLD_LALR_NO_MEMORY;
    reduction->rule = (int32_t)rule_index;
    reduction->symbol = (uint32_t)rule->head;
    reduction->line = reduction->end_line = input->line;
    reduction->column = reduction->end_column = input->column;
    reduction->offset = reduction->end_offset = input->offset;
    reduction->data = NULL;
    reduction->data_length = 0;
    reduction->children = children;
    reduction->child_count = count;
    for (size_t i = count; i > 0; i--) {
        if (!journal_pop(machine)) return GOLD_LALR_NO_MEMORY;
        GoldLalrEntry popped = machine->stack[--machine->height];
        trace_pop(machine, &popped, rule->symbols[i - 1]);
        children[i - 1] = popped.token;
        machine->state = popped.state_before_shift;
        if (i == count) {
            reduction->end_line = popped.token->end_line;
            reduction->end_column = popped.token->end_column;
            reduction->end_offset = popped.token->end_offset;
        }
        reduction->line = popped.token->line;
        reduction->column = popped.token->column;
        reduction->offset = popped.token->offset;
    }
    GOLD_TRACE(&machine->trace, "Calling Lalr 1: Lalr=%zu Symbol=%s[%zu]", machine->state, grammar->symbols[rule->head].name,
               rule->head);
    GoldLalrStep step = step_nonterminal(machine, reduction);
    if (step == GOLD_LALR_SYNTAX_ERROR || step == GOLD_LALR_NO_MEMORY) return step;
    GOLD_TRACE(&machine->trace, "Calling Lalr 2: Lalr=%zu Symbol=%s[%u]", machine->state,
               grammar->symbols[input->symbol].name, input->symbol);
    return step;
}

GoldLalrStep gold_lalr_feed(GoldLalrMachine *machine, GoldToken *input) {
    machine->start_state = machine->state;
    machine->low = machine->height;
    machine->journal_count = 0;
    for (;;) {
        int32_t cell = gold_flat_lalr_cell(machine->tables, machine->state, input->symbol);
        if (cell == 0) {
            GOLD_TRACE(&machine->trace, "LALR Syntax error: symbol %u not found in LALR table %zu.", input->symbol,
                       machine->state);
            return GOLD_LALR_SYNTAX_ERROR;
        }
        size_t target = (size_t)cell >> 3;
        switch (cell & 7) {
        case GOLD_ACTION_ACCEPT: GOLD_TRACE(&machine->trace, "LALR Accept: Target=%zu", target); return GOLD_LALR_ACCEPT;
        case GOLD_ACTION_SHIFT: return advance(machine, input, target, true);
        case GOLD_ACTION_GOTO: return advance(machine, input, target, false);
        case GOLD_ACTION_REDUCE: {
            GoldLalrStep step = reduce(machine, input, target);
            if (step == GOLD_LALR_SYNTAX_ERROR || step == GOLD_LALR_NO_MEMORY) return step;
            break;
        }
        default: return GOLD_LALR_SYNTAX_ERROR;
        }
    }
}
