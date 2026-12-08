/* Logic test for src/io.asm on Linux, with the pretend Windows in
 * win32_stubs.asm. It drives the console path (key events, timeouts, modes)
 * and the clocks. Output is compared with tests/expected/test_io_logic.txt. */
#include <stdio.h>
#include <string.h>
#include "regcheck.h"

extern int io_init(void), io_read_key(void), io_wait_key(unsigned ms);
extern unsigned io_time_ms(void), io_wall_time(void);
extern void io_shutdown(void);

extern unsigned stub_tick, stub_is_console, stub_ft_lo, stub_ft_hi, stub_byte, stub_nread;
extern unsigned stub_read_cost, stub_last_wait, stub_wait_calls;
extern unsigned char stub_ev[8][20];
extern unsigned stub_ev_count, stub_ev_idx, stub_set_n, stub_set_handle[8], stub_set_mode[8], stub_flush_n;

static void queue_clear(void) { memset(stub_ev, 0, sizeof stub_ev); stub_ev_count = stub_ev_idx = 0; }
static void queue_add(unsigned short type, unsigned down, unsigned char ascii) {
    unsigned char *r = stub_ev[stub_ev_count++];
    memcpy(r, &type, 2); memcpy(r + 4, &down, 4); r[14] = ascii;   /* INPUT_RECORD layout */
}
static void reset_counts(void) { stub_wait_calls = 0; stub_last_wait = 12345; }

static unsigned wall(unsigned long long unix_secs, unsigned long long extra_steps) {
    unsigned long long ft = 116444736000000000ULL + unix_secs * 10000000ULL + extra_steps;
    stub_ft_lo = (unsigned)ft; stub_ft_hi = (unsigned)(ft >> 32);
    return io_wall_time();
}

int main(void) {
    /* --- setup --- */
    stub_is_console = 0; stub_set_n = stub_flush_n = 0;
    int r = io_init();
    printf("io_init redirected = %d, SetConsoleMode calls = %u, flushes = %u\n", r, stub_set_n, stub_flush_n);
    stub_is_console = 1; stub_set_n = stub_flush_n = 0;
    r = io_init();
    printf("io_init console = %d, SetConsoleMode calls = %u, flushes = %u\n", r, stub_set_n, stub_flush_n);
    printf("input handle %04X mode %04X\n", stub_set_handle[0], stub_set_mode[0]);
    printf("output handle %04X mode %04X\n", stub_set_handle[1], stub_set_mode[1]);

    /* --- keys, console path --- */
    reset_counts(); stub_read_cost = 0; stub_tick = 1000; queue_clear();
    queue_add(1, 0, 'a');   /* key release */
    queue_add(2, 0, 0);     /* mouse event */
    queue_add(1, 1, 0);     /* key press with no character (arrow, Shift) */
    queue_add(1, 1, 'f');   /* real key press */
    r = io_wait_key(1000);
    printf("skips releases, mouse and no-char keys: result=%d waits=%u last_wait=%u\n",
           r, stub_wait_calls, stub_last_wait);

    reset_counts(); stub_tick = 5000; queue_clear();
    r = io_wait_key(500);
    printf("timeout: result=%d last_wait=%u clock moved=%u\n", r, stub_last_wait, stub_tick - 5000);

    reset_counts(); queue_clear(); queue_add(1, 1, 'q');
    r = io_read_key();
    printf("io_read_key waits forever: result=%d last_wait=%u\n", r, stub_last_wait);

    reset_counts(); stub_tick = 0; stub_read_cost = 100; queue_clear();
    queue_add(2, 0, 0); queue_add(4, 0, 0); queue_add(1, 0, 'a');
    r = io_wait_key(250);
    printf("skipped events do not stretch the limit: result=%d waits=%u last_wait=%u\n",
           r, stub_wait_calls, stub_last_wait);

    reset_counts(); stub_read_cost = 0; stub_tick = 9000; queue_clear(); queue_add(1, 1, 'x');
    r = io_wait_key(0);
    printf("key already waiting at the deadline: result=%d last_wait=%u\n", r, stub_last_wait);

    stub_set_n = 0; io_shutdown();
    printf("io_shutdown restores: handle %04X mode %04X, handle %04X mode %04X, calls = %u\n",
           stub_set_handle[0], stub_set_mode[0], stub_set_handle[1], stub_set_mode[1], stub_set_n);

    /* --- redirected input --- */
    stub_is_console = 0; io_init();
    stub_byte = 'z'; stub_nread = 1; int k = io_read_key();
    stub_nread = 0; int e = io_read_key(), e2 = io_wait_key(50);
    printf("redirected: key=%d end=%d %d\n", k, e, e2);

    /* --- clocks --- */
    stub_tick = 123456;
    printf("io_time_ms = %u\n", io_time_ms());
    printf("io_wall_time: 1 Jan 1970 = %u\n", wall(0, 0));
    printf("io_wall_time: 9999999 steps after 1970 = %u\n", wall(0, 9999999));
    printf("io_wall_time: 1 second after 1970 = %u\n", wall(0, 10000000));
    printf("io_wall_time: 14 Nov 2023 22:13:20 UTC = %u\n", wall(1700000000ULL, 0));
    printf("io_wall_time: largest value = %u\n", wall(4294967295ULL, 0));
    stub_ft_lo = stub_ft_hi = 0;
    printf("io_wall_time: before 1970 = %u\n", io_wall_time());

    /* --- register discipline of every routine --- */
    stub_is_console = 0; stub_nread = 0; stub_tick = 77;
    printf("regs io_init=%s io_shutdown=%s io_read_key=%s io_wait_key=%s io_time_ms=%s io_wall_time=%s\n",
           preserved((void *)io_init, 0, 0) ? "ok" : "BAD",
           preserved((void *)io_shutdown, 0, 0) ? "ok" : "BAD",
           preserved((void *)io_read_key, 0, 0) ? "ok" : "BAD",
           preserved((void *)io_wait_key, 50, 0) ? "ok" : "BAD",
           preserved((void *)io_time_ms, 0, 0) ? "ok" : "BAD",
           preserved((void *)io_wall_time, 0, 0) ? "ok" : "BAD");
    return 0;
}