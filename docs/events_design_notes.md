# Design notes

## 2. Random Events (`src/events.asm`)

`events.asm` makes the game a little unpredictable. Every so often the pet gets sick or throws a tantrum, which lowers one of its stats, and the player has to fix it with the matching action.

### 2.1 Random number generator

The file has its own small random number generator, using the xorshift method. It keeps one 32-bit number in memory (`rng_state`). Each time a new random number is needed, it mixes that number up by shifting its bits left and right and combining them with XOR, then saves the result as the new state and returns it. This only needs `shl`, `shr` and `xor`, so it is short and fast.

The generator has to start somewhere, which is called the seed. `rng_seed` takes the seed from the processor's cycle counter with the `RDTSC` instruction. That counter goes up billions of times a second, so it is different every time the game starts, and so is the order of events. The state must never be zero, because zero would make every later number zero too, so if the counter gives zero a fixed backup number is used instead.

`rng_seed_with` sets the seed to a chosen number. The tests use it so the same seed always gives the same events. `rng_range(n)` turns a random number into one from 0 to n − 1.

### 2.2 Picking an event

`events_roll` picks a number from 0 to 99 and decides what happens. It does not change any stats.

| Number | Event | Event ID | What the player should do |
|---|---|:---:|---|
| 0–4 (5% chance) | Sickness | 1 | Let the pet sleep |
| 5–9 (5% chance) | Tantrum | 2 | Play with the pet |
| 10–99 | Nothing | 0 | |

So on average something happens about once every ten ticks. The chances are set in one block of `%define` lines at the top of the file, so they are easy to tune.

### 2.3 Applying the event

`events_tick` is what the game loop calls, once per tick right after `state_tick`. It calls `events_roll`, and if an event was picked, it passes the event ID to `state_apply_event` in `state.asm`. That routine makes the actual change (energy −15 for sickness, happiness −15 for a tantrum, stopping at 0), as described in section 1.4. Keeping the stat change in `state.asm` means the amounts and the clamping live in one place.

`events_tick` returns the event ID. The game passes it to `event_message`, which gives back the text to show the player, such as "Your pet got sick! Energy -15. Let it sleep." For no event it gives an empty message.

### 2.4 How the rest of the game uses it

- At startup, call `rng_seed` once.
- Each tick: `call state_tick`, then `call events_tick`. If the result in EAX isn't 0, `push eax` / `call event_message` / `add esp, 4` and print the text it returns.

Every routine follows the team's cdecl convention: arguments on the stack, result in EAX, and EBX, ESI, EDI and EBP left unchanged. The event IDs (0, 1, 2) match the `EVENT_*` constants in `state.asm`.