/* Declarations shared by test_state.c, test_events.c and test_save.c.
 * state.asm exports plain names (no leading underscore), so each routine is
 * bound to its exact assembly name with __asm__("..."). That works the same
 * on Linux and on 32-bit Windows. */
typedef struct { int fullness, energy, happiness, activity; } Pet;

extern Pet pet __asm__("pet");
void state_init(void)            __asm__("state_init");
int  state_feed(void)            __asm__("state_feed");
int  state_play(void)            __asm__("state_play");
int  state_sleep(void)           __asm__("state_sleep");
int  state_tick(void)            __asm__("state_tick");
int  state_clear_activity(void)  __asm__("state_clear_activity");
int  state_apply_event(int id)   __asm__("state_apply_event");

void rng_seed(void)              __asm__("rng_seed");
void rng_seed_with(unsigned s)   __asm__("rng_seed_with");
unsigned rng_next(void)          __asm__("rng_next");
unsigned rng_range(unsigned n)   __asm__("rng_range");
extern unsigned rng_state        __asm__("rng_state");
int  events_tick(void)           __asm__("events_tick");
const char *event_message(int id) __asm__("event_message");

int  save_age_pet(int seconds)   __asm__("save_age_pet");
int  save_write(const char *f)   __asm__("save_write");
int  save_load(const char *f)    __asm__("save_load");

static void set_pet(int f, int e, int h) { pet.fullness = f; pet.energy = e; pet.happiness = h; }
