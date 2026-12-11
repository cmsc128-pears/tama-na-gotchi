# Tama-Na-Gotchi — Design Notes

## 1. State and Rules (Caretaker's Manual)

> Welcome, Caretaker! This manual explains how your virtual pet lives, how your actions affect it, and how those rules work under the hood in x86 assembly.

---

### 1.1 Meet Your Pet's Vital Stats

Your pet's well-being is measured by three vital stats, each ranging from **0** (critical) to **100** (maxed out). Every new pet starts healthy at **80** across all three stats.

| Stat / Field | Starting Value | Allowed Range | Offset in `pet` | Constant (`pet.inc`) |
|---|:---:|:---:|:---:|---|
| **Fullness** | 80 | 0–100 | +0 (4 bytes) | `PET_FULLNESS` |
| **Energy** | 80 | 0–100 | +4 (4 bytes) | `PET_ENERGY` |
| **Happiness** | 80 | 0–100 | +8 (4 bytes) | `PET_HAPPINESS` |
| **Activity** | 0 (`ACTION_NONE`) | 0–3 | +12 (4 bytes) | `PET_ACTIVITY` |

**Under the Hood:** All four fields live in one 16-byte `pet` block inside `segment .bss` (`PET_SIZE` = 16). Private tracking variables (`last_action`, `repeat_count`, and `tick_count`) are stored outside `pet` so other modules that read or save the pet's stats never break. Calling `state_init` (on startup or when confirming Reset) restores stats to 80 and resets activity, streaks, and `tick_count`. After each frame redraw, `main.asm` calls `state_clear_activity` to return `PET_ACTIVITY` to `ACTION_NONE`.

---

### 1.2 Care Actions & Controls

Press a single key to care for your pet. Each action helps one stat while gently trading off another, so good caretakers balance all three.

| Key | Action | Routine | Internal ID |
|:---:|---|---|:---:|
| **F** | **Feed** - Give your pet a meal | `state_feed` | 1 |
| **P** | **Play** - Play a game together | `state_play` | 2 |
| **S** | **Sleep** - Put your pet down for a nap | `state_sleep` | 3 |

#### Rule: Variety Matters! (Repetition Penalty)

Your pet gets bored or overwhelmed if you press the same button over and over:

1. **1st time:** Full benefit.
2. **2nd time in a row:** Diminished benefit.
3. **3rd+ time in a row:** Overdoing it—minimal benefit plus extra penalties.
4. **Switch actions** (for example, Feed → Play) to immediately reset the streak back to 1.
5. **Time passing** (`state_tick`) does **not** reset your current streak.

#### Feed - Press F (`state_feed`)

| Streak | Fullness | Energy | Happiness | What Happens |
|:---:|:---:|:---:|:---:|---|
| **1st** | +10 | -1 | +3 | A tasty, filling meal |
| **2nd** | +5 | -1 | 0 | Getting full—less exciting |
| **3rd+** | +2 | -3 | -3 | Overfed! Feels sluggish and uncomfortable |

#### Play - Press P (`state_play`)

| Streak | Fullness | Energy | Happiness | What Happens |
|:---:|:---:|:---:|:---:|---|
| **1st** | -3 | -6 | +10 | Fun playtime! |
| **2nd** | -3 | -9 | +5 | Getting tired—less fun |
| **3rd+** | -6 | -12 | +2 | Exhausted and hungry from overplaying |

#### Sleep - Press S (`state_sleep`)

| Streak | Fullness | Energy | Happiness | What Happens |
|:---:|:---:|:---:|:---:|---|
| **1st** | -3 | +12 | 0 | A restful, refreshing nap |
| **2nd** | -3 | +6 | -3 | Oversleeping—less restful and a bit boring |
| **3rd+** | -6 | +2 | -6 | Sleeping all day causes boredom and hunger |

