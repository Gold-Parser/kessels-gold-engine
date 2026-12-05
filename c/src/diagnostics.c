/* Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
 * Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md). Added on top of the engine port;
 * the layout is identical in every language port. Data built here is allocated from the arena you pass. */
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>

#include "gold.h"

#define MAX_FOUND_UNITS 40
#define MAX_LISTED 6
#define MAX_SUGGEST_UNITS 64

/* printf into the arena */
static char *arena_printf(GoldArena *arena, const char *format, ...) {
    va_list args;
    va_start(args, format);
    va_list again;
    va_copy(again, args);
    int needed = vsnprintf(NULL, 0, format, args);
    va_end(args);
    char *text = NULL;
    if (needed >= 0) {
        text = gold_arena_alloc(arena, (size_t)needed + 1);
        if (text != NULL) vsnprintf(text, (size_t)needed + 1, format, again);
    }
    va_end(again);
    return text;
}

static char *utf16_to_arena(GoldArena *arena, const uint16_t *units, size_t count) {
    GoldBuf buf;
    gold_buf_init(&buf);
    gold_buf_put_utf16(&buf, units, count);
    char *text = buf.failed ? NULL : gold_arena_strndup(arena, gold_buf_cstr(&buf), buf.length);
    gold_buf_free(&buf);
    return text;
}

/* ---- expected symbols ---- */

static size_t *collect(GoldArena *arena, const GoldGrammar *grammar, const bool *present, const size_t *stack,
                       size_t stack_count, size_t *count) {
    size_t *out = gold_arena_alloc(arena, (grammar->symbol_count + 1) * sizeof(size_t));
    *count = 0;
    if (out == NULL) return NULL;
    static const GoldSymbolKind kinds[2] = {GOLD_SYMBOL_TERMINAL, GOLD_SYMBOL_EOF};
    for (int k = 0; k < 2; k++) {
        for (size_t i = 0; i < grammar->symbol_count; i++) {
            if (grammar->symbols[i].kind != kinds[k]) continue;
            if (present != NULL && !present[i]) continue;
            if (stack != NULL) {
                bool ok;
                if (!gold_lalr_accepts(grammar, stack, stack_count, i, &ok)) {
                    if (!ok) return NULL;
                    continue;
                }
            }
            out[(*count)++] = i;
        }
    }
    return out;
}

size_t *gold_expected_symbols(GoldArena *arena, const GoldGrammar *grammar, long lalr_state, size_t *count) {
    *count = 0;
    if (lalr_state < 0 || (size_t)lalr_state >= grammar->lalr_state_count) return NULL;
    bool *present = calloc(grammar->symbol_count + 1, sizeof(bool));
    if (present == NULL) return NULL;
    const GoldLalrState *state = &grammar->lalr_states[lalr_state];
    for (size_t i = 0; i < state->action_count; i++) {
        if (state->actions[i].kind != GOLD_ACTION_GOTO) present[state->actions[i].entry] = true;
    }
    size_t *result = collect(arena, grammar, present, NULL, 0, count);
    free(present);
    return result;
}

size_t *gold_exact_expected_symbols(GoldArena *arena, const GoldGrammar *grammar, const size_t *stack, size_t stack_count,
                                    size_t *count) {
    *count = 0;
    if (stack_count == 0) return NULL;
    for (size_t i = 0; i < stack_count; i++) {
        if (stack[i] >= grammar->lalr_state_count) return NULL;
    }
    return collect(arena, grammar, NULL, stack, stack_count, count);
}

/* ---- did you mean ---- */

static uint16_t fold(uint16_t unit) { return (unit >= 65 && unit <= 90) ? (uint16_t)(unit + 32) : unit; }

static bool word_like(const uint16_t *units, size_t count) {
    if (count == 0 || (units[0] >= 48 && units[0] <= 57)) return false;
    for (size_t i = 0; i < count; i++) {
        uint16_t u = units[i];
        if (!((u >= 65 && u <= 90) || (u >= 97 && u <= 122) || (u >= 48 && u <= 57) || u == 95)) return false;
    }
    return true;
}

