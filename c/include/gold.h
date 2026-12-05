/*
 * Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
 *
 * A table-driven DFA tokenizer + LALR(1) machine in portable C11. The public API of the port, with the same
 * layers as every other language port: Utf16Text -> DfaTokenizer / Lexer -> LalrMachine -> Parser -> ParseResult,
 * plus tree utilities and diagnostics. UTF-16 code units are the unit of text everywhere (uint16_t), so offsets,
 * lines and columns match the other ports. See c/README.md.
 *
 * Memory: every function that returns data allocates it either in a GoldArena you pass (or that a ParseResult /
 * Lexer owns; freed in one call) or in a GoldBuf / GoldTokenList you free yourself. Out-of-memory is reported as
 * GOLD_ERROR_NO_MEMORY (or GOLD_PARSE_MEMORY_ERROR, as in the C original), never by aborting.
 */
#ifndef GOLD_H
#define GOLD_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ---- enums (the numbers of the C engine's #defines) ---- */

typedef enum {
    GOLD_SYMBOL_NONTERMINAL = 0,
    GOLD_SYMBOL_TERMINAL = 1,
    GOLD_SYMBOL_WHITESPACE = 2,
    GOLD_SYMBOL_EOF = 3,
    GOLD_SYMBOL_COMMENT_START = 4,
    GOLD_SYMBOL_COMMENT_END = 5,
    GOLD_SYMBOL_COMMENT_LINE = 6,
    GOLD_SYMBOL_ERROR = 7
} GoldSymbolKind;

typedef enum { GOLD_ACTION_SHIFT = 1, GOLD_ACTION_REDUCE = 2, GOLD_ACTION_GOTO = 3, GOLD_ACTION_ACCEPT = 4 } GoldActionKind;

typedef enum {
    GOLD_PARSE_ACCEPT = 0,
    GOLD_PARSE_LEXICAL_ERROR = 1,
    GOLD_PARSE_TOKEN_ERROR = 2,
    GOLD_PARSE_SYNTAX_ERROR = 3,
    GOLD_PARSE_COMMENT_ERROR = 4,
    GOLD_PARSE_MEMORY_ERROR = 5
} GoldParseStatus;

typedef enum {
    GOLD_LEX_OK,
    GOLD_LEX_NEED_MORE,
    GOLD_LEX_LEXICAL_ERROR,
    GOLD_LEX_TOKEN_ERROR,
    GOLD_LEX_COMMENT_ERROR,
    GOLD_LEX_MEMORY_ERROR
} GoldLexStatus;

/* Return value of functions that can fail for reasons other than the input text. */
typedef enum {
    GOLD_OK = 0,
    GOLD_ERROR_NO_MEMORY,
    GOLD_ERROR_IO,                 /* a file could not be read */
    GOLD_ERROR_UNKNOWN_SYNC_TOKEN, /* a synchronizing token is not a terminal of the grammar */
    GOLD_ERROR_NOT_STREAMING,      /* feed() on a lexer that is not streaming */
    GOLD_ERROR_FEED_AFTER_FINISH
} GoldError;

/* "SyntaxError", "Ok", "NeedMore": the spelling every other port prints. */
const char *gold_parse_status_name(GoldParseStatus status);
const char *gold_lex_status_name(GoldLexStatus status);

/* ---- arena: bump allocation, freed all at once ---- */

typedef struct GoldArenaChunk GoldArenaChunk;
typedef struct GoldArena {
    GoldArenaChunk *head;
} GoldArena;

void gold_arena_init(GoldArena *arena);
void *gold_arena_alloc(GoldArena *arena, size_t size); /* 8-byte aligned, NULL when out of memory */
void *gold_arena_dup(GoldArena *arena, const void *data, size_t size);
char *gold_arena_strdup(GoldArena *arena, const char *text);
char *gold_arena_strndup(GoldArena *arena, const char *text, size_t length);
void gold_arena_free(GoldArena *arena); /* frees everything; the arena can be reused afterwards */

/* ---- growable NUL-terminated string; `failed` is set (and stays set) when memory ran out ---- */

