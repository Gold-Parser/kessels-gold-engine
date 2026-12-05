/* Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
 * Hand-built tables of the sample "Sum" grammar (see docs/DESIGN.md section 8). */
#ifndef SUM_GRAMMAR_H
#define SUM_GRAMMAR_H

#include "gold.h"

static const GoldSymbol sum_symbols[] = {
    {GOLD_SYMBOL_EOF, "EOF"},
    {GOLD_SYMBOL_ERROR, "Error"},
    {GOLD_SYMBOL_WHITESPACE, "Whitespace"},
    {GOLD_SYMBOL_COMMENT_LINE, "//"},
    {GOLD_SYMBOL_COMMENT_START, "/*"},
    {GOLD_SYMBOL_COMMENT_END, "*/"},
    {GOLD_SYMBOL_TERMINAL, "Number"},
    {GOLD_SYMBOL_TERMINAL, "+"},
    {GOLD_SYMBOL_NONTERMINAL, "Expr"},
    {GOLD_SYMBOL_NONTERMINAL, "Program"},
};

/* The character sets are writable: gold_grammar_prepare sorts them in place. */
static uint16_t sum_digits[] = {'0', '1', '2', '3', '4', '5', '6', '7', '8', '9'};
static uint16_t sum_plus[] = {'+'};
static uint16_t sum_slash[] = {'/'};
static uint16_t sum_star[] = {'*'};
static uint16_t sum_white[] = {0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000};

#define SUM_SET(array) {array, sizeof(array) / sizeof((array)[0])}

static const GoldDfaEdge sum_e0[] = {{1, SUM_SET(sum_digits)}, {2, SUM_SET(sum_plus)}, {3, SUM_SET(sum_white)},
                                     {4, SUM_SET(sum_slash)},  {7, SUM_SET(sum_star)}};
static const GoldDfaEdge sum_e1[] = {{1, SUM_SET(sum_digits)}};
static const GoldDfaEdge sum_e3[] = {{3, SUM_SET(sum_white)}};
static const GoldDfaEdge sum_e4[] = {{5, SUM_SET(sum_slash)}, {6, SUM_SET(sum_star)}};
static const GoldDfaEdge sum_e7[] = {{8, SUM_SET(sum_slash)}};

static const GoldDfaState sum_dfa[] = {{-1, 5, sum_e0}, {6, 1, sum_e1}, {7, 0, NULL}, {2, 1, sum_e3}, {-1, 2, sum_e4},
                                       {3, 0, NULL},    {4, 0, NULL},   {-1, 1, sum_e7}, {5, 0, NULL}};

static const size_t sum_r0[] = {8};
static const size_t sum_r1[] = {8, 7, 6};
static const size_t sum_r2[] = {6};
static const GoldRule sum_rules[] = {{9, 1, sum_r0, "<Program> ::= <Expr>"},
                                     {8, 3, sum_r1, "<Expr> ::= <Expr> + Number"},
                                     {8, 1, sum_r2, "<Expr> ::= Number"}};

static const GoldLalrAction sum_a0[] = {{6, GOLD_ACTION_SHIFT, 1}, {8, GOLD_ACTION_GOTO, 2}, {9, GOLD_ACTION_GOTO, 3}};
static const GoldLalrAction sum_a1[] = {{0, GOLD_ACTION_REDUCE, 2}, {7, GOLD_ACTION_REDUCE, 2}};
static const GoldLalrAction sum_a2[] = {{0, GOLD_ACTION_REDUCE, 0}, {7, GOLD_ACTION_SHIFT, 4}};
static const GoldLalrAction sum_a3[] = {{0, GOLD_ACTION_ACCEPT, 0}};
static const GoldLalrAction sum_a4[] = {{6, GOLD_ACTION_SHIFT, 5}};
static const GoldLalrAction sum_a5[] = {{0, GOLD_ACTION_REDUCE, 1}, {7, GOLD_ACTION_REDUCE, 1}};
static const GoldLalrState sum_lalr[] = {{3, sum_a0}, {2, sum_a1}, {2, sum_a2}, {1, sum_a3}, {1, sum_a4}, {2, sum_a5}};

static const GoldGrammar sum_grammar = {true, 9, 0, 0, 10, sum_symbols, 3, sum_rules, 9, sum_dfa, 6, sum_lalr};

#endif