static size_t min3(size_t a, size_t b, size_t c) {
    size_t m = a < b ? a : b;
    return m < c ? m : c;
}

size_t gold_edit_distance(const uint16_t *left, size_t n, const uint16_t *right, size_t m) {
    if (n == 0) return m;
    size_t *rows = malloc(3 * (m + 1) * sizeof(size_t));
    if (rows == NULL) return (size_t)-1;
    size_t *previous2 = rows, *previous = rows + (m + 1), *row = rows + 2 * (m + 1);
    for (size_t j = 0; j <= m; j++) {
        previous2[j] = 0;
        previous[j] = j;
    }
    for (size_t i = 1; i <= n; i++) {
        row[0] = i;
        for (size_t j = 1; j <= m; j++) {
            size_t cost = fold(left[i - 1]) == fold(right[j - 1]) ? 0 : 1;
            row[j] = min3(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + cost);
            if (i > 1 && j > 1 && fold(left[i - 1]) == fold(right[j - 2]) && fold(left[i - 2]) == fold(right[j - 1])) {
                if (previous2[j - 2] + 1 < row[j]) row[j] = previous2[j - 2] + 1;
            }
        }
        size_t *tmp = previous2;
        previous2 = previous;
        previous = row;
        row = tmp;
    }
    size_t distance = previous[m];
    free(rows);
    return distance;
}

bool gold_lexes_as(const GoldGrammar *grammar, size_t symbol, const uint16_t *units, size_t count) {
    size_t state = grammar->initial_dfa_state;
    for (size_t i = 0; i < count; i++) {
        const GoldDfaEdge *edge = gold_dfa_find_edge(&grammar->dfa_states[state], units[i]);
        if (edge == NULL) return false;
        state = edge->target_state;
    }
    return grammar->dfa_states[state].accept_symbol == (int)symbol;
}

/* UTF-8 name to UTF-16 in a malloc'd buffer (caller frees); *count gets the units. */
static uint16_t *name_units(const char *name, size_t *count) {
    size_t n = gold_utf8_to_utf16(name, strlen(name), NULL);
    uint16_t *units = malloc((n + 1) * sizeof(uint16_t));
    if (units == NULL) return NULL;
    gold_utf8_to_utf16(name, strlen(name), units);
    *count = n;
    return units;
}

static bool units_equal(const uint16_t *a, size_t an, const uint16_t *b, size_t bn) {
    return an == bn && (an == 0 || memcmp(a, b, an * sizeof(uint16_t)) == 0);
}

/* A keyword of the expected set that looks like the found word (a typo of it), or false. */
static bool did_you_mean(GoldArena *arena, const GoldGrammar *grammar, size_t found_symbol, const uint16_t *found,
                         size_t found_count, const size_t *expected, size_t expected_count, GoldHint *hint, bool *oom) {
    if (found_count < 2 || found_count > MAX_SUGGEST_UNITS || !word_like(found, found_count)) return false;
    size_t own_count;
    uint16_t *own = name_units(grammar->symbols[found_symbol].name, &own_count);
    if (own == NULL) {
        *oom = true;
        return false;
    }
    bool same = units_equal(own, own_count, found, found_count);
    free(own);
    if (same) return false; /* right spelling, wrong place */

    size_t best_distance = 0;
    const char *best_name = NULL;
    for (size_t e = 0; e < expected_count; e++) {
        size_t symbol = expected[e];
        if (grammar->symbols[symbol].kind != GOLD_SYMBOL_TERMINAL || symbol == found_symbol) continue;
        const char *name = grammar->symbols[symbol].name;
        size_t candidate_count;
        uint16_t *candidate = name_units(name, &candidate_count);
        if (candidate == NULL) {
            *oom = true;
            return false;
        }
        if (candidate_count >= 2 && word_like(candidate, candidate_count) &&
            gold_lexes_as(grammar, symbol, candidate, candidate_count)) {
            size_t distance = gold_edit_distance(found, found_count, candidate, candidate_count);
            size_t longest = found_count > candidate_count ? found_count : candidate_count;
            size_t limit = longest / 3 > 1 ? longest / 3 : 1;
            bool identical = distance == 0 && units_equal(candidate, candidate_count, found, found_count);
            if (!identical && distance <= limit && (best_name == NULL || distance < best_distance)) {
                best_distance = distance;
                best_name = name;
            }
        }
        free(candidate);
    }
    if (best_name == NULL) return false;
    hint->kind = "did-you-mean";
    hint->message = arena_printf(arena, "did you mean `%s`?", best_name);
    hint->replacement = best_name;
    if (hint->message == NULL) *oom = true;
    return hint->message != NULL;
}