typedef struct {
    char *data; /* always NUL-terminated once anything was appended; NULL while empty */
    size_t length;
    size_t capacity;
    bool failed;
} GoldBuf;

void gold_buf_init(GoldBuf *buf);
void gold_buf_free(GoldBuf *buf);
const char *gold_buf_cstr(const GoldBuf *buf); /* "" while empty */
void gold_buf_putc(GoldBuf *buf, char c);
void gold_buf_puts(GoldBuf *buf, const char *text);
void gold_buf_put(GoldBuf *buf, const char *text, size_t length);
void gold_buf_pad(GoldBuf *buf, size_t count, char c);
void gold_buf_printf(GoldBuf *buf, const char *format, ...)
#if defined(__GNUC__)
    __attribute__((format(printf, 2, 3)))
#endif
    ;
/* UTF-16 to UTF-8; a lone surrogate becomes U+FFFD. */
void gold_buf_put_utf16(GoldBuf *buf, const uint16_t *units, size_t count);

/* ---- UTF-16 text ---- */

typedef struct {
    uint16_t *units;
    size_t length;
} GoldText;

/* Converts UTF-8 (an invalid sequence becomes U+FFFD). Free with gold_text_free. */
GoldError gold_text_from_utf8(GoldText *text, const char *bytes, size_t length);
/* UTF-8 (default), or UTF-8 / UTF-16 LE / UTF-16 BE with a byte order mark. */
GoldError gold_text_from_bytes(GoldText *text, const unsigned char *bytes, size_t length);
GoldError gold_text_from_file(GoldText *text, const char *path);
void gold_text_free(GoldText *text);
/* Number of UTF-16 units of a UTF-8 string; with `out` non-NULL it also writes them (room for the count). */
size_t gold_utf8_to_utf16(const char *bytes, size_t length, uint16_t *out);

/* ---- grammar tables: plain data, normally made by a generated <Name>_grammar.h ---- */

typedef struct {
    const uint16_t *units; /* sorted by gold_grammar_prepare */
    size_t count;
} GoldCharSet;

bool gold_charset_contains(const GoldCharSet *set, uint16_t unit); /* linear < 11 units, else binary search */

typedef struct {
    GoldSymbolKind kind;
    const char *name; /* UTF-8 */
} GoldSymbol;

typedef struct {
    size_t target_state;
    GoldCharSet character_set;
} GoldDfaEdge;

typedef struct {
    int accept_symbol; /* -1, or a symbol index */
    size_t edge_count;
    const GoldDfaEdge *edges;
} GoldDfaState;

typedef struct {
    size_t head;
    size_t symbol_count;
    const size_t *symbols;
    const char *description;
} GoldRule;

typedef struct {
    size_t entry;
    GoldActionKind kind;
    size_t target;
} GoldLalrAction;

typedef struct {
    size_t action_count;
    const GoldLalrAction *actions;
} GoldLalrState;

typedef struct {
    bool case_sensitive;
    size_t initial_symbol;
    size_t initial_dfa_state;
    size_t initial_lalr_state;
    size_t symbol_count;
    const GoldSymbol *symbols;
    size_t rule_count;
    const GoldRule *rules;
    size_t dfa_state_count;
    const GoldDfaState *dfa_states;
    size_t lalr_state_count;
    const GoldLalrState *lalr_states;
} GoldGrammar;

#define GOLD_EOF_SYMBOL 0u   /* index of the end-of-file symbol in every grammar */
#define GOLD_ERROR_SYMBOL 1u /* index of the error symbol in every grammar */

/* Sorts every character set in place (the generated arrays are writable). Safe to call again. */
void gold_grammar_prepare(const GoldGrammar *grammar);

const GoldDfaEdge *gold_dfa_find_edge(const GoldDfaState *state, uint16_t unit);
const GoldLalrAction *gold_lalr_find_action(const GoldLalrState *state, size_t symbol);

/* ---- tokens ---- */

/* Output of the parser: a terminal (rule == -1) or a reduction. line/column are 1-based and mark the first unit;
 * offset/end_offset are UTF-16 unit indexes (end exclusive); end_line/end_column is the position after the last unit.
 * Tokens live in the arena of the ParseResult (or Lexer) that made them and point into the input text. */
