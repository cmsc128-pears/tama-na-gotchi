/* Test for src/events.asm (with src/state.asm): the xorshift generator,
 * rolling events with fixed seeds, sickness/tantrum and their messages.
 * Compared with tests/expected/test_events.expected. */
#include <stdio.h>
#include "regcheck.h"
#include "game_api.h"

static void tick(unsigned seed, int f, int e, int h) {
    state_init(); set_pet(f, e, h); rng_seed_with(seed);
    int ev = events_tick();
    printf("seed %-2u at %d/%d/%d -> event=%d F=%d E=%d H=%d \"%s\"\n",
           seed, f, e, h, ev, pet.fullness, pet.energy, pet.happiness, event_message(ev));
}

int main(void) {
    printf("-- random number generator --\n");
    rng_seed_with(1);
    unsigned a = rng_next(), b = rng_next(), c = rng_next();
    printf("seed 1: %u %u %u\n", a, b, c);
    rng_seed_with(0);
    unsigned backup = rng_state;
    printf("seed 0 uses backup state %u, next %u\n", backup, rng_next());
    rng_seed_with(1);
    printf("seed 1: range(100) = %u\n", rng_range(100));
    printf("range(0) = %u\n", rng_range(0));
    rng_seed();
    printf("rdtsc seed is non-zero: %s\n", rng_state ? "yes" : "no");

    printf("-- events_tick --\n");
    tick(1, 60, 60, 60);
    tick(30, 60, 60, 60);
    tick(3, 60, 60, 60);
    tick(30, 60, 10, 60);
    tick(3, 60, 60, 7);
    state_init(); set_pet(60, 60, 60); rng_seed_with(0);
    int e1 = events_tick(), e2 = events_tick();
    printf("seed 0, two ticks at 60/60/60 -> events=%d,%d F=%d E=%d H=%d\n",
           e1, e2, pet.fullness, pet.energy, pet.happiness);

    printf("-- state_apply_event --\n");
    int ids[] = {0, 1, 2, 5};
    for (int i = 0; i < 4; i++) {
        state_init(); set_pet(50, 50, 50);
        int r = state_apply_event(ids[i]);
        printf("apply %d at 50/50/50 -> returns %d F=%d E=%d H=%d\n",
               ids[i], r, pet.fullness, pet.energy, pet.happiness);
    }

    printf("-- event_message --\n");
    int m[] = {0, 1, 2, 7};
    for (int i = 0; i < 4; i++) printf("message %d = \"%s\"\n", m[i], event_message(m[i]));

    printf("regs rng_seed=%s rng_next=%s rng_range=%s events_tick=%s event_message=%s\n",
        preserved((void *)rng_seed, 0, 0) ? "ok" : "BAD", preserved((void *)rng_next, 0, 0) ? "ok" : "BAD",
        preserved((void *)rng_range, 100, 0) ? "ok" : "BAD", preserved((void *)events_tick, 0, 0) ? "ok" : "BAD",
        preserved((void *)event_message, 1, 0) ? "ok" : "BAD");
    return 0;
}
