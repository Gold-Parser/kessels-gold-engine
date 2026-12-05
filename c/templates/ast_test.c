/* Evaluates a Calc expression through the generated typed AST (run by run_test.sh). */
#include <stdio.h>
#include <string.h>

#include "Calc_grammar.h"
#include "Calc_ast.h"

static int64_t child(const AstVisitor *v, const AstNode *n, size_t i) { return ast_accept(v, n->children[i]); }

static int64_t add(const AstVisitor *v, const AstNode *n) { return child(v, n, 0) + child(v, n, 2); }
static int64_t sub(const AstVisitor *v, const AstNode *n) { return child(v, n, 0) - child(v, n, 2); }
static int64_t mul(const AstVisitor *v, const AstNode *n) { return child(v, n, 0) * child(v, n, 2); }
static int64_t divide(const AstVisitor *v, const AstNode *n) { return child(v, n, 0) / child(v, n, 2); }
static int64_t first(const AstVisitor *v, const AstNode *n) { return child(v, n, 0); }
static int64_t negate(const AstVisitor *v, const AstNode *n) { return -child(v, n, 1); }
static int64_t paren(const AstVisitor *v, const AstNode *n) { return child(v, n, 1); }
static int64_t number(const AstVisitor *v, const AstNode *n) {
    (void)v;
    int64_t value = 0;
    const GoldToken *t = n->children[0]->token;
    for (size_t i = 0; i < t->data_length; i++) value = value * 10 + (t->data[i] - '0');
    return value;
}

static int64_t count_node(const AstVisitor *v, const AstNode *n) {
    ++*(size_t *)v->context;
    return ast_visit_children(v, n);
}

static const GoldGrammar *grammar;

static bool is_number(void *context, const GoldToken *t) {
    (void)context;
    return strcmp(grammar->symbols[t->symbol].name, "Number") == 0;
}

typedef struct {
    size_t depth, max, entered;
    bool skip_value;
} Depth;

static bool enter(void *context, const GoldToken *t) {
    Depth *d = context;
    d->depth++;
    if (d->depth > d->max) d->max = d->depth;
    d->entered++;
    return !(d->skip_value && strcmp(grammar->symbols[t->symbol].name, "Value") == 0);
}

static void leave(void *context, const GoldToken *t) {
    (void)t;
    ((Depth *)context)->depth--;
}

static const char *sexp_of(GoldBuf *buf, const GoldToken *t, bool pretty) {
    gold_buf_free(buf);
    gold_buf_init(buf);
    gold_tree_to_sexp(grammar, t, pretty, buf);
    return gold_buf_cstr(buf);
}

int main(void) {
    grammar = Calc_grammar_create();
    GoldParser parser;
    GoldParseResult result;
    if (gold_parser_init(&parser, grammar) != GOLD_OK) return 2;
    const char *source = "10 / 2 + 1 * (3 - 4) - -5";
    GoldParserOptions options = gold_parser_options();
    if (gold_parser_parse_utf8(&parser, source, strlen(source), &options, &result) != GOLD_OK) return 2;
    AstTree tree;
    if (!ast_build(&tree, result.token)) return 2;
    const AstNode *root = tree.root;

    size_t nodes = 0;
    AstVisitor counter = {&nodes, count_node, {0}};
    ast_accept(&counter, root);

    AstVisitor evaluator = {NULL, NULL, {0}};
    evaluator.visit[Ast_AddExp_AddExp_Plus_MultExp] = add;
    evaluator.visit[Ast_AddExp_AddExp_Minus_MultExp] = sub;
    evaluator.visit[Ast_AddExp_MultExp] = first;
    evaluator.visit[Ast_MultExp_MultExp_Times_NegateExp] = mul;
    evaluator.visit[Ast_MultExp_MultExp_Div_NegateExp] = divide;
    evaluator.visit[Ast_MultExp_NegateExp] = first;
    evaluator.visit[Ast_NegateExp_Minus_Value] = negate;
    evaluator.visit[Ast_NegateExp_Value] = first;
    evaluator.visit[Ast_Value_Number] = number;
    evaluator.visit[Ast_Value_Lparen_AddExp_Rparen] = paren;
    printf("value: %lld\n", (long long)ast_accept(&evaluator, root));
    printf("root: %s rule %d head %ld\n", ast_node_name(root), ast_node_rule(root), ast_node_head(root));

    GoldBuf text;
    gold_buf_init(&text);
    gold_tree_text(root->token, &text);
    printf("nodes: %zu text: %s\n", nodes, gold_buf_cstr(&text));
    gold_buf_free(&text);

    /* tree utilities on the generic parse tree */
    const GoldToken *top = result.token;
    GoldTokenList terminals;
    gold_token_list_init(&terminals);
    gold_tree_terminals(top, &terminals);
    printf("terminals:");
    for (size_t i = 0; i < terminals.count; i++) {
        GoldBuf b;
        gold_buf_init(&b);
        gold_buf_put_utf16(&b, terminals.items[i]->data, terminals.items[i]->data_length);
        printf(" %s", gold_buf_cstr(&b));
        gold_buf_free(&b);
    }
    printf("\n");
    gold_token_list_free(&terminals);

    GoldTokenList numbers;
    gold_token_list_init(&numbers);
    gold_tree_find_all(top, is_number, NULL, &numbers);
    printf("numbers: ");
    for (size_t i = 0; i < numbers.count; i++) {
        GoldBuf b;
        gold_buf_init(&b);
        gold_buf_put_utf16(&b, numbers.items[i]->data, numbers.items[i]->data_length);
        printf("%s%s", i == 0 ? "" : ",", gold_buf_cstr(&b));
        gold_buf_free(&b);
    }
    printf("\n");
    gold_token_list_free(&numbers);

    GoldTokenList named;
    gold_token_list_init(&named);
    gold_tree_children_named(grammar, top, "Add Exp", &named);
    GoldBuf mult;
    gold_buf_init(&mult);
    gold_tree_text(gold_tree_child_named(grammar, top, "Mult Exp"), &mult);
    printf("named: %zu %s\n", named.count, gold_buf_cstr(&mult));
    gold_buf_free(&mult);
    gold_token_list_free(&named);

    Depth depth = {0, 0, 0, false};
    gold_tree_visit(top, enter, leave, &depth);
    printf("depth: %zu\n", depth.max);
    Depth skip = {0, 0, 0, true};
    gold_tree_visit(top, enter, leave, &skip);
    printf("skip-value: %zu\n", skip.entered);

    GoldBuf buf;
    gold_buf_init(&buf);
    printf("sexp: %s\n", sexp_of(&buf, top, false));

    GoldParserOptions trim = gold_parser_options();
    trim.trim_reductions = true;
    GoldParseResult small;
    if (gold_parser_parse_utf8(&parser, "(1 + 2) * 3", 11, &trim, &small) != GOLD_OK) return 2;
    printf("pretty:\n");
    printf("%s\n", sexp_of(&buf, small.token, true));
    gold_buf_free(&buf);

    gold_parse_result_free(&small);
    ast_tree_free(&tree);
    gold_parse_result_free(&result);
    gold_parser_free(&parser);
    return 0;
}
