/* Test for the pet's rules and the game as a whole (src/state.asm).
 * Part 1 checks each rule one step at a time. Part 2 plays scripted sessions
 * ("button presses") the way main.asm will. Part 3 checks register discipline.
 * Output is compared with tests/expected/test_game.expected, which is worked out BY HAND.
 *
 * Session keys:  f feed  p play  s sleep  r reset (same as include/pet.inc)
 *                .  one state_tick        S sickness event   T tantrum event
 *                c  state_clear_activity (main.asm calls it after each redraw)
 *
 * Covered now: state + event rules. Not covered yet: render.asm (mood/screen),
 * io.asm and the real main loop; add them here once they can be linked. */
#include <stdio.h>

extern unsigned pet[4];                 /* fullness, energy, happiness, activity */
extern int state_init(void), state_feed(void), state_play(void), state_sleep(void);
extern int state_tick(void), state_clear_activity(void);
extern int state_event_sickness(void), state_event_tantrum(void);
extern int state_apply_event(int id);

#include "regcheck.h"

static void line(const char *label, int ret) {
    printf("%s: F=%u E=%u H=%u act=%u ret=%d\n", label, pet[0], pet[1], pet[2], pet[3], ret);
}
static void ticks(int n) { while (n-- > 0) state_tick(); }
static const char *ok(int v) { return v ? "ok" : "BAD"; }

static void press(char k) {
    switch (k) {
    case 'f': state_feed(); break;
    case 'p': state_play(); break;
    case 's': state_sleep(); break;
    case 'r': state_init(); break;
    case '.': state_tick(); break;
    case 'S': state_apply_event(1); break;   /* EVENT_SICKNESS */
    case 'T': state_apply_event(2); break;   /* EVENT_TANTRUM  */
    case 'c': state_clear_activity(); break;
    }
}

static void session(const char *script) {
    state_init();
    for (const char *k = script; *k; k++) press(*k);
    printf("\"%s\": F=%u E=%u H=%u act=%u\n", script, pet[0], pet[1], pet[2], pet[3]);
}