typedef struct GoldToken {
    int32_t rule; /* rule index of a reduction, -1 for a terminal */
    uint32_t symbol;
    uint32_t line, column, offset;
    uint32_t end_line, end_column, end_offset;
    const uint16_t *data; /* view into the input; NULL for reductions and EOF */
    size_t data_length;
    struct GoldToken **children;
    size_t child_count;
} GoldToken;

static inline bool gold_token_is_reduction(const GoldToken *token) { return token->rule >= 0; }

/* ---- trace (the C engine's Debug output) ---- */

typedef struct {
    void (*write)(void *context, const char *line); /* one line, without newline */
    void *context;
} GoldTrace;

/* A trace that prints every line plus a newline to a FILE* (the context). */
void gold_trace_to_file(void *context, const char *line);

/* ---- flat lookup tables, built once per grammar ---- */

typedef struct {
    const GoldGrammar *grammar;
    int32_t *dfa_ascii;  /* [state * 256 + unit] -> target or -1 */
    int32_t *dfa_accept; /* [state] -> accepted symbol or -1 */
    size_t symbol_count;
    int32_t *lalr_dense; /* [state * symbol_count + symbol] -> (target << 3) | kind, 0 = none; NULL if too large */
} GoldFlatTables;

GoldError gold_flat_tables_init(GoldFlatTables *tables, const GoldGrammar *grammar);
void gold_flat_tables_free(GoldFlatTables *tables);

/* Next DFA state for `unit`, or -1. */
static inline int64_t gold_flat_dfa_next(const GoldFlatTables *tables, size_t state, uint16_t unit) {
    if (unit < 256) return tables->dfa_ascii[state * 256 + unit];
    const GoldDfaEdge *edge = gold_dfa_find_edge(&tables->grammar->dfa_states[state], unit);
    return edge ? (int64_t)edge->target_state : -1;
}

/* LALR cell: (target << 3) | kind, or 0 when there is no action. */
int32_t gold_flat_lalr_cell_slow(const GoldFlatTables *tables, size_t state, size_t symbol);
static inline int32_t gold_flat_lalr_cell(const GoldFlatTables *tables, size_t state, size_t symbol) {
    if (tables->lalr_dense) return tables->lalr_dense[state * tables->symbol_count + symbol];
    return gold_flat_lalr_cell_slow(tables, state, symbol);
}

/* ---- DFA tokenizer: tokens are allocated from the arena passed to next() ---- */

typedef struct {
    const GoldFlatTables *tables;
    const uint16_t *units;
    size_t length;
    size_t position;
    uint32_t base; /* offset of units[0] in the whole input */
    uint32_t line, column;
    bool complete; /* false while more text may follow (streaming) */
} GoldTokenizer;

void gold_tokenizer_init(GoldTokenizer *tokenizer, const GoldFlatTables *tables, const uint16_t *units, size_t length,
                         uint32_t line, uint32_t column, uint32_t base, bool complete);
uint32_t gold_tokenizer_offset(const GoldTokenizer *tokenizer);
/* The next token (EOF at the end). NULL with *error == GOLD_OK: more text is needed (streaming). */
GoldToken *gold_tokenizer_next(GoldTokenizer *tokenizer, GoldArena *arena, GoldError *error);
/* Skips the rest of a line comment, including its line break. False when the break might still be coming. */
bool gold_tokenizer_skip_line_comment(GoldTokenizer *tokenizer);

/* ---- lexer: tokenizer + comment and white space handling, optionally fed in chunks ---- */

typedef struct GoldLexer {
    const GoldFlatTables *tables;
    GoldArena own_arena;
    GoldArena *arena; /* &own_arena unless gold_lexer_init_in was used: do not copy a GoldLexer */
    GoldTrace trace;
    bool streaming;
    bool skipping_line;
    GoldTokenizer tokenizer;
    GoldToken **comments; /* open comment starts (nesting) */
    size_t comment_count, comment_capacity;
    /* Outcome of the last gold_lexer_next(): OK, NEED_MORE (NULL returned), MEMORY_ERROR (NULL returned) or an error
     * kind, in which case the offending token is returned (and kept in error_token). */
    GoldLexStatus status;
    GoldToken *error_token;
} GoldLexer;

