/* Hand-built tables for the sample "Sum" grammar (see docs/DESIGN.md). */
#include <wchar.h>
#include "engine.h"

static struct SymbolStruct Symbols[] = {
    {SYMBOLEOF, L"EOF"},         {SYMBOLERROR, L"Error"},
    {SYMBOLWHITESPACE, L"Whitespace"}, {SYMBOLCOMMENTLINE, L"//"},
    {SYMBOLCOMMENTSTART, L"/*"}, {SYMBOLCOMMENTEND, L"*/"},
    {SYMBOLTERMINAL, L"Number"}, {SYMBOLTERMINAL, L"+"},
    {SYMBOLNONTERMINAL, L"Expr"}, {SYMBOLNONTERMINAL, L"Program"}};

#define DIGITS L"0123456789"
#define WS L"\t\n\v\f\r      　"

static struct DfaEdgeStruct E0[] = {{1, 10, DIGITS}, {2, 1, L"+"}, {3, 12, WS},
                                    {4, 1, L"/"},    {7, 1, L"*"}};
static struct DfaEdgeStruct E1[] = {{1, 10, DIGITS}};
static struct DfaEdgeStruct E3[] = {{3, 12, WS}};
static struct DfaEdgeStruct E4[] = {{5, 1, L"/"}, {6, 1, L"*"}};
static struct DfaEdgeStruct E7[] = {{8, 1, L"/"}};

static struct DfaStateStruct Dfa[] = {
    {-1, 5, E0}, {6, 1, E1}, {7, 0, NULL}, {2, 1, E3}, {-1, 2, E4},
    {3, 0, NULL}, {4, 0, NULL}, {-1, 1, E7}, {5, 0, NULL}};

static int R0S[] = {8};
static int R1S[] = {8, 7, 6};
static int R2S[] = {6};
static struct RuleStruct Rules[] = {
    {9, 1, R0S, L"<Program> ::= <Expr>"},
    {8, 3, R1S, L"<Expr> ::= <Expr> + Number"},
    {8, 1, R2S, L"<Expr> ::= Number"}};

static struct ActionStruct A0[] = {
    {6, ACTIONSHIFT, 1}, {8, ACTIONGOTO, 2}, {9, ACTIONGOTO, 3}};
static struct ActionStruct A1[] = {{0, ACTIONREDUCE, 2}, {7, ACTIONREDUCE, 2}};
static struct ActionStruct A2[] = {{0, ACTIONREDUCE, 0}, {7, ACTIONSHIFT, 4}};
static struct ActionStruct A3[] = {{0, ACTIONACCEPT, 0}};
static struct ActionStruct A4[] = {{6, ACTIONSHIFT, 5}};
static struct ActionStruct A5[] = {{0, ACTIONREDUCE, 1}, {7, ACTIONREDUCE, 1}};

static struct LalrStateStruct Lalr[] = {{3, A0}, {2, A1}, {2, A2},
                                        {1, A3}, {1, A4}, {2, A5}};

struct GrammarStruct Grammar = {True, 9, 0, 0, 10, Symbols, 3, Rules,
                                9,    Dfa, 6, Lalr};