**Under the Hood:** `record_action` compares the internal action ID (1, 2, or 3) against `last_action` to update `repeat_count`, and each action returns the updated streak count in `EAX`.

---

### 1.3 The Passage of Time (`state_tick`)

Time never stops for a virtual pet. `main.asm` calls `state_tick` every 10 seconds, and an internal `tick_count` divider paces the drops so the game feels relaxed while still updating noticeably during a demo:

| Stat | Drop | Frequency | Effective Rate |
|---|:---:|---|---|
| **Fullness** | -1 | Every 2 ticks | -1 every 20s (-3/min) |
| **Energy** | -1 | Every 3 ticks | -1 every 30s (-2/min) |
| **Happiness** | -1 | Every 3 ticks | -1 every 30s (-2/min) |

**Caretaker's Tip:** Fullness drops faster than Energy and Happiness, so keep an eye on mealtime! All stats stop cleanly at 0 and never go negative. When loading a save after a long break (capped at 30 offline ticks by `save.asm`), stats drop at most -15 Fullness, -10 Energy, and -10 Happiness.

---

### 1.4 Unexpected Troubles (Random Events)

Every now and then, life throws a curveball at your pet. Random events (triggered by Member 4's `src/events.asm`) immediately lower one of your pet's stats:

| Event ID | Event | Effect on Pet | Handler Routine | Return Value (`EAX`) |
|:---:|---|---|---|---:|
| 0 | **None** | Nothing happens | *(none)* | 0 *(via dispatcher)* |
| 1 | **Sickness** | **Energy -15** (min 0) | `state_event_sickness` | Updated Energy |
| 2 | **Tantrum** | **Happiness -15** (min 0) | `state_event_tantrum` | Updated Happiness |

**Under the Hood:** `events.asm` can either call `state_event_sickness` / `state_event_tantrum` directly or call the cdecl dispatcher `state_apply_event(int event_id)` (reads `event_id` from `[ebp + 8]`, returns 1 if an event was applied, or 0 for 0/unknown IDs).

---

### 1.5 Safety Rails & Calling Convention (Developer Reference)

- **Automatic Clamping (`clamp_stat` / `add_stat`):** Every stat change passes through `add_stat` and `clamp_stat`, using signed comparisons (`jge` / `jle`) to lock values strictly between 0 and 100.
- **32-bit cdecl Discipline:** Every exported routine returns in `EAX`, uses only `EAX`, `ECX`, and `EDX` as scratch registers, and strictly preserves `EBX`, `ESI`, `EDI`, and `EBP`.


## 2. Random Events (`src/events.asm`)

> Every so often the pet gets sick or throws a tantrum, which lowers one of its stats, and the player has to fix it with the matching action.

---

### 2.1 Random Number Generator

`events.asm` has its own small random number generator that uses the xorshift method. It keeps one 32-bit number in memory (`rng_state`). Each time a new random number is needed, it mixes that number up by shifting its bits left and right and combining them with XOR, then saves the result as the new state and returns it. This only needs `shl`, `shr` and `xor`, so it is short and fast.

The generator needs a starting number, called the seed. `rng_seed` gets the seed from the processor's cycle counter with the `RDTSC` instruction. That counter goes up billions of times a second, so the seed is different every time the game starts, and so is the order of events. The state must never be zero, because then every later number would be zero too, so if the counter gives zero a fixed backup number is used instead.

`rng_seed_with` sets a chosen seed, so tests always get the same events. `rng_range(n)` turns a random number into one from 0 to n − 1.

---

### 2.2 Rolling for an Event (`events_tick`)

The game loop calls `events_tick` once per tick, right after `state_tick`. It picks a number from 0 to 99:

| Number | Event | Event ID | What the player should do |
|---|---|:---:|---|
| 0–4 (5% chance) | Sickness | 1 | Let the pet sleep |
| 5–9 (5% chance) | Tantrum | 2 | Play with the pet |
| 10–99 | Nothing | 0 | |

So on average something happens about once every ten ticks. The chances are set in one block of `%define` lines at the top of the file, so they are easy to tune.

If an event was picked, `events_tick` passes its ID to `state_apply_event` in `state.asm`, which makes the actual change (energy −15 for sickness, happiness −15 for a tantrum, stopping at 0; see section 1.4). Keeping the stat change in `state.asm` means the amounts and the clamping live in one place. The event IDs come from `pet.inc`, so both files use the same numbers.

---

### 2.3 Showing the Event (`event_message`)

`events_tick` returns the event ID in `EAX`. The game passes it to `event_message`, which returns the text to show the player:

| Event ID | Message |
|:---:|---|
| 0 | *(empty)* |
| 1 | Your pet got sick! Energy -15. Let it sleep. |
| 2 | Your pet threw a tantrum! Happiness -15. Play with it. |

Any other ID also gives the empty message, so a bad ID can't read past the end of the message table.

**How the rest of the game uses it:** call `rng_seed` once at startup. Each tick, call `state_tick`, then `events_tick`. If `EAX` isn't 0, `push eax` / `call event_message` / `add esp, 4` and print the text it returns. Every routine follows the team's cdecl convention and leaves `EBX`, `ESI`, `EDI` and `EBP` unchanged.


## 3. Console I/O, Formatting, and Windows API (System Layer)

> This section explains how the game talks to Windows behind the scenes—reading single keypresses without waiting for Enter, keeping track of real time, and turning numbers into printable text.

---

### 3.1 Console Setup & Cleanup (`io.asm`)

Before the game starts, `io_init` puts the Windows terminal into "game mode." Before the game exits, `io_shutdown` puts everything back the way the user left it.

| Routine | When to Call | What It Does | Return Value (`EAX`) |
|---|---|---|---|
| **`io_init`** | Once at startup | Disables Enter-buffering and key echo, clears leftover keypresses, and turns on ANSI escape codes for screen drawing | `1` = interactive console<br>`0` = redirected file/pipe |
| **`io_shutdown`** | Once before exit | Restores the console's original input and output settings | `0` |

**Under the Hood:** `io.asm` only configures the console and reads input—it never prints to the screen. Drawing text stays with `asm_io` (`print_string`). Ctrl+C is intentionally left active (`ENABLE_PROCESSED_INPUT`) so the user can always force-quit cleanly.

---

### 3.2 Reading Keys & Timed Waits (`io_read_key`, `io_wait_key`)

Instead of freezing the game until the player hits Enter, these routines grab a single key immediately—either waiting forever or giving up after a time limit so the game clock can keep ticking.

| Routine | Signature | Behavior |
|---|---|---|
| **`io_read_key`** | `int io_read_key(void)` | Waits as long as needed for one key (no timeout) |
| **`io_wait_key`** | `int io_wait_key(unsigned ms)` | Waits up to `ms` milliseconds for one key, then returns |

#### Return Values (`EAX`)

| Return Value | Constant | Meaning |
|:---:|---|---|
| **0–255** | *(character code)* | A key was pressed (for example, `'f'`, `'p'`, `'s'`, or `'q'`) |
| **-1** | `IO_KEY_EOF` | Input ended or failed (for example, end of a test script) |
| **-2** | `IO_KEY_TIMEOUT` | Time ran out with no key pressed (`io_wait_key` only) |

#### What Keys Are Accepted vs. Ignored

- **Accepted:** Normal character keys (letters, numbers, Space, Enter, Escape, Backspace, Tab).
- **Ignored:** Non-character keys (arrow keys, Shift, Ctrl, Alt, F1–F12), key releases, mouse clicks, and window resizes. Ignored events are skipped silently without resetting the countdown timer.
- **Game Rules Stay Separate:** `io.asm` only reports *which* character was pressed. Deciding whether a key is a valid command (`F`, `P`, `S`, `Q`) happens in `main.asm`.

**Under the Hood:** When input is piped from a file during automated testing (`is_console = 0`), `io_wait_key` skips Windows console events, ignores the `ms` timer, and simply reads one raw byte at a time until end-of-file (`IO_KEY_EOF`).

---

### 3.3 Game Clocks (`io_time_ms`, `io_wall_time`)

The game uses two different Windows clocks because measuring short animation ticks and measuring hours away from the computer are two different jobs.

| Routine | What It Measures | Best Used For | Important Note |
|---|---|---|---|
| **`io_time_ms`** | Milliseconds since Windows started | Game ticks and once-a-second screen redraws | Resets on PC restart and wraps after ~49.7 days—**never store in the save file** |
| **`io_wall_time`** | Real-world seconds since 1 Jan 1970 (Unix time) | Save-file timestamps | Survives closing the game and restarting the PC |

**Under the Hood:** Always measure elapsed time with unsigned subtraction (`now - earlier`) so timer wrap-around stays safe. For `io_wall_time`, Windows reports time in 100-nanosecond steps since 1601; the routine subtracts the 1601–1970 offset (`FILETIME_UNIX_HI:FILETIME_UNIX_LO`) and divides by `10,000,000` (`FILETIME_PER_SEC`) to get whole Unix seconds (returning `0` if the system clock is set before 1970).

---

### 3.4 Number-to-Text Formatting (`fmt.asm`)

Because pet stats and timers are stored as binary integers, `fmt.asm` converts them into null-terminated decimal strings that can be printed to the screen. It is completely standalone and does not depend on `pet.inc` or `winapi.inc`.

| Routine | Signature | Required Buffer Size | Constant | Return Value (`EAX`) |
|---|---|---|---|---|
| **`fmt_uint`** | `int fmt_uint(unsigned value, char *buf)` | **11 bytes** (`"4294967295"` + `\0`) | `FMT_UINT_BUF` | Characters written (excluding `\0`) |
| **`fmt_int`** | `int fmt_int(int value, char *buf)` | **12 bytes** (`"-2147483648"` + `\0`) | `FMT_INT_BUF` | Characters written, including `'-'` (excluding `\0`) |

**Under the Hood:** `fmt_uint` repeatedly divides by `10` to peel off digits from right to left, pushes each ASCII digit onto the stack, and pops them back out in forward order into `buf`. For negative numbers, `fmt_int` writes `'-'`, negates the value, and hands it off to `fmt_uint`—which even handles the smallest 32-bit integer (`-2147483648`) cleanly with no special case.

---

### 3.5 Windows API Definitions & Calling Conventions (`winapi.inc`)

`winapi.inc` is the shared include-guarded header (`WINAPI_INC`) that gives `io.asm` direct access to 32-bit Windows (`kernel32` / `libkernel32.a` when linking with MinGW `gcc`).

#### Win32 Imports

| Purpose | Imported `kernel32` Functions (`stdcall`) |
|---|---|
| **Console Setup** | `_GetStdHandle@4`, `_GetConsoleMode@8`, `_SetConsoleMode@8`, `_FlushConsoleInputBuffer@4` |
| **Input & Waiting** | `_WaitForSingleObject@8`, `_ReadConsoleInputA@16`, `_ReadFile@20` |
| **Clocks** | `_GetTickCount@0`, `_GetSystemTimeAsFileTime@4` |

#### Key Constants & Struct Offsets

- **Handles & Modes:** `STD_INPUT_HANDLE` (`-10`), `STD_OUTPUT_HANDLE` (`-11`), input flags (`ENABLE_PROCESSED_INPUT`, `ENABLE_LINE_INPUT`, `ENABLE_ECHO_INPUT`), and output flags (`ENABLE_PROCESSED_OUTPUT`, `ENABLE_VIRTUAL_TERMINAL_PROCESSING`).
- **Wait Results:** `INFINITE` (`0xFFFFFFFF`), `WAIT_OBJECT_0` (`0`), `WAIT_TIMEOUT` (`0x102`).
- **`INPUT_RECORD` Layout (20 bytes):** `IR_EVENT_TYPE` (+0, checks `KEY_EVENT` = 1), `IR_KEY_DOWN` (+4, nonzero = pressed), and `IR_ASCII_CHAR` (+14, character byte; `0` for non-character keys).
- **Unix Time Constants:** `FILETIME_UNIX_LO` (`0xD53E8000`), `FILETIME_UNIX_HI` (`0x019DB1DE`), and `FILETIME_PER_SEC` (`10000000`).

#### Calling Convention & Build Rules (Developer Reference)

- **Our Public Routines (`cdecl`):** Every routine in `io.asm` and `fmt.asm` uses the `CFUNC` macro (`nasm -f win32`) to export both underscore-prefixed and plain symbols. Arguments are pushed right-to-left, **the caller cleans up the stack** (`add esp, N`), return values come back in `EAX`, and `EBX`, `ESI`, `EDI`, and `EBP` are preserved.
- **Win32 API Calls (`stdcall`):** Decorated as `_Name@N` (where `N` is total argument bytes). Arguments are pushed right-to-left, **the Win32 function cleans up the stack itself** (do not `add esp` after the call), and it preserves the same callee-saved registers (`EBX`, `ESI`, `EDI`, `EBP`).


## 4. Save File (`src/save.asm`)

> The pet keeps living while the game is closed. Its stats are saved when you quit, and when you come back it has aged by the time you were away, but never so much that it is wiped out.

---

### 4.1 Saving and Loading

| Routine | When to call it | What it does |
|---|---|---|
| `save_write(save_default_name)` | When the game closes | Writes the pet's fullness, energy and happiness plus the current time to `saves/tamagotchi.sav`. Returns 1 if it worked, 0 if not. |
| `save_load(save_default_name)` | At startup, after `state_init` | Reads the stats back into `pet` and ages the pet for the time it was away. Returns 1 if it loaded, 0 if there is no save yet. |

The save file is 20 bytes: a `TAMA` tag that marks it as our file, the three stats, and the time it was saved. `save_load` refuses a file that is too short, doesn't start with the tag, or has a stat above 100. In that case it returns 0 and the pet keeps the fresh stats from `state_init`. `PET_ACTIVITY` is not saved, because it only picks the sprite for one redraw.

The time comes from `io_wall_time` (section 3.3), the real clock in seconds since 1970, so it still works after the PC was restarted. Files are opened and written with the C runtime that MinGW already links (`fopen`, `fread`, `fwrite`, `fclose`).

---

### 4.2 Aging While the Game Was Closed (`save_age_pet`)

After loading, `save_load` works out how many seconds the game was closed and calls `save_age_pet`. It runs `state_tick` once for every full minute away, so the pet loses stats at exactly the same rate as in the game (fullness −2, energy −1, happiness −1 per tick, stopping at 0).

| Time away | Ticks run | A pet saved at 80 / 80 / 80 comes back at |
|---|:---:|---|
| Under 1 minute | 0 | 80 / 80 / 80 |
| 10 minutes | 10 | 60 / 70 / 70 |
| 30 minutes or more | 30 (the cap) | 20 / 50 / 50 |

**The cap:** however long the game was closed, at most 30 ticks are counted, so a pet left for a week comes back hungry but alive. If the computer's clock was moved backwards, the time away counts as 0. The minutes-per-tick and the cap are two `%define` lines at the top of `save.asm` (`OFFLINE_SECS_PER_TICK`, `OFFLINE_MAX_TICKS`).

## 5. The Game Loop (`src/main.asm`)

> `main.asm` has no pet rules, drawing, or Windows code of its own. It calls the other modules in order, over and over, so the pet keeps living while the player watches.

---

### 5.1 Startup

`driver.c` calls `asm_main`, which runs these steps once: `io_init` (game mode console), `state_init` (80 / 80 / 80), `save_load` (replace the fresh stats with the saved ones, if a save exists), `rng_seed`, and `io_time_ms` (note the start time). `save_load` must come after `state_init`.

---

### 5.2 One Lap of the Loop

| Step | What happens | Calls |
|:---:|---|---|
| 1 | Build the screen and print it | `build_frame`, `print_string` |
| 2 | Reset the activity so an action's sprite shows for one redraw only | `state_clear_activity` |
| 3 | Wait for a key, with a time limit | `io_wait_key` |
| 4 | Act on the key (below) | `state_*` |
| 5 | If a tick is due, run it (below) | `state_tick`, `events_tick` |

The time limit on `io_wait_key` makes the loop wake up on its own, so time passes and the screen redraws (at least twice a second) even if the player does nothing.

| Key | Action |
|:---:|---|
| `f` / `p` / `s` | `state_feed` / `state_play` / `state_sleep`, then redraw |
| `r` | `state_init`: a new pet and a fresh repeat streak |
| `q` | Show the quit prompt (section 5.4) |
| timeout, or any other key | Ignored |
| end of input (`-1`) | Leave the loop, so scripted test runs finish |

---

### 5.3 Time Passing

The clock is checked on every lap, so key presses never delay a tick:

```
if (io_time_ms() - last_tick) >= TICK_MS:   ; unsigned subtraction
    last_tick = now
    state_tick                              ; stats drop (section 1.3)
    events_tick                             ; maybe sickness or a tantrum (section 2.2)
    if the event ID is not 0: show event_message
```

A tick is about every 10 seconds. `io_time_ms` is only for short gaps; the save file uses `io_wall_time` (section 3.3).

---

### 5.4 Quitting

`q` asks `Quit the game? Your pet will be saved.  [Y] Yes  [N] No`. **Y** calls `save_write`, then `io_shutdown` (which restores the console), then exits. **N** returns to the loop.

## 6. Rendering (`src/render.asm, src/sprites.asm`)

> `render.asm` turns the pet's stats into visuals on screen. It picks a mood, looks up a matching picture, draws the stat bars, and hands off the finished screen to main.asm to print.

---

### 6.1. The Big Idea

`build_frame` writes the whole screen into `frame_buf` as one continuous string. `EDI` is the write cursor: each helper writes its output at `EDI` and leaves `EDI` just past the last byte it wrote, so the next piece continues from there. When the frame is complete, `main.asm` prints `frame_buf` in one go.

`render_asm` also exports two shared variables, `render_message` and `render_controls`. Each holds the address of a text string (`0` if unused). If a variable is nonzero,`build_frame` falls back to the default, which is a blank event line for `render_message`, and the normal `ctrl_txt` controls for `render_controls`. This lets `main.asm` insert event messages and Yes/No prompts without `render.asm` needing to know why they are there.

| Routine | Signature | What It Does | Return Value (`EAX`) |
|---|---|---|---|
| **`get_mood`** | `int get_mood(int fullness, int energy, int happiness, int activity)` | Picks the mood ID for the pet | Mood ID (0–7) |
| **`build_frame`** | `void build_frame(void)` | Builds the full screen text in `frame_buf` | *(none)* |

| Shared Data | Type | Meaning |
|---|---|---|
| **`frame_buf`** | 4096-byte buffer | The finished screen text that `main.asm` prints |
| **`render_message`** | 4-byte address | Text for the event line (`0` means no message) |
| **`render_controls`** | 4-byte address | Text that replaces the normal controls (`0` means use default) |

`render.asm` has no pet rules and no Windows code. It only reads `pet` and never changes it. The number-to-text work is done by `fmt_uint`, which lives in another file (`fmt.asm`). `main.asm` sets the two slots, `render_message` and `render_controls` if needed, `build_frame`, prints `frame_buf`, then calls `state_clear_activity`.

---

### 6.2 Choosing the Mood (`get_mood`)

The mood is decided by the first rule below that applies:

| Priority | Rule | Mood |
|:---:|---|---|
| 1 | The pet is doing an action right now (`PET_ACTIVITY`) | Feed → **Eating**, Play → **Playing**, Sleep → **Sleeping** |
| 2 | The lowest stat is below `LOW_THRESHOLD` (30) | Fullness → **Hungry**, Energy → **Tired**, Happiness → **Sad** |
| 3 | The lowest stat is at or above `HIGH_THRESHOLD` (70) | **Happy** |
| 4 | Anything else | **Idle** |

**How "lowest stat" works:** `get_mood` starts by assuming fullness is the lowest, then replaces it with energy only if energy is *strictly* lower, then with happiness only if that is strictly lower than the current lowest. So if stats tie, the earlier one wins (fullness, then energy, then happiness). Checking only the lowest stat covers all three at once: if the lowest is at least 70, every stat is.

**Why activity comes first:** pressing **F** should show the pet eating even if it is still a little hungry. `state_clear_activity` runs right after the redraw, so each action's sprite shows for exactly one frame (see section 5.2).

**Under the Hood:** `get_mood` is a normal cdecl routine. The four arguments are at `[ebp+8]`, `[ebp+12]`, `[ebp+16]`, `[ebp+20]`, and it only uses `EAX`, `ECX`, and `EDX`. `build_frame` pushes them right-to-left and removes them with `add esp, 16`.

---

### 6.3 Moods, Pictures, and Messages

Every mood ID is an index into two parallel tables: `sprite_table` (in `sprites.asm`) and `status_table` (in `render.asm`). Each table entry is a 4-byte address, so the lookup is `[table + mood * 4]`.

| ID | Mood | Face | Status Message |
|:---:|---|:---:|---|---|
| 0 | `MOOD_IDLE` | `● ω ●` | Just chilling. |
| 1 | `MOOD_HAPPY` | `ᵔ ◡ ᵔ` | Over the moon! |
| 2 | `MOOD_HUNGRY` | `>  ᆺ <` | Tumtum hurts. |
| 3 | `MOOD_TIRED` | `‾ ⌓ ‾` | Eepy. |
| 4 | `MOOD_SLEEPING` | `∪ ω ∪` + `zzZ` | Honk shoo mimimimi ~ |
| 5 | `MOOD_EATING` | `● ⤙ ●` | Nom noms! |
| 6 | `MOOD_SAD` | `T ◠ T` | Blossom is sad. |
| 7 | `MOOD_PLAYING` | `● ᴗ –` | Having so much fun! |

All eight sprites share the same flower-topped body, and only the face changes. `sprites.asm` is data only: it contains no code and exports just `sprite_table`.

**Under the Hood:** The last two lines of `sprites.asm` are a safety check. If `sprite_table` doesn't have exactly `MOOD_COUNT * 4` bytes, one of the `times` lines gets a negative count and the build fails. So adding a mood to `pet.inc` without adding its sprite is caught at assembly time, not as a crash during play.

---

### 6.4 Building the Frame (`build_frame`)

`build_frame` saves every register with `pusha`/`popa`, so `main.asm`'s registers are untouched. Then it writes these pieces in order:

1. **Clear sequence:** `ESC[2J` followed by `ESC[H` (clear screen, go to top-left).
2. **Title block:** the `TAMA-NA-GOTCHI` banner.
3. **Mood:** push the four `pet` values and call `get_mood`. The result is kept in `EBX` (safe, because `popa` restores it).
4. **Sprite:** write pink, then its sprite, then the color reset, then a blank line.
5. **Three stat rows:** Fullness, Energy, Happiness, each as `label` + colored bar + `]` + number (number is written by `fmt_uint`m see 6.5).
6. **Status line:** a blank line, then the message from `status_table[mood]`.
7. **Event line:** if `render_message` is not `0`, write yellow, a 3-space indent, then the message text. Either way, the line ends with the color reset and a newline. With no message, this leaves an empty line, so the controls below don't jump up and down when a message appears or disappears.
8. **Divider:** a line of `─` characters.
9. **Controls line:** the text in `render_controls` if it is not 0, otherwise the default `ctrl_txt` (keys come from `KEY_*` in `pet.inc`).
10. A final `0` byte ends the string.

**Under the Hood:** `main.asm`'s `draw_frame` skips the first 4 bytes of `frame_buf` (the `ESC[2J`) so redraws don't clear the screen and flicker. Therefore, the clear sequence must stay the first thing written, and it must stay 4 bytes long.

`EBX` holds the mood ID from step 3 until step 6. Nothing in between may change it, which is why `append_str`, `build_bar`, `colored_bar`, and `fmt_uint` must leave `EBX` alone.

---

### 6.4.1 Stat Bars

Each bar is 10 cells wide and each cell is worth 10 points. The number of filled cells is `value / 10`, rounded down, so 79 shows 7 filled cells and 100 shows all 10. A filled cell is the block character `▆` (U+2586), written as 3 UTF-8 bytes (`E2 96 86`). An empty cell is one space.

| Value | Bar Color | Same Rule As |
|---|---|---|
| Below `LOW_THRESHOLD` (30) | Red | Mood becomes Hungry / Tired / Sad |
| Below `HIGH_THRESHOLD` (70) | Yellow | Mood is Idle |
| 70 or more | Green | Mood can be Happy |

`colored_bar` uses the same two constants as `get_mood`, so the bar colors and the pet's mood always agree.

---

### 6.5 Helper Routines (Developer Reference)

Th first three helpers are internal to `render.asm`. They are **not** cdecl, so they take input in registers and move `EDI` forward. `fmt_uint` is the exception: it is a normal cdecl routine from another file.

| Helper | Input | What It Does |
|---|---|---|
| `append_str` | `ESI` = 0-terminated string | Copies the string to `EDI` (the `0` is not copied) |
| `build_bar` | `EAX` = value | Writes the 10 cells |
| `colored_bar` | `EAX` = value | Writes the color code, then `build_bar`, then the color reset |
| `fmt_uint` (external, not cdecl) | [esp + 4] = value, [esp + 8] = buffer address | Writes the digits (and a `0` byte) at the buffer. Returns the digit count in `EAX`|

**Under the Hood:** `fmt_uint` doesn't move `EDI` for you. `build_frame` pushes the cursor and the value, calls it, removes the arguments with `add esp, 8`, then does `add edi, eax` to hop the pencil past the digits. The `0` byte `fmt_uint` writes gets overwritten by the next piece, so it does no harm. This is like a helper who writes the number on your paper and says "I wrote 3 characters". You still have to move your own pencil.

**Buffer size:** `frame_buf` is 4096 bytes. One frame (title, sprite, three bars, messages, divider, controls) is well under that, and the multi-byte characters (sprite, bars, title box, divider) are the largest part. `main.asm` copies the frame into a bigger `out_buf` (8192 bytes) because it adds `ESC[K` before every newline.

### 6.6 Messages and Prompts (`render_messsage`, `render_controls`)

Both slots live in `.bss`, so they start at `0` (empty). They hold *addresses* of the text, not the the text itself.

| Situation | Who sets the slots | What shows up |
|---|---|---|
| Normal play | Neither is set (or `render_message` holds an event) | Event text in yellow (if any), default controls |
| Reset or Quit prompt open | `draw_frame` sets both just before `build_frame` | Prompt text on the event line, `[Y] Yes   [N] No` as the controls |
|Pet was just reset | `main.asm` puts `reset_txt`in `render_message` | Confirmation text for 8 seconds (`MSG_SHOW_MS`)|