/* A lexer over a complete text (`units` must outlive the tokens). Free with gold_lexer_free. */
void gold_lexer_init(GoldLexer *lexer, const GoldFlatTables *tables, const uint16_t *units, size_t length,
                     const GoldTrace *trace);
/* The same, with tokens allocated in `arena` (the parser uses this). */
void gold_lexer_init_in(GoldLexer *lexer, GoldArena *arena, const GoldFlatTables *tables, const uint16_t *units,
                        size_t length, const GoldTrace *trace);
/* A lexer fed with gold_lexer_feed_*() and closed with gold_lexer_finish(). */
void gold_lexer_init_streaming(GoldLexer *lexer, const GoldFlatTables *tables, const GoldTrace *trace);
GoldError gold_lexer_feed_units(GoldLexer *lexer, const uint16_t *chunk, size_t count);
GoldError gold_lexer_feed_utf8(GoldLexer *lexer, const char *chunk, size_t length);
void gold_lexer_finish(GoldLexer *lexer);
GoldToken *gold_lexer_next(GoldLexer *lexer);
/* Next terminal before EOF; NULL at EOF, at an error or when more text is needed (check lexer->status). */
GoldToken *gold_lexer_next_terminal(GoldLexer *lexer);
void gold_lexer_free(GoldLexer *lexer);

/* ---- LALR machine ---- */

typedef enum { GOLD_LALR_SHIFT, GOLD_LALR_GOTO, GOLD_LALR_ACCEPT, GOLD_LALR_SYNTAX_ERROR, GOLD_LALR_NO_MEMORY } GoldLalrStep;

typedef struct {
    GoldToken *token;
    size_t state_before_shift;
} GoldLalrEntry;

typedef struct {
    const GoldFlatTables *tables;
    const GoldGrammar *grammar;
    bool trim_reductions;
    GoldTrace trace;
    GoldArena *arena; /* reductions are allocated here */
    GoldLalrEntry *stack;
    size_t height, capacity;
    size_t *journal; /* states popped below the starting height during one feed */
    size_t journal_count, journal_capacity;
    size_t start_state;
    size_t low;
    size_t state; /* the current LALR state */
} GoldLalrMachine;

void gold_lalr_init(GoldLalrMachine *machine, GoldArena *arena, const GoldFlatTables *tables, bool trim_reductions,
                    const GoldTrace *trace);
void gold_lalr_free(GoldLalrMachine *machine);
GoldToken *gold_lalr_top(const GoldLalrMachine *machine); /* the root after an accept */
GoldLalrStep gold_lalr_feed(GoldLalrMachine *machine, GoldToken *input);
/* The state stack (bottom to top) as it was when the last feed started; allocated from `arena`. */
size_t *gold_lalr_error_stack(const GoldLalrMachine *machine, GoldArena *arena, size_t *count);
/* Dry run on a copy of a state stack: would `symbol` be accepted? (*ok is false on out of memory) */
bool gold_lalr_accepts(const GoldGrammar *grammar, const size_t *states, size_t count, size_t symbol, bool *ok);
/* Would `symbol` be accepted if the stack were cut to `cut` entries? */
bool gold_lalr_accepts_at(const GoldLalrMachine *machine, size_t cut, size_t symbol, bool *ok);
void gold_lalr_truncate(GoldLalrMachine *machine, size_t cut);

/* ---- parser ---- */

typedef struct {
    bool trim_reductions;
    GoldTrace trace; /* write == NULL: tracing off */
    /* Names of terminals that end a statement. Empty: stop at the first error. Otherwise the parser reports an error,
     * skips to the next synchronizing token, resumes there and goes on (see docs/RECOVERY.md). */
    const char *const *sync_tokens;
    size_t sync_token_count;
    size_t max_errors; /* recovery stops after this many errors (`truncated` is then set) */
} GoldParserOptions;

