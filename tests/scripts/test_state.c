/* Test for src/state.asm: normal play, repeat penalties, clamping and decay.
 * Each line prints the stats after the step as F/E/H, plus the streak the
 * action returned. Compared with tests/expected/test_state.expected. */
#include <stdio.h>
#include "regcheck.h"
#include "game_api.h"

static void show(const char *label, int streak) {
    printf("%-34s F=%d E=%d H=%d", label, pet.fullness, pet.energy, pet.happiness);
    if (streak >= 0) printf(" streak=%d", streak);
    printf(" act=%d\n", pet.activity);
}
static void fresh(int f, int e, int h) { state_init(); set_pet(f, e, h); }

int main(void) {
    int s;
    state_init();
    show("init", -1);

    printf("-- normal play (each from 50/50/50) --\n");
    fresh(50, 50, 50); s = state_feed();  show("feed", s);
    fresh(50, 50, 50); s = state_play();  show("play", s);
    fresh(50, 50, 50); s = state_sleep(); show("sleep", s);
    state_clear_activity();               show("clear activity", -1);

    printf("-- repeat penalties --\n");
    fresh(50, 50, 50);
    for (int i = 1; i <= 4; i++) { char l[24]; s = state_feed(); sprintf(l, "feed #%d", i); show(l, s); }
    fresh(60, 80, 40);
    for (int i = 1; i <= 4; i++) { char l[24]; s = state_play(); sprintf(l, "play #%d", i); show(l, s); }
    fresh(50, 20, 50);
    for (int i = 1; i <= 4; i++) { char l[24]; s = state_sleep(); sprintf(l, "sleep #%d", i); show(l, s); }
    fresh(50, 50, 50);
    s = state_feed(); show("switch: feed", s);
    s = state_feed(); show("switch: feed again", s);
    s = state_play(); show("switch: play", s);
    s = state_feed(); show("switch: feed after play", s);
    fresh(50, 50, 50);
    s = state_feed(); show("tick keeps streak: feed", s);
    state_tick();     show("tick keeps streak: tick", -1);
    s = state_feed(); show("tick keeps streak: feed again", s);

    printf("-- clamping --\n");
    fresh(95, 50, 98); s = state_feed();  show("feed at 95/50/98", s);
    fresh(50, 90, 50); s = state_sleep(); show("sleep at 50/90/50", s);
    fresh(3, 5, 50);   s = state_play();  show("play at 3/5/50", s);
    fresh(1, 0, 0);    for (int i = 0; i < 6; i++) state_tick(); show("6 ticks at 1/0/0", -1);
    fresh(50, 3, 2);
    for (int i = 1; i <= 3; i++) { char l[24]; s = state_feed(); sprintf(l, "low feed #%d", i); show(l, s); }

    printf("-- decay --\n");
    int counts[] = {1, 2, 3, 6, 10, 50};
    for (int i = 0; i < 6; i++) {
        char l[24]; fresh(80, 80, 80);
        for (int k = 0; k < counts[i]; k++) state_tick();
        sprintf(l, "%d tick%s from 80", counts[i], counts[i] > 1 ? "s" : ""); show(l, -1);
    }
    fresh(1, 1, 1); for (int i = 0; i < 6; i++) state_tick(); show("6 ticks from 1/1/1", -1);

    printf("regs state_feed=%s state_play=%s state_sleep=%s state_tick=%s state_apply_event=%s\n",
        preserved((void *)state_feed, 0, 0) ? "ok" : "BAD", preserved((void *)state_play, 0, 0) ? "ok" : "BAD",
        preserved((void *)state_sleep, 0, 0) ? "ok" : "BAD", preserved((void *)state_tick, 0, 0) ? "ok" : "BAD",
        preserved((void *)state_apply_event, 1, 0) ? "ok" : "BAD");
    return 0;
}
