/* Runtime library for the x86-64 code that `simple --generate` writes.
 *
 * The generated assembly keeps every value in a 16-byte `Value` (variables in .bss, constants in .data,
 * temporaries in the stack frame) and calls these functions with pointers to them, so the same assembly works with
 * the System V ABI (Linux) and the Microsoft x64 ABI (Windows): no struct or floating-point arguments are passed.
 *
 * The behaviour is the same as the interpreter's (real_simple_visitor.cpp): numbers, strings, True/False,
 * the number formatting, comparisons, and the runtime error messages.
 *
 * Build:  gcc program.s simple_rt.c -o program
 */
#include <ctype.h>
#include <errno.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <windows.h>
#endif

enum { SV_UNDEF = 0, SV_NUM = 1, SV_STR = 2, SV_BOOL = 3 };

typedef struct {
    int64_t tag;
    union {
        double d;
        const char* s;
        int64_t b;
    } u;
} Value;

/* Positions of the source nodes an operation may have to blame: (line, column) x 3. */
typedef struct {
    int32_t pos[3][2];
} Pos;

static const char* g_file = "program";

/* ---- temporary memory: strings made while a statement runs are released when the next statement starts ---- */
static char** g_arena;
static size_t g_arena_count, g_arena_capacity;

static void* arena_alloc(size_t size) {
    if (g_arena_count == g_arena_capacity) {
        g_arena_capacity = g_arena_capacity ? g_arena_capacity * 2 : 64;
        g_arena = (char**)realloc(g_arena, g_arena_capacity * sizeof *g_arena);
        if (!g_arena) { fputs("out of memory\n", stderr); exit(2); }
    }
    char* block = (char*)malloc(size);
    if (!block) { fputs("out of memory\n", stderr); exit(2); }
    g_arena[g_arena_count++] = block;
    return block;
}

void sv_reset(void) {
    while (g_arena_count > 0) free(g_arena[--g_arena_count]);
}

void sv_init(const char* file_name) {
    g_file = file_name;
#ifdef _WIN32
    SetConsoleOutputCP(CP_UTF8);
#endif
}

static void fail(const Pos* at, int which, const char* format, const char* a) {
    fflush(stdout);
    fprintf(stderr, "%s:%d:%d: runtime error: ", g_file, (int)at->pos[which][0], (int)at->pos[which][1]);
    fprintf(stderr, format, a ? a : "");
    fputc('\n', stderr);
    exit(1);
}

/* ---- conversions ---- */

/* The whole text must be a plain decimal number (blanks around it are allowed). */
static int parse_number(const char* text, double* out) {
    while (*text && isspace((unsigned char)*text)) ++text;
    size_t length = strlen(text);
    while (length > 0 && isspace((unsigned char)text[length - 1])) --length;
    if (length == 0) return 0;
    char* body = (char*)arena_alloc(length + 1);
    memcpy(body, text, length);
    body[length] = 0;
    for (size_t i = 0; i < length; ++i) {
        const char c = body[i];
        if (!(isdigit((unsigned char)c) || c == '.' || c == '-' || c == '+' || c == 'e' || c == 'E')) return 0;
    }
    char* tail = NULL;
    errno = 0;
    const double value = strtod(body, &tail);
    if (tail != body + length || errno == ERANGE) return 0;
    *out = value;
    return 1;
}

static const char* to_text(const Value* v) {
    switch (v->tag) {
        case SV_STR: return v->u.s;
        case SV_BOOL: return v->u.b ? "True" : "False";
        default: break;
    }
    const double number = v->u.d;
    if (isnan(number)) return "NaN";
    if (isinf(number)) return number < 0 ? "-Infinity" : "Infinity";
    char* buffer = (char*)arena_alloc(48);
    if (number == floor(number) && fabs(number) < 1e15) {
        snprintf(buffer, 48, "%.0f", number);
        if (strcmp(buffer, "-0") == 0) strcpy(buffer, "0");
    } else {
        snprintf(buffer, 48, "%.12g", number);
    }
    return buffer;
}

static double number_of(const Value* v, const Pos* at, int which) {
    if (v->tag == SV_NUM) return v->u.d;
    if (v->tag == SV_STR) {
        double parsed = 0;
        if (parse_number(v->u.s, &parsed)) return parsed;
        fail(at, which, "'%s' is not a number", v->u.s);
    }
    fail(at, which, "a True/False value is not a number", NULL);
    return 0;
}

static int as_number(const Value* v, double* out) {
    if (v->tag == SV_NUM) { *out = v->u.d; return 1; }
    if (v->tag == SV_STR) return parse_number(v->u.s, out);
    return 0;
}