GoldParserOptions gold_parser_options(void); /* defaults: no trim, no trace, no recovery, max_errors 100 */

/* One failure: the status, the offending token and (syntax errors) the LALR state and state stack. */
typedef struct {
    GoldParseStatus status;
    GoldToken *token;
    long lalr_state; /* -1 unless a syntax error */
    const size_t *lalr_stack;
    size_t lalr_stack_count;
} GoldFailure;

/* The result of a parse. Everything (tokens, errors, the copy of an input string) lives in `arena`:
 * call gold_parse_result_free() when you are done with the tree. The top-level status, token, lalr_state and
 * lalr_stack are those of the first error when there are errors. */
typedef struct {
    GoldParseStatus status;
    GoldToken *token; /* the root after an accept, else the offending token */
    long lalr_state;
    const size_t *lalr_stack;
    size_t lalr_stack_count;
    GoldFailure *errors; /* recovery mode: all errors, in input order */
    size_t error_count;
    GoldToken *tree; /* recovery mode: the tree of what could be parsed, after an accept; else NULL */
    bool truncated;  /* recovery stopped because max_errors was reached */
    GoldArena arena;
} GoldParseResult;

GoldFailure gold_parse_result_failure(const GoldParseResult *result); /* the top-level fields as a failure */
void gold_parse_result_free(GoldParseResult *result);

typedef struct {
    const GoldGrammar *grammar;
    GoldFlatTables tables;
} GoldParser;

GoldError gold_parser_init(GoldParser *parser, const GoldGrammar *grammar);
void gold_parser_free(GoldParser *parser);
/* Parses UTF-16 text without copying it: `units` must outlive the result. */
GoldError gold_parser_parse(GoldParser *parser, const uint16_t *units, size_t length, const GoldParserOptions *options,
                            GoldParseResult *result);
/* Parses UTF-8 text (converted to UTF-16 inside the result). */
GoldError gold_parser_parse_utf8(GoldParser *parser, const char *text, size_t length, const GoldParserOptions *options,
                                 GoldParseResult *result);
/* Parses a file (BOM sniffing, default UTF-8); the text is copied into the result. */
GoldError gold_parser_parse_file(GoldParser *parser, const char *path, const GoldParserOptions *options,
                                 GoldParseResult *result);

/* ---- tree utilities (nothing in the core uses them; iterative, so very deep trees are safe) ---- */

typedef struct {
    const GoldToken **items;
    size_t count, capacity;
    bool failed; /* out of memory */
} GoldTokenList;

void gold_token_list_init(GoldTokenList *list);
void gold_token_list_free(GoldTokenList *list);

/* Depth-first, pre-order walk (a node before its children, children left to right). */
typedef struct {
    const GoldToken **stack;
    size_t count, capacity;
    bool failed;
} GoldWalker;

void gold_walker_init(GoldWalker *walker, const GoldToken *root);
const GoldToken *gold_walker_next(GoldWalker *walker); /* NULL at the end (check walker->failed) */
void gold_walker_free(GoldWalker *walker);

/* enter() is called before and leave() after the children of every node (either may be NULL). enter() returning false
 * skips the children. Returns false on out of memory. */
bool gold_tree_visit(const GoldToken *root, bool (*enter)(void *context, const GoldToken *token),
                     void (*leave)(void *context, const GoldToken *token), void *context);
bool gold_tree_terminals(const GoldToken *root, GoldTokenList *out);
void gold_tree_text(const GoldToken *root, GoldBuf *out); /* the texts of all terminals, as UTF-8 */
const char *gold_tree_symbol_name(const GoldGrammar *grammar, const GoldToken *token);
bool gold_tree_find_all(const GoldToken *root, bool (*predicate)(void *context, const GoldToken *token), void *context,
                        GoldTokenList *out);
const GoldToken *gold_tree_find_first(const GoldToken *root, bool (*predicate)(void *context, const GoldToken *token),
                                      void *context);