int main(void) {
    /* ===== Part 1: one rule at a time ===== */
    /* --- start --- */
    line("init", state_init());

    /* --- feed: 1st, 2nd, 3rd+ in a row, clamp at 100 --- */
    line("feed 1", state_feed());
    line("feed 2", state_feed());
    line("feed 3", state_feed());
    line("feed 4", state_feed());
    line("feed 5", state_feed());

    /* --- play: tiers, clamp at 100 (happiness) and 0 (energy) --- */
    state_init();
    line("play 1", state_play());
    line("play 2", state_play());
    line("play 3", state_play());
    line("play 4", state_play());
    line("play 5", state_play());
    state_play(); state_play();
    line("play 8", state_play());

    /* --- sleep: tiers, clamp at 100 (energy) and 0 (fullness, happiness) --- */
    state_init();
    line("sleep 1", state_sleep());
    line("sleep 2", state_sleep());
    line("sleep 3", state_sleep());
    line("sleep 4", state_sleep());
    for (int i = 5; i <= 13; i++) state_sleep();
    line("sleep 14", state_sleep());
    line("sleep 15", state_sleep());
    line("sleep 16", state_sleep());

    /* --- a different action restarts the streak --- */
    state_init();
    line("mix feed", state_feed());
    line("mix play", state_play());
    line("mix play again", state_play());
    line("mix feed after play", state_feed());
    line("mix sleep", state_sleep());

    /* --- ticks do not break the streak or change the activity --- */
    state_init();
    state_feed();
    line("tick between feeds", state_tick());
    line("feed after tick", state_feed());

    /* --- state_clear_activity keeps stats and streak --- */
    state_init();
    state_feed();
    line("clear activity", state_clear_activity());
    line("feed after clear", state_feed());

    /* --- state_init resets the streak and the tick counter --- */
    state_feed(); state_feed();
    state_init();
    line("feed after re-init", state_feed());
    state_init(); state_tick(); state_init();
    line("tick after re-init", state_tick());

    /* --- decay: fullness every 2nd tick, energy and happiness every 3rd --- */
    state_init();
    line("tick 1", state_tick());
    line("tick 2", state_tick());
    line("tick 3", state_tick());
    ticks(2);  line("tick 6", state_tick());   /* ticks 4 and 5 run silently */
    ticks(5);  line("tick 12", state_tick());  /* ticks 7..11 run silently */

    /* --- decay clamps at 0 --- */
    state_init();
    ticks(159); line("tick 160", state_tick());
    ticks(9);   line("tick 170", state_tick());
    ticks(69);  line("tick 240", state_tick());
    ticks(9);   line("tick 250", state_tick());

    /* --- random events by id --- */
    state_init();
    line("event 1 sickness", state_apply_event(1));
    line("event 2 tantrum", state_apply_event(2));
    line("event 0 nothing", state_apply_event(0));
    line("event 99 unknown", state_apply_event(99));

    /* --- event routines directly, clamp at 0 --- */
    line("direct sickness", state_event_sickness());
    line("direct tantrum", state_event_tantrum());
    state_event_sickness(); state_event_sickness(); state_event_sickness();
    line("sickness to 5", (int)pet[1]);
    line("sickness to 0", state_event_sickness());
    line("sickness stays 0", state_event_sickness());
    state_event_tantrum(); state_event_tantrum(); state_event_tantrum();
    line("tantrum to 5", (int)pet[2]);
    line("tantrum to 0", state_event_tantrum());
    line("tantrum stays 0", state_event_tantrum());


    /* ===== Part 2: scripted sessions ===== */

    session("");                        /* fresh pet */
    session("ffp");                     /* feed twice, then play restarts the streak */
    session("fps");                     /* three different actions */
    session("fpfpfp");                  /* alternating: no repeat penalty, stats cap at 100 */
    session("ffffffffff");              /* spamming feed: weaker, then harmful */
    session("fcf");                     /* clearing the sprite does not clear the streak */
    session("ffrf");                    /* reset gives a fresh pet and a fresh streak */
    session("f.f.p..s");                /* a mixed minute */
    session("Sss");                     /* sick, then sleeps it off */
    session("Tp");                      /* tantrum, then play to cheer up */
    session("............................................................");   /* 60 ticks, no care */

    /* Random walk: 20000 random presses; every stat must stay inside 0..100 after every one. */
    const char keys[] = "fps.ST c";
    unsigned seed = 12345; int bad = 0;
    state_init();
    for (int i = 0; i < 20000; i++) {
        seed = seed * 1103515245u + 12345u;
        press(keys[(seed >> 16) % 8]);
        for (int j = 0; j < 3; j++) if (pet[j] > 100) bad++;
        if (pet[3] > 3) bad++;
    }
    printf("random walk, 20000 presses, out-of-range values: %d\n", bad);

    /* --- register discipline (runs last: it changes the pet) --- */
    state_init();
    printf("regs init=%s feed=%s play=%s sleep=%s tick=%s clear=%s\n",
           ok(preserved((void *)state_init, 0, 0)), ok(preserved((void *)state_feed, 0, 0)),
           ok(preserved((void *)state_play, 0, 0)), ok(preserved((void *)state_sleep, 0, 0)),
           ok(preserved((void *)state_tick, 0, 0)), ok(preserved((void *)state_clear_activity, 0, 0)));
    printf("regs sickness=%s tantrum=%s apply_event(1)=%s apply_event(2)=%s apply_event(0)=%s\n",
           ok(preserved((void *)state_event_sickness, 0, 0)), ok(preserved((void *)state_event_tantrum, 0, 0)),
           ok(preserved((void *)state_apply_event, 1, 0)), ok(preserved((void *)state_apply_event, 2, 0)),
           ok(preserved((void *)state_apply_event, 0, 0)));
    return 0;
}