/* ---- variables and statements ---- */

void sv_need(const Value* var, const Pos* at, const char* name) {
    if (var->tag == SV_UNDEF) {
        fflush(stdout);
        fprintf(stderr, "%s:%d:%d: runtime error: variable '%s' has no value\n", g_file, (int)at->pos[0][0],
                (int)at->pos[0][1], name);
        exit(1);
    }
}

static void set_variable(Value* var, const Value* src) {
    Value copy = *src;
    if (src->tag == SV_STR) {
        const size_t length = strlen(src->u.s);
        char* own = (char*)malloc(length + 1);
        if (!own) { fputs("out of memory\n", stderr); exit(2); }
        memcpy(own, src->u.s, length + 1);
        copy.u.s = own;
    }
    if (var->tag == SV_STR) free((void*)var->u.s);  /* after the copy: src may be the same string */
    *var = copy;
}

void sv_assign(Value* var, const Value* src) { set_variable(var, src); }

void sv_display(const Value* v) {
    fputs(to_text(v), stdout);
    fputc('\n', stdout);
}

void sv_read(Value* var, const Pos* at) {
    fflush(stdout);
    size_t length = 0, capacity = 64;
    char* line = (char*)arena_alloc(capacity);
    int c;
    while ((c = fgetc(stdin)) != EOF && c != '\n') {
        if (length + 1 >= capacity) {
            char* bigger = (char*)arena_alloc(capacity * 2);
            memcpy(bigger, line, length);
            line = bigger;
            capacity *= 2;
        }
        line[length++] = (char)c;
    }
    if (c == EOF && length == 0) fail(at, 0, "no more input to read", NULL);
    if (length > 0 && line[length - 1] == '\r') --length;
    line[length] = 0;
    Value value;
    double number = 0;
    if (parse_number(line, &number)) {
        value.tag = SV_NUM;
        value.u.d = number;
    } else {
        value.tag = SV_STR;
        value.u.s = line;
    }
    set_variable(var, &value);
}

int sv_cond(const Value* v, const Pos* at) {
    if (v->tag == SV_BOOL) return v->u.b != 0;
    fail(at, 0, "the condition must be a comparison (True or False), not %s", to_text(v));
    return 0;
}

/* ---- expressions: results are written to dst (which may be one of the operands) ---- */

void sv_add(Value* dst, const Value* a, const Value* b, const Pos* at) {
    const double x = number_of(a, at, 0), y = number_of(b, at, 1);
    dst->tag = SV_NUM; dst->u.d = x + y;
}
void sv_sub(Value* dst, const Value* a, const Value* b, const Pos* at) {
    const double x = number_of(a, at, 0), y = number_of(b, at, 1);
    dst->tag = SV_NUM; dst->u.d = x - y;
}
void sv_mul(Value* dst, const Value* a, const Value* b, const Pos* at) {
    const double x = number_of(a, at, 0), y = number_of(b, at, 1);
    dst->tag = SV_NUM; dst->u.d = x * y;
}
void sv_div(Value* dst, const Value* a, const Value* b, const Pos* at) {
    const double x = number_of(a, at, 0), y = number_of(b, at, 1);
    if (y == 0) fail(at, 2, "division by zero", NULL);
    dst->tag = SV_NUM; dst->u.d = x / y;
}
void sv_neg(Value* dst, const Value* a, const Pos* at) {
    const double x = number_of(a, at, 0);
    dst->tag = SV_NUM; dst->u.d = -x;
}
void sv_cat(Value* dst, const Value* a, const Value* b) {
    const char* x = to_text(a);
    const char* y = to_text(b);
    const size_t lx = strlen(x), ly = strlen(y);
    char* text = (char*)arena_alloc(lx + ly + 1);
    memcpy(text, x, lx);
    memcpy(text + lx, y, ly + 1);
    dst->tag = SV_STR; dst->u.s = text;
}

static int order(const Value* a, const Value* b) {
    double x = 0, y = 0;
    if (as_number(a, &x) && as_number(b, &y)) return x < y ? -1 : (x > y ? 1 : 0);
    const int c = strcmp(to_text(a), to_text(b));
    return c < 0 ? -1 : (c > 0 ? 1 : 0);
}
static void set_bool(Value* dst, int flag) { dst->tag = SV_BOOL; dst->u.b = flag; }

void sv_gt(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) > 0); }
void sv_lt(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) < 0); }
void sv_le(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) <= 0); }
void sv_ge(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) >= 0); }
void sv_eq(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) == 0); }
void sv_ne(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) != 0); }
