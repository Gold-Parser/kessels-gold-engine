/* Oracle driver: runs the ORIGINAL engine.c and prints the canonical sample
   output that every language port must reproduce byte for byte. */
#include <stdio.h>
#include <stdlib.h>
#include <wchar.h>
#include "engine.h"

static const char *StatusName(int s) {
  switch (s) {
  case PARSEACCEPT: return "Accept";
  case PARSELEXICALERROR: return "LexicalError";
  case PARSETOKENERROR: return "TokenError";
  case PARSESYNTAXERROR: return "SyntaxError";
  case PARSECOMMENTERROR: return "CommentError";
  default: return "MemoryError";
  }
}

static void Dump(struct TokenStruct *t, int depth) {
  printf("%*s", depth * 2, "");
  if (t->ReductionRule >= 0) {
    printf("%ls [rule %d: %ls] @%ld:%ld\n", Grammar.SymbolArray[t->Symbol].Name,
           t->ReductionRule, Grammar.RuleArray[t->ReductionRule].Description,
           t->Line, t->Column);
    for (int i = 0; i < Grammar.RuleArray[t->ReductionRule].SymbolsCount; i++)
      Dump(t->Tokens[i], depth + 1);
  } else {
    printf("%ls '%ls' @%ld:%ld\n", Grammar.SymbolArray[t->Symbol].Name, t->Data,
           t->Line, t->Column);
  }
}

static void Run(const char *title, const wchar_t *text, int trim, int debug) {
  struct TokenStruct *tok = NULL;
  printf("== %s ==\n", title);
  fflush(stdout);
  int r = Parse((wchar_t *)text, (long)wcslen(text), trim, debug, &tok);
  printf("status: %s\n", StatusName(r));
  if (r == PARSESYNTAXERROR) printf("lalr state: %d\n", tok->Symbol);
  if (r == PARSEACCEPT) {
    if (tok) Dump(tok, 0); else printf("(no tokens)\n");
  } else if (tok) {
    printf("token: '%ls' @%ld:%ld\n", tok->Data, tok->Line, tok->Column);
  }
  printf("\n");
}

int main(void) {
  Run("A: string, trim=off", L"1 + 2 /* block */ + 3 // trailing\n", 0, 0);
  Run("B: string, trim=on", L"1 + 2 /* block */ + 3 // trailing\n", 1, 0);
  Run("C: file with CRLF, trim=on", L"40 +\r\n  2\r\n", 1, 0);
  Run("D: syntax error", L"1 + + 2", 0, 0);
  Run("E: lexical error", L"1 $ 2", 0, 0);
  Run("F: unterminated comment", L"1 + /* never closed", 0, 0);
  Run("G: empty input", L"", 0, 0);
  Run("H: unicode whitespace", L"1 +　2", 0, 0);
  Run("I: trace, trim=on", L"1 + 2", 1, 1);
  Run("J: syntax error at first token", L"+ 1", 0, 0);
  Run("K: nested comments", L"1 /* a /* b */ c */ + 2", 1, 0);
  Run("L: line comment at EOF", L"1 + 2 // no newline", 1, 0);
  Run("M: lone CR and CRLF line breaks", L"1\r+\r\n2", 1, 0);
  return 0;
}
