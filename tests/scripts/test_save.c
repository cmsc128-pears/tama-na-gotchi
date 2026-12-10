/* Test for src/save.asm (with src/state.asm and src/io.asm): offline aging,
 * the cap, writing and loading the save file, and rejecting bad files.
 * To fake "the game was closed N seconds", the test moves the timestamp
 * stored in the file back by N. Compared with tests/expected/test_save.expected. */
#include <stdio.h>
#include "regcheck.h"
#include "game_api.h"

#ifndef _WIN32
extern unsigned stub_ft_lo, stub_ft_hi;          /* pretend clock in win32_stubs.asm */
static void set_clock(unsigned long long unix_secs) {
    unsigned long long ft = 116444736000000000ULL + unix_secs * 10000000ULL;
    stub_ft_lo = (unsigned)ft; stub_ft_hi = (unsigned)(ft >> 32);
}
#endif

static const char *FN = "test_save.sav";

static void stats(void) { printf("F=%d E=%d H=%d\n", pet.fullness, pet.energy, pet.happiness); }
static void raw(const void *p, size_t n) { FILE *f = fopen(FN, "wb"); fwrite(p, 1, n, f); fclose(f); }
static void shift_timestamp(int secs) {      /* pretend the save was made secs earlier */
    unsigned rec[5]; FILE *f = fopen(FN, "r+b");
    fread(rec, 4, 5, f); rec[4] -= secs; fseek(f, 0, SEEK_SET); fwrite(rec, 4, 5, f); fclose(f);
}
static void away(int f, int e, int h, int secs, const char *label) {
    state_init(); set_pet(f, e, h); save_write(FN); shift_timestamp(secs);
    state_init(); set_pet(1, 1, 1);
    int ok = save_load(FN);
    printf("%-36s ok=%d ", label, ok); stats();
}

int main(void) {
#ifndef _WIN32
    set_clock(1765000000);
#endif
    printf("-- save_age_pet (from 80/80/80) --\n");
    int secs[] = {0, 59, 60, 125, 600, 1800, 3600, 86400, -100};
    for (int i = 0; i < 9; i++) {
        state_init(); int t = save_age_pet(secs[i]);
        printf("away %6d s -> ticks=%2d ", secs[i], t); stats();
    }
    state_init(); set_pet(30, 70, 100);
    int t = save_age_pet(86400);
    printf("30/70/100 away 86400 s -> ticks=%d ", t); stats();

    printf("-- save_write --\n");
    state_init(); set_pet(42, 17, 99);
    int ok = save_write(FN);
    unsigned rec[5] = {0}; FILE *f = fopen(FN, "rb"); size_t n = fread(rec, 1, sizeof rec + 1, f); fclose(f);
    printf("write 42/17/99 -> ok=%d size=%u tag=%.4s stats=%u/%u/%u\n",
           ok, (unsigned)n, (char *)rec, rec[1], rec[2], rec[3]);

    printf("-- save_load --\n");
    away(42, 17, 99, 0,      "saved just now (42/17/99)");
    away(80, 80, 80, 600,    "saved 10 minutes ago (80/80/80)");
    away(80, 80, 80, 172800, "saved 2 days ago (80/80/80)");
    away(10, 50, 50, 3600,   "saved 1 hour ago (10/50/50)");
    away(80, 80, 80, -500,   "saved 500 s in the future (80/80/80)");

    printf("-- bad save files (pet starts at 5/5/5) --\n");
    remove(FN); state_init(); set_pet(5, 5, 5);
    ok = save_load(FN); printf("%-36s ok=%d ", "no save file", ok); stats();
    raw("JUNKJUNKJUNKJUNKJUNK", 20); ok = save_load(FN); printf("%-36s ok=%d ", "wrong tag", ok); stats();
    raw("TAMA", 4); ok = save_load(FN); printf("%-36s ok=%d ", "only 4 bytes", ok); stats();
    unsigned bad[5] = {0x414D4154u, 50, 101, 50, 0}; raw(bad, 20);
    ok = save_load(FN); printf("%-36s ok=%d ", "energy 101", ok); stats();

    printf("regs save_age_pet=%s save_write=%s save_load=%s\n",
        preserved((void *)save_age_pet, 600, 0) ? "ok" : "BAD",
        preserved((void *)save_write, (unsigned)FN, 0) ? "ok" : "BAD",
        preserved((void *)save_load, (unsigned)FN, 0) ? "ok" : "BAD");
    remove(FN);
    return 0;
}
