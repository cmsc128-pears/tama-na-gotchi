# Tama-Na-Gotchi — Design Notes

## 1. State and Rules (Caretaker's Manual)

> Welcome, Caretaker! This manual explains how your virtual pet lives, how your actions affect it, and how those rules work under the hood in x86 assembly.

---

### 1.1 Meet Your Pet's Vital Stats

Your pet's well-being is measured by three vital stats, each ranging from **0** (critical) to **100** (maxed out). Every new pet starts healthy at **80** across all three stats.

| Stat | Starting Value | Allowed Range | Offset in `pet` | Constant (`pet.inc`) |
|---|:---:|:---:|:---:|---|
| **Fullness** | 80 | 0–100 | +0 (4 bytes) | `PET_FULLNESS` |
| **Energy** | 80 | 0–100 | +4 (4 bytes) | `PET_ENERGY` |
| **Happiness** | 80 | 0–100 | +8 (4 bytes) | `PET_HAPPINESS` |

**Under the Hood:** All three stats live in one 12-byte `pet` block inside `segment .bss` (`PET_SIZE` = 12). Repeat-tracking variables (`last_action` and `repeat_count`) are stored privately outside `pet` so other modules that read or save `pet` never break.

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
| **1st** | +20 | -2 | +5 | A tasty, filling meal |
| **2nd** | +10 | -2 | 0 | Getting full—less exciting |
| **3rd+** | +5 | -5 | -5 | Overfed! Feels sluggish and uncomfortable |

#### Play - Press P (`state_play`)

| Streak | Fullness | Energy | Happiness | What Happens |
|:---:|:---:|:---:|:---:|---|
| **1st** | -5 | -10 | +20 | Fun playtime! |
| **2nd** | -5 | -15 | +10 | Getting tired—less fun |
| **3rd+** | -10 | -20 | +5 | Exhausted and hungry from overplaying |

#### Sleep - Press S (`state_sleep`)

| Streak | Fullness | Energy | Happiness | What Happens |
|:---:|:---:|:---:|:---:|---|
| **1st** | -5 | +25 | 0 | A restful, refreshing nap |
| **2nd** | -5 | +12 | -5 | Oversleeping—less restful and a bit boring |
| **3rd+** | -10 | +5 | -10 | Sleeping all day causes boredom and hunger |

**Under the Hood:** `record_action` compares the internal action ID (1, 2, or 3) against `last_action` to update `repeat_count`, and each action returns the updated streak count in `EAX`.

---

### 1.3 The Passage of Time (`state_tick`)

Time never stops for a virtual pet. On every game tick, your pet naturally gets hungrier, tireder, and lonelier:

| Stat | Drop per Tick |
|---|:---:|
| **Fullness** | -2 |
| **Energy** | -1 |
| **Happiness** | -1 |

**Caretaker's Tip:** Fullness drops twice as fast as Energy and Happiness, so keep an eye on mealtime! All stats stop cleanly at 0 and never go negative.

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
