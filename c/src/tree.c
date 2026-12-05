/* Tree utilities: walking, visiting, searching, text extraction and S-expressions.
 * An add-on: nothing in the engine core uses it. Every function is iterative, so very deep trees (long
 * left-recursive chains) are safe. Same design in every language port; see docs/TREE.md. */
#include <stdlib.h>
#include <string.h>

#include "gold.h"

void gold_token_list_init(GoldTokenList *list) {
    list->items = NULL;
    list->count = list->capacity = 0;
    list->failed = false;
}

void gold_token_list_free(GoldTokenList *list) {
    free(list->items);
    gold_token_list_init(list);
}

static bool list_append(GoldTokenList *list, const GoldToken *token) {
    if (list->count == list->capacity) {
        size_t capacity = list->capacity ? list->capacity * 2 : 16;
        const GoldToken **grown = realloc(list->items, capacity * sizeof(*grown));
        if (grown == NULL) {
            list->failed = true;
            return false;
        }
        list->items = grown;
        list->capacity = capacity;
    }
    list->items[list->count++] = token;
    return true;
}

/* ---- walker ---- */

static bool walker_push(GoldWalker *walker, const GoldToken *token) {
    if (walker->count == walker->capacity) {
        size_t capacity = walker->capacity ? walker->capacity * 2 : 64;
        const GoldToken **grown = realloc(walker->stack, capacity * sizeof(*grown));
        if (grown == NULL) {
            walker->failed = true;
            return false;
        }
        walker->stack = grown;
        walker->capacity = capacity;
    }
    walker->stack[walker->count++] = token;
    return true;
}

void gold_walker_init(GoldWalker *walker, const GoldToken *root) {
    walker->stack = NULL;
    walker->count = walker->capacity = 0;
    walker->failed = false;
    walker_push(walker, root);
}

const GoldToken *gold_walker_next(GoldWalker *walker) {
    if (walker->count == 0) return NULL;
    const GoldToken *token = walker->stack[--walker->count];
    for (size_t i = token->child_count; i > 0; i--) {
        if (!walker_push(walker, token->children[i - 1])) return NULL;
    }
    return token;
}

void gold_walker_free(GoldWalker *walker) {
    free(walker->stack);
    walker->stack = NULL;
    walker->count = walker->capacity = 0;
}

/* ---- visit ---- */

typedef struct {
    const GoldToken *token;
    bool leaving;
} VisitItem;

bool gold_tree_visit(const GoldToken *root, bool (*enter)(void *, const GoldToken *),
                     void (*leave)(void *, const GoldToken *), void *context) {
    size_t count = 0, capacity = 64;
    VisitItem *stack = malloc(capacity * sizeof(VisitItem));
    if (stack == NULL) return false;
    stack[count++] = (VisitItem){root, false};
    bool ok = true;
    while (count > 0 && ok) {
        VisitItem item = stack[--count];
        if (item.leaving) {
            if (leave) leave(context, item.token);
            continue;
        }
        bool descend = enter ? enter(context, item.token) : true;
        size_t need = count + 1 + (descend ? item.token->child_count : 0);
        if (need > capacity) {
            while (capacity < need) capacity *= 2;
            VisitItem *grown = realloc(stack, capacity * sizeof(VisitItem));
            if (grown == NULL) {
                ok = false;
                break;
            }
            stack = grown;
        }
        stack[count++] = (VisitItem){item.token, true};
        if (descend) {
            for (size_t i = item.token->child_count; i > 0; i--) stack[count++] = (VisitItem){item.token->children[i - 1], false};
        }
    }
    free(stack);
    return ok;
}

bool gold_tree_terminals(const GoldToken *root, GoldTokenList *out) {
    GoldWalker walker;
    gold_walker_init(&walker, root);
    const GoldToken *token;
    while ((token = gold_walker_next(&walker)) != NULL) {
        if (!gold_token_is_reduction(token)) list_append(out, token);
    }
    bool ok = !walker.failed && !out->failed;
    gold_walker_free(&walker);
    return ok;
}

void gold_tree_text(const GoldToken *root, GoldBuf *out) {
    GoldWalker walker;
    gold_walker_init(&walker, root);
    const GoldToken *token;
    while ((token = gold_walker_next(&walker)) != NULL) {
        if (token->data != NULL) gold_buf_put_utf16(out, token->data, token->data_length);
    }
    if (walker.failed) out->failed = true;
    gold_walker_free(&walker);
}

const char *gold_tree_symbol_name(const GoldGrammar *grammar, const GoldToken *token) {
    return grammar->symbols[token->symbol].name;
}

bool gold_tree_find_all(const GoldToken *root, bool (*predicate)(void *, const GoldToken *), void *context,
                        GoldTokenList *out) {
    GoldWalker walker;
    gold_walker_init(&walker, root);
    const GoldToken *token;
    while ((token = gold_walker_next(&walker)) != NULL) {
        if (predicate(context, token)) list_append(out, token);
    }
    bool ok = !walker.failed && !out->failed;
    gold_walker_free(&walker);
    return ok;
}

