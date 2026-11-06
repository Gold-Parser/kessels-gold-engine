/* Checks the original FindChar() (binary search) against a plain membership
   test for many sorted charset sizes, to confirm a standard binary search is
   behaviour-equivalent. */
#include <stdio.h>
#include <stdlib.h>
#include <wchar.h>
int FindChar(wchar_t ThisChar, wchar_t *CharacterSet, long Count);
int main(void) {
  int bad = 0;
  for (long n = 11; n <= 400; n++) {
    wchar_t *set = malloc((n + 1) * sizeof(wchar_t));
    wchar_t c = 3;
    for (long i = 0; i < n; i++) { c += 1 + (rand() % 7); set[i] = c; }
    set[n] = 0;
    for (wchar_t x = 1; x < c + 10; x++) {
      int ref = 0;
      for (long i = 0; i < n; i++) if (set[i] == x) ref = 1;
      if (FindChar(x, set, n) != ref) { bad++; if (bad < 5) printf("MISMATCH n=%ld x=%d\n", n, (int)x); }
    }
    free(set);
  }
  printf("mismatches: %d\n", bad);
  return bad != 0;
}