/* ---- building the Diagnostic ---- */

static char *quote(GoldArena *arena, const uint16_t *data, size_t count) {
    GoldBuf buf;
    gold_buf_init(&buf);
    gold_buf_putc(&buf, '`');
    size_t shown = count < MAX_FOUND_UNITS ? count : MAX_FOUND_UNITS;
    for (size_t i = 0; i < shown; i++) {
        if (data[i] >= 32 && data[i] <= 126) {
            gold_buf_putc(&buf, (char)data[i]);
        } else {
            gold_buf_printf(&buf, "[%04X]", (unsigned)data[i]);
        }
    }
    if (count > MAX_FOUND_UNITS) gold_buf_puts(&buf, "...");
    gold_buf_putc(&buf, '`');
    char *text = buf.failed ? NULL : gold_arena_strndup(arena, gold_buf_cstr(&buf), buf.length);
    gold_buf_free(&buf);
    return text;
}

static char *list_names(GoldArena *arena, char *const *names, size_t count) {
    if (count == 1) return names[0];
    GoldBuf buf;
    gold_buf_init(&buf);
    if (count <= MAX_LISTED) {
        for (size_t i = 0; i + 1 < count; i++) {
            if (i > 0) gold_buf_puts(&buf, ", ");
            gold_buf_puts(&buf, names[i]);
        }
        gold_buf_puts(&buf, " or ");
        gold_buf_puts(&buf, names[count - 1]);
    } else {
        gold_buf_puts(&buf, "one of ");
        for (size_t i = 0; i < MAX_LISTED; i++) {
            if (i > 0) gold_buf_puts(&buf, ", ");
            gold_buf_puts(&buf, names[i]);
        }
        gold_buf_printf(&buf, " or %zu more", count - MAX_LISTED);
    }
    char *text = buf.failed ? NULL : gold_arena_strndup(arena, gold_buf_cstr(&buf), buf.length);
    gold_buf_free(&buf);
    return text;
}