const GoldToken *gold_tree_find_first(const GoldToken *root, bool (*predicate)(void *, const GoldToken *), void *context) {
    GoldWalker walker;
    gold_walker_init(&walker, root);
    const GoldToken *token, *found = NULL;
    while ((token = gold_walker_next(&walker)) != NULL) {
        if (predicate(context, token)) {
            found = token;
            break;
        }
    }
    gold_walker_free(&walker);
    return found;
}

bool gold_tree_children_named(const GoldGrammar *grammar, const GoldToken *token, const char *name, GoldTokenList *out) {
    for (size_t i = 0; i < token->child_count; i++) {
        if (strcmp(gold_tree_symbol_name(grammar, token->children[i]), name) == 0) list_append(out, token->children[i]);
    }
    return !out->failed;
}

const GoldToken *gold_tree_child_named(const GoldGrammar *grammar, const GoldToken *token, const char *name) {
    for (size_t i = 0; i < token->child_count; i++) {
        if (strcmp(gold_tree_symbol_name(grammar, token->children[i]), name) == 0) return token->children[i];
    }
    return NULL;
}

/* ---- S-expressions ---- */

void gold_tree_atom(const char *value, size_t length, GoldBuf *out) {
    bool bare = length > 0;
    for (size_t i = 0; i < length && bare; i++) {
        unsigned char c = (unsigned char)value[i];
        if (c < 33 || c > 126 || c == '(' || c == ')' || c == '"' || c == ';' || c == '\\') bare = false;
    }
    if (bare) {
        gold_buf_put(out, value, length);
        return;
    }
    gold_buf_putc(out, '"');
    for (size_t i = 0; i < length; i++) {
        switch (value[i]) {
        case '\\': gold_buf_puts(out, "\\\\"); break;
        case '"': gold_buf_puts(out, "\\\""); break;
        case '\n': gold_buf_puts(out, "\\n"); break;
        case '\r': gold_buf_puts(out, "\\r"); break;
        case '\t': gold_buf_puts(out, "\\t"); break;
        default: gold_buf_putc(out, value[i]); break;
        }
    }
    gold_buf_putc(out, '"');
}

typedef struct {
    const GoldToken *token;
    size_t indent;
    bool block;
    size_t next;
} Frame;

static void write_terminal(GoldBuf *out, const GoldToken *token) {
    GoldBuf utf8;
    gold_buf_init(&utf8);
    gold_buf_put_utf16(&utf8, token->data, token->data_length);
    gold_tree_atom(gold_buf_cstr(&utf8), utf8.length, out);
    gold_buf_free(&utf8);
}

static bool open_node(GoldBuf *out, Frame **stack, size_t *count, size_t *capacity, const GoldGrammar *grammar,
                      const GoldToken *token, size_t indent, bool newline, bool pretty) {
    bool block = false;
    if (pretty) {
        for (size_t i = 0; i < token->child_count && !block; i++) block = gold_token_is_reduction(token->children[i]);
    }
    if (newline) {
        gold_buf_putc(out, '\n');
        gold_buf_pad(out, indent * 2, ' ');
    }
    gold_buf_putc(out, '(');
    GoldBuf name;
    gold_buf_init(&name);
    for (const char *p = gold_tree_symbol_name(grammar, token); *p; p++) gold_buf_putc(&name, *p == ' ' ? '_' : *p);
    gold_tree_atom(gold_buf_cstr(&name), name.length, out);
    gold_buf_free(&name);
    if (*count == *capacity) {
        size_t grown_capacity = *capacity ? *capacity * 2 : 64;
        Frame *grown = realloc(*stack, grown_capacity * sizeof(Frame));
        if (grown == NULL) return false;
        *stack = grown;
        *capacity = grown_capacity;
    }
    (*stack)[(*count)++] = (Frame){token, indent, block, 0};
    return true;
}

void gold_tree_to_sexp(const GoldGrammar *grammar, const GoldToken *root, bool pretty, GoldBuf *out) {
    Frame *stack = NULL;
    size_t count = 0, capacity = 0;
    bool ok = true;
    if (gold_token_is_reduction(root)) {
        ok = open_node(out, &stack, &count, &capacity, grammar, root, 0, false, pretty);
    } else {
        write_terminal(out, root);
    }
    while (ok && count > 0) {
        Frame *frame = &stack[count - 1];
        if (frame->next >= frame->token->child_count) {
            gold_buf_putc(out, ')');
            count--;
            continue;
        }
        const GoldToken *child = frame->token->children[frame->next++];
        bool block = frame->block;
        size_t indent = frame->indent;
        if (gold_token_is_reduction(child)) {
            if (!block) gold_buf_putc(out, ' ');
            ok = open_node(out, &stack, &count, &capacity, grammar, child, indent + 1, block, pretty);
        } else if (block) {
            gold_buf_putc(out, '\n');
            gold_buf_pad(out, (indent + 1) * 2, ' ');
            write_terminal(out, child);
        } else {
            gold_buf_putc(out, ' ');
            write_terminal(out, child);
        }
    }
    if (!ok) out->failed = true;
    free(stack);
}