bool gold_tree_children_named(const GoldGrammar *grammar, const GoldToken *token, const char *name, GoldTokenList *out);
const GoldToken *gold_tree_child_named(const GoldGrammar *grammar, const GoldToken *token, const char *name);
/* The tree as an S-expression: (Symbol child ...), terminals as atoms. With `pretty`, a node that has nonterminal
 * children is spread over lines, indented two spaces per level. */
void gold_tree_to_sexp(const GoldGrammar *grammar, const GoldToken *root, bool pretty, GoldBuf *out);
/* An S-expression atom: bare when non-empty and made of printable ASCII without ( ) " ; \, else quoted. */
void gold_tree_atom(const char *value, size_t length, GoldBuf *out);

/* ---- diagnostics (strings are UTF-8; everything is allocated from the arena you pass) ---- */

typedef struct {
    size_t offset, line, column;
} GoldPosition;

typedef struct {
    bool present;
    GoldPosition start, end;
} GoldSourceRange;

typedef struct {
    bool present;
    const char *symbol;
    const char *text; /* NULL when there is none */
} GoldFound;

typedef struct {
    const char *kind; /* "did-you-mean" */
    const char *message;
    const char *replacement;
} GoldHint;

typedef struct {
    const char *severity;
    const char *code;
    const char *message;
    const char *label; /* NULL when there is none */
    const char *source;
    GoldSourceRange range;
    GoldFound found;
    const char *const *expected; /* names of the expected terminals */
    size_t expected_count;
    const GoldHint *hints;
    size_t hint_count;
} GoldDiagnostic;

/* Builds the diagnostic of one failure; false for an accepted parse (or out of memory: *error is set). */
bool gold_diagnose(GoldArena *arena, const GoldGrammar *grammar, const GoldFailure *failure, const char *source,
                   GoldDiagnostic *out, GoldError *error);
/* One diagnostic per error of a recovery parse, or the single failure of a normal parse. */
GoldDiagnostic *gold_diagnose_all(GoldArena *arena, const GoldGrammar *grammar, const GoldParseResult *result,
                                  const char *source, size_t *count, GoldError *error);
/* Terminals that have an action in an LALR state (not exact), then EOF. */
size_t *gold_expected_symbols(GoldArena *arena, const GoldGrammar *grammar, long lalr_state, size_t *count);
/* The terminals that really could come next, each checked by a dry run on the state stack. */
size_t *gold_exact_expected_symbols(GoldArena *arena, const GoldGrammar *grammar, const size_t *stack, size_t stack_count,
                                    size_t *count);
/* Optimal-string-alignment distance, ASCII case-insensitive. */
size_t gold_edit_distance(const uint16_t *left, size_t left_count, const uint16_t *right, size_t right_count);
bool gold_lexes_as(const GoldGrammar *grammar, size_t symbol, const uint16_t *units, size_t count);

/* Renderers append to `out`. `tool` is the LSP "source" (default GOLD_DEFAULT_TOOL). */
#define GOLD_DEFAULT_TOOL "kessels-gold"
void gold_render_text(GoldBuf *out, const GoldDiagnostic *diagnostic, const uint16_t *units, size_t length);
void gold_render_json(GoldBuf *out, const GoldDiagnostic *diagnostic, bool pretty);
void gold_render_json_list(GoldBuf *out, const GoldDiagnostic *diagnostics, size_t count, bool pretty);
void gold_render_lsp(GoldBuf *out, const GoldDiagnostic *diagnostic, bool pretty, const char *tool);
void gold_render_lsp_list(GoldBuf *out, const GoldDiagnostic *diagnostics, size_t count, bool pretty, const char *tool);
/* The message of a failed parse; false if it was accepted. */
bool gold_format_error(GoldBuf *out, GoldArena *scratch, const GoldGrammar *grammar, const GoldFailure *failure,
                       const uint16_t *units, size_t length, const char *source);
/* The messages of all errors of a recovery parse, then a summary line; without recovery errors: gold_format_error. */
bool gold_format_errors(GoldBuf *out, GoldArena *scratch, const GoldGrammar *grammar, const GoldParseResult *result,
                        const uint16_t *units, size_t length, const char *source);

#ifdef __cplusplus
}
#endif

#endif /* GOLD_H */