bool gold_diagnose(GoldArena *arena, const GoldGrammar *grammar, const GoldFailure *failure, const char *source,
                   GoldDiagnostic *out, GoldError *error) {
    *error = GOLD_OK;
    if (failure->status == GOLD_PARSE_ACCEPT) return false;
    memset(out, 0, sizeof *out);
    out->severity = "error";
    out->source = source;
    if (failure->status == GOLD_PARSE_MEMORY_ERROR) {
        out->code = "memory-error";
        out->message = "out of memory";
        return true;
    }

    const GoldToken *token = failure->token;
    const uint16_t *data = token ? token->data : NULL;
    size_t data_count = token ? token->data_length : 0;
    char *shown = data ? quote(arena, data, data_count) : NULL;
    const char *message = NULL, *label = NULL, *code = NULL;
    bool oom = data && shown == NULL;
    switch (failure->status) {
    case GOLD_PARSE_SYNTAX_ERROR: {
        const char *found = shown ? shown : "end of input";
        size_t count = 0;
        size_t *expected = failure->lalr_stack_count == 0
                               ? gold_expected_symbols(arena, grammar, failure->lalr_state, &count)
                               : gold_exact_expected_symbols(arena, grammar, failure->lalr_stack, failure->lalr_stack_count, &count);
        char **names = gold_arena_alloc(arena, (count + 1) * sizeof(char *));
        const char **raw = gold_arena_alloc(arena, (count + 1) * sizeof(char *));
        if (names == NULL || raw == NULL) {
            *error = GOLD_ERROR_NO_MEMORY;
            return false;
        }
        for (size_t i = 0; i < count; i++) {
            const GoldSymbol *symbol = &grammar->symbols[expected[i]];
            names[i] = symbol->kind == GOLD_SYMBOL_EOF ? "end of input" : arena_printf(arena, "`%s`", symbol->name);
            raw[i] = symbol->name;
            if (names[i] == NULL) oom = true;
        }
        out->expected = raw;
        out->expected_count = count;
        if (token != NULL && data != NULL) {
            GoldHint *hint = gold_arena_alloc(arena, sizeof(GoldHint));
            if (hint == NULL) {
                oom = true;
            } else if (did_you_mean(arena, grammar, token->symbol, data, data_count, expected, count, hint, &oom)) {
                out->hints = hint;
                out->hint_count = 1;
            }
        }
        if (!oom) {
            message = count == 0 ? arena_printf(arena, "unexpected %s", found)
                                 : arena_printf(arena, "expected %s, found %s", list_names(arena, names, count), found);
            label = count == 1 ? arena_printf(arena, "expected %s here", names[0])
                               : (shown ? "unexpected token" : "unexpected end of input");
        }
        code = "syntax-error";
        break;
    }
    case GOLD_PARSE_LEXICAL_ERROR:
        message = arena_printf(arena, "unexpected character %s", shown ? shown : "end of input");
        label = "not recognised";
        code = "lexical-error";
        break;
    case GOLD_PARSE_TOKEN_ERROR:
        message = arena_printf(arena, "invalid token %s", shown ? shown : "end of input");
        label = "invalid token";
        code = "tokenizer-error";
        break;
    default:
        message = "unterminated comment";
        label = "comment starts here";
        code = "comment-error";
        break;
    }
    if (oom || message == NULL) {
        *error = GOLD_ERROR_NO_MEMORY;
        return false;
    }
    out->code = code;
    out->message = message;
    if (token == NULL) return true;

    out->label = label;
    out->range.present = true;
    out->range.start = (GoldPosition){token->offset, token->line, token->column};
    out->range.end = (GoldPosition){token->end_offset, token->end_line, token->end_column};
    out->found.present = true;
    out->found.symbol = grammar->symbols[token->symbol].name;
    out->found.text = data ? utf16_to_arena(arena, data, data_count) : NULL;
    if (data && out->found.text == NULL) {
        *error = GOLD_ERROR_NO_MEMORY;
        return false;
    }
    return true;
}

GoldDiagnostic *gold_diagnose_all(GoldArena *arena, const GoldGrammar *grammar, const GoldParseResult *result,
                                  const char *source, size_t *count, GoldError *error) {
    *error = GOLD_OK;
    size_t total = result->error_count > 0 ? result->error_count : 1;
    GoldDiagnostic *out = gold_arena_alloc(arena, total * sizeof(GoldDiagnostic));
    *count = 0;
    if (out == NULL) {
        *error = GOLD_ERROR_NO_MEMORY;
        return NULL;
    }
    if (result->error_count == 0) {
        GoldFailure failure = gold_parse_result_failure(result);
        if (gold_diagnose(arena, grammar, &failure, source, &out[*count], error)) (*count)++;
    } else {
        for (size_t i = 0; i < result->error_count && *error == GOLD_OK; i++) {
            if (gold_diagnose(arena, grammar, &result->errors[i], source, &out[*count], error)) (*count)++;
        }
    }
    return out;
}

/* ---- text rendering ---- */

static void line_bounds(const uint16_t *units, size_t length, size_t line, size_t *start_out, size_t *end_out) {
    size_t start = 0, current = 1, index = 0;
    while (current < line && index < length) {
        uint16_t unit = units[index];
        if (unit == 10 || (unit == 13 && index + 1 < length && units[index + 1] != 10)) {
            current++;
            start = index + 1;
        }
        index++;
    }
    size_t end = start;
    while (end < length && units[end] != 10 && units[end] != 13) end++;
    *start_out = start;
    *end_out = end;
}

static bool is_high(uint16_t u) { return u >= 0xD800 && u <= 0xDBFF; }
static bool is_low(uint16_t u) { return u >= 0xDC00 && u <= 0xDFFF; }

