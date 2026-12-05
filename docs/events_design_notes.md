# Design notes

## Random events

`events.asm` makes the game a little unpredictable. Every so often the pet gets sick or
throws a tantrum, which lowers one of its stats, and the player has to fix it with the
matching action.

### Random number generator

The file has its own small random number generator, using the xorshift method. It keeps
one 32-bit number in memory (`rng_state`). Each time a new random number is needed, it
mixes that number up by shifting its bits left and right and combining them with XOR,
then saves the result as the new state and returns it. This only needs `shl`, `shr` and
`xor`, so it is short and fast.

The generator has to start somewhere, which is called the seed. `rng_seed` takes the seed
from the processor's cycle counter with the `RDTSC` instruction. That counter goes up
billions of times a second, so it is different every time the game starts, and so is the
order of events. The state must never be zero, because zero would make every later number
zero too, so if the counter gives zero a fixed backup number is used instead.

`rng_seed_with` sets the seed to a chosen number. The tests use it so the same seed always
gives the same events. `rng_range(n)` turns a random number into one from 0 to n − 1 by
taking the remainder after dividing by n.

### Events

`events_tick` is called by the game loop once each time the stats decay. It picks a number
from 0 to 99 and decides what happens:

| Number | Event | Effect | What the player should do |
|---|---|---|---|
| 0–4 (5% chance) | Sickness | Energy drops by 15 | Let the pet sleep |
| 5–9 (5% chance) | Tantrum | Happiness drops by 15 | Play with the pet |
| 10–99 | Nothing | No change | |

So on average something happens about once every ten ticks. The actual stat changes are
done by `event_sickness` and `event_tantrum`. Each one lowers only its own stat and stops
at 0, so a stat never goes negative. `events_tick` returns which event happened (0 for
none, 1 for sickness, 2 for tantrum). The game then passes that number to `event_message`,
which gives back the text to show the player, such as "Your pet got sick! Energy -15. Let
it sleep." For no event it gives an empty message.

The chance of each event and how much it lowers a stat are set in one block of `%define`
lines at the top of the file, so they are easy to tune.

### How the rest of the game uses it

- At startup, call `rng_seed` once.
- Each decay tick, `push pet` / `call events_tick` / `add esp, 4`, then show the message
  from `event_message` if the result isn't 0.

Every routine follows the team's calling convention from `include/pet.inc`: arguments on
the stack, result in EAX, and EBX, ESI, EDI and EBP are left unchanged. The routines use
the stat offsets from `pet.inc`, so they work on the shared `pet` block from `state.asm`.