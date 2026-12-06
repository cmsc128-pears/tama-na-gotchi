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