static size_t unit_width(const uint16_t *units, size_t index, size_t start) {
    uint16_t unit = units[index];
    if (unit == 9) return 4;
    return (is_low(unit) && index > start && is_high(units[index - 1])) ? 0 : 1;
}

static void display(GoldBuf *out, const uint16_t *units, size_t start, size_t end) {
    for (size_t i = start; i < end; i++) {
        uint16_t unit = units[i];
        if (unit == 9) {
            gold_buf_puts(out, "    ");
            continue;
        }
        if (is_high(unit) && i + 1 < end && is_low(units[i + 1])) { /* a surrogate pair stays together */
            gold_buf_put_utf16(out, units + i, 2);
            i++;
            continue;
        }
        uint16_t shown = (unit < 32 || unit == 127) ? 63 : unit;
        gold_buf_put_utf16(out, &shown, 1);
    }
}

static size_t digits(size_t n) {
    size_t count = 1;
    while (n >= 10) {
        n /= 10;
        count++;
    }
    return count;
}

static void numbered(GoldBuf *out, size_t number, size_t gutter, const uint16_t *units, size_t start, size_t end) {
    size_t d = digits(number);
    gold_buf_pad(out, gutter > d ? gutter - d : 0, ' ');
    gold_buf_printf(out, "%zu |", number);
    if (end > start) {
        gold_buf_putc(out, ' ');
        display(out, units, start, end);
    }
}

void gold_render_text(GoldBuf *out, const GoldDiagnostic *d, const uint16_t *units, size_t length) {
    gold_buf_printf(out, "%s: %s", d->severity, d->message);
    if (!d->range.present) return;
    size_t line = d->range.start.line, column = d->range.start.column;
    size_t span_units = d->range.end.offset > d->range.start.offset ? d->range.end.offset - d->range.start.offset : 0;
    size_t start, end;
    line_bounds(units, length, line, &start, &end);
    size_t first = start + column - 1;
    if (first > end) first = end;
    if (first < start) first = start;
    size_t last = first + span_units;
    if (last > end) last = end;
    if (last < first) last = first;
    size_t offset = 0, span = 0;
    for (size_t i = start; i < first; i++) offset += unit_width(units, i, start);
    for (size_t i = first; i < last; i++) span += unit_width(units, i, start);
    if (span < 1) span = 1;
    size_t gutter = digits(line);

    gold_buf_putc(out, '\n');
    gold_buf_pad(out, gutter, ' ');
    gold_buf_printf(out, "--> %s:%zu:%zu\n", d->source, line, column);
    gold_buf_pad(out, gutter, ' ');
    gold_buf_puts(out, " |");
    if (line > 1) {
        size_t ps, pe;
        line_bounds(units, length, line - 1, &ps, &pe);
        gold_buf_putc(out, '\n');
        numbered(out, line - 1, gutter, units, ps, pe);
    }
    gold_buf_putc(out, '\n');
    numbered(out, line, gutter, units, start, end);
    gold_buf_putc(out, '\n');
    gold_buf_pad(out, gutter, ' ');
    gold_buf_puts(out, " | ");
    gold_buf_pad(out, offset, ' ');
    gold_buf_pad(out, span, '^');
    gold_buf_putc(out, ' ');
    if (d->label != NULL) gold_buf_puts(out, d->label);
    for (size_t i = 0; i < d->hint_count; i++) {
        gold_buf_putc(out, '\n');
        gold_buf_pad(out, gutter, ' ');
        gold_buf_printf(out, " = help: %s", d->hints[i].message);
    }
}

bool gold_format_error(GoldBuf *out, GoldArena *scratch, const GoldGrammar *grammar, const GoldFailure *failure,
                       const uint16_t *units, size_t length, const char *source) {
    GoldDiagnostic diagnostic;
    GoldError error;
    if (!gold_diagnose(scratch, grammar, failure, source, &diagnostic, &error)) {
        if (error != GOLD_OK) out->failed = true;
        return false;
    }
    gold_render_text(out, &diagnostic, units, length);
    return true;
}

