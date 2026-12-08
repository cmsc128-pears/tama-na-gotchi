/* Smoke test for src/io.asm with the REAL Windows functions (32-bit Windows).
 * Run with redirected input:   printf "ab" | test_io.exe
 * It covers the redirected-input path and the two clocks. The console path
 * (key without Enter, timeout) is tested on Linux by test_io_logic.c with a
 * pretend Windows, and has to be tried by hand in a real console as well.
 * Output is compared with tests/expected/test_io.txt by run_tests.sh. */
#include <stdio.h>
#include <windows.h>

extern int io_init(void), io_read_key(void), io_wait_key(unsigned ms);
extern unsigned io_time_ms(void), io_wall_time(void);
extern void io_shutdown(void);

int main(void) {
    printf("io_init = %d\n", io_init());                 /* 0: input is redirected */
    int k1 = io_read_key(), k2 = io_wait_key(50);
    printf("keys = %c %c\n", k1, k2);
    int e1 = io_read_key(), e2 = io_wait_key(50);
    printf("at end of input = %d %d\n", e1, e2);
    unsigned t0 = io_time_ms(); Sleep(120); unsigned dt = io_time_ms() - t0;
    printf("clock after 120 ms sleep: %s\n", dt >= 100 && dt < 400 ? "ok" : "BAD");
    unsigned w0 = io_wall_time(); Sleep(1100); unsigned w1 = io_wall_time();
    printf("wall time is after 2023: %s\n", w0 > 1700000000u ? "ok" : "BAD");
    printf("wall time moved 1 or 2 seconds: %s\n", w1 - w0 >= 1 && w1 - w0 <= 2 ? "ok" : "BAD");
    io_shutdown();
    return 0;
}