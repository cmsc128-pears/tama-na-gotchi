/* Test for src/fmt.asm. Prints one line per case; run_tests.sh compares the
 * output with tests/expected/test_fmt.expected. */
#include <stdio.h>
#include <string.h>
#include <limits.h>

extern int fmt_uint(unsigned v, char *buf);
extern int fmt_int(int v, char *buf);

#include "regcheck.h"

static void show(const char *name, long long in, int signd) {
    char b[32], num[16]; memset(b, 'X', sizeof b);
    int n;
    if (signd) { sprintf(num, "%d", (int)in);      n = fmt_int((int)in, b); }
    else       { sprintf(num, "%u", (unsigned)in); n = fmt_uint((unsigned)in, b); }
    int guard = b[strlen(b) + 1] == 'X';          /* nothing written after the 0 byte */
    int regs = preserved(signd ? (void *)fmt_int : (void *)fmt_uint, (unsigned)in, (unsigned)(size_t)b);
    printf("%s(%s) = \"%s\" len=%d guard=%s regs=%s\n", name, num, b, n,
           guard ? "ok" : "BAD", regs ? "ok" : "BAD");
}

int main(void) {
    show("fmt_uint", 0, 0);
    show("fmt_uint", 9, 0);
    show("fmt_uint", 10, 0);
    show("fmt_uint", 100, 0);
    show("fmt_uint", 1000000000LL, 0);
    show("fmt_uint", 2147483648LL, 0);
    show("fmt_uint", 4294967295LL, 0);              /* largest unsigned */
    show("fmt_int", 0, 1);
    show("fmt_int", -1, 1);
    show("fmt_int", -100, 1);
    show("fmt_int", INT_MAX, 1);
    show("fmt_int", INT_MIN, 1);                    /* most negative */

    char a[16], b[16]; int bad = 0;
    for (unsigned v = 0; v <= 100000; v++) {         /* every value against sprintf */
        sprintf(a, "%u", v); fmt_uint(v, b); if (strcmp(a, b)) bad++;
    }
    printf("sweep 0..100000 mismatches: %d\n", bad);
    return 0;
}