bool gold_format_errors(GoldBuf *out, GoldArena *scratch, const GoldGrammar *grammar, const GoldParseResult *result,
                        const uint16_t *units, size_t length, const char *source) {
    if (result->error_count == 0) {
        GoldFailure failure = gold_parse_result_failure(result);
        return gold_format_error(out, scratch, grammar, &failure, units, length, source);
    }
    size_t count = result->error_count;
    for (size_t i = 0; i < count; i++) {
        gold_format_error(out, scratch, grammar, &result->errors[i], units, length, source);
        gold_buf_puts(out, "\n\n");
    }
    gold_buf_printf(out, "%zu %s found", count, count == 1 ? "error" : "errors");
    if (result->truncated) gold_buf_printf(out, " (stopped after %zu: too many errors)", count);
    return true;
}

/* ---- JSON and LSP: one writer, so the output is byte-identical in every language ---- */

typedef struct {
    GoldBuf *out;
    bool pretty;
    size_t level;
    size_t counts[16];
} Json;

static void j_string(Json *j, const char *text) {
    GoldBuf *out = j->out;
    gold_buf_putc(out, '"');
    for (const unsigned char *p = (const unsigned char *)text; *p; p++) {
        switch (*p) {
        case '"': gold_buf_puts(out, "\\\""); break;
        case '\\': gold_buf_puts(out, "\\\\"); break;
        case 8: gold_buf_puts(out, "\\b"); break;
        case 9: gold_buf_puts(out, "\\t"); break;
        case 10: gold_buf_puts(out, "\\n"); break;
        case 12: gold_buf_puts(out, "\\f"); break;
        case 13: gold_buf_puts(out, "\\r"); break;
        default:
            if (*p < 32) {
                gold_buf_printf(out, "\\u%04x", (unsigned)*p);
            } else {
                gold_buf_putc(out, (char)*p);
            }
        }
    }
    gold_buf_putc(out, '"');
}

static void j_open(Json *j, char c) {
    gold_buf_putc(j->out, c);
    j->level++;
    j->counts[j->level] = 0;
}

static void j_sep(Json *j) {
    if (j->counts[j->level]++ > 0) gold_buf_putc(j->out, ',');
    if (j->pretty) {
        gold_buf_putc(j->out, '\n');
        gold_buf_pad(j->out, 2 * j->level, ' ');
    }
}

static void j_close(Json *j, char c) {
    size_t members = j->counts[j->level];
    j->level--;
    if (j->pretty && members > 0) {
        gold_buf_putc(j->out, '\n');
        gold_buf_pad(j->out, 2 * j->level, ' ');
    }
    gold_buf_putc(j->out, c);
}

static void j_key(Json *j, const char *key) {
    j_sep(j);
    j_string(j, key);
    gold_buf_puts(j->out, j->pretty ? ": " : ":");
}

static void j_text_or_null(Json *j, const char *text) {
    if (text != NULL) j_string(j, text); else gold_buf_puts(j->out, "null");
}

static void j_number(Json *j, size_t n) { gold_buf_printf(j->out, "%zu", n); }

static void j_position(Json *j, GoldPosition p) {
    j_open(j, '{');
    j_key(j, "offset");
    j_number(j, p.offset);
    j_key(j, "line");
    j_number(j, p.line);
    j_key(j, "column");
    j_number(j, p.column);
    j_close(j, '}');
}

static void j_found(Json *j, const GoldDiagnostic *d) {
    if (!d->found.present) {
        gold_buf_puts(j->out, "null");
        return;
    }
    j_open(j, '{');
    j_key(j, "symbol");
    j_string(j, d->found.symbol);
    j_key(j, "text");
    j_text_or_null(j, d->found.text);
    j_close(j, '}');
}

static void j_expected(Json *j, const GoldDiagnostic *d) {
    j_open(j, '[');
    for (size_t i = 0; i < d->expected_count; i++) {
        j_sep(j);
        j_string(j, d->expected[i]);
    }
    j_close(j, ']');
}

static void j_hints(Json *j, const GoldDiagnostic *d) {
    j_open(j, '[');
    for (size_t i = 0; i < d->hint_count; i++) {
        j_sep(j);
        j_open(j, '{');
        j_key(j, "kind");
        j_string(j, d->hints[i].kind);
        j_key(j, "message");
        j_string(j, d->hints[i].message);
        j_key(j, "replacement");
        j_string(j, d->hints[i].replacement);
        j_close(j, '}');
    }
    j_close(j, ']');
}

static void j_diagnostic(Json *j, const GoldDiagnostic *d) {
    j_open(j, '{');
    j_key(j, "severity");
    j_string(j, d->severity);
    j_key(j, "code");
    j_string(j, d->code);
    j_key(j, "message");
    j_string(j, d->message);
    j_key(j, "label");
    j_text_or_null(j, d->label);
    j_key(j, "source");
    j_string(j, d->source);
    j_key(j, "range");
    if (d->range.present) {
        j_open(j, '{');
        j_key(j, "start");
        j_position(j, d->range.start);
        j_key(j, "end");
        j_position(j, d->range.end);
        j_close(j, '}');
    } else {
        gold_buf_puts(j->out, "null");
    }
    j_key(j, "found");
    j_found(j, d);
    j_key(j, "expected");
    j_expected(j, d);
    j_key(j, "hints");
    j_hints(j, d);
    j_close(j, '}');
}

static void j_point(Json *j, size_t line, size_t character) {
    j_open(j, '{');
    j_key(j, "line");
    j_number(j, line);
    j_key(j, "character");
    j_number(j, character);
    j_close(j, '}');
}

static void j_lsp(Json *j, const GoldDiagnostic *d, const char *tool) {
    j_open(j, '{');
    j_key(j, "range");
    j_open(j, '{');
    j_key(j, "start");
    if (d->range.present) j_point(j, d->range.start.line - 1, d->range.start.column - 1); else j_point(j, 0, 0);
    j_key(j, "end");
    if (d->range.present) j_point(j, d->range.end.line - 1, d->range.end.column - 1); else j_point(j, 0, 0);
    j_close(j, '}');
    j_key(j, "severity");
    j_number(j, 1);
    j_key(j, "code");
    j_string(j, d->code);
    j_key(j, "source");
    j_string(j, tool);
    j_key(j, "message");
    j_string(j, d->message);
    j_key(j, "data");
    j_open(j, '{');
    j_key(j, "file");
    j_string(j, d->source);
    j_key(j, "label");
    j_text_or_null(j, d->label);
    j_key(j, "found");
    j_found(j, d);
    j_key(j, "expected");
    j_expected(j, d);
    j_key(j, "hints");
    j_hints(j, d);
    j_close(j, '}');
    j_close(j, '}');
}

void gold_render_json(GoldBuf *out, const GoldDiagnostic *diagnostic, bool pretty) {
    Json j = {out, pretty, 0, {0}};
    j_diagnostic(&j, diagnostic);
}

void gold_render_json_list(GoldBuf *out, const GoldDiagnostic *diagnostics, size_t count, bool pretty) {
    Json j = {out, pretty, 0, {0}};
    j_open(&j, '[');
    for (size_t i = 0; i < count; i++) {
        j_sep(&j);
        j_diagnostic(&j, &diagnostics[i]);
    }
    j_close(&j, ']');
}

void gold_render_lsp(GoldBuf *out, const GoldDiagnostic *diagnostic, bool pretty, const char *tool) {
    Json j = {out, pretty, 0, {0}};
    j_lsp(&j, diagnostic, tool != NULL ? tool : GOLD_DEFAULT_TOOL);
}

void gold_render_lsp_list(GoldBuf *out, const GoldDiagnostic *diagnostics, size_t count, bool pretty, const char *tool) {
    Json j = {out, pretty, 0, {0}};
    j_open(&j, '[');
    for (size_t i = 0; i < count; i++) {
        j_sep(&j);
        j_lsp(&j, &diagnostics[i], tool != NULL ? tool : GOLD_DEFAULT_TOOL);
    }
    j_close(&j, ']');
}
