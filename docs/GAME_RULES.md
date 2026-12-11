# Tama-Na-Gotchi: Game Rules

This document is the single source of truth for all gameplay rules and numbers in Tama-Na-Gotchi.

---

## 1. Pet Stats

Your pet has three stats. Every stat is clamped to **0–100** (never below 0, never above 100) and starts at **80** on a new game or reset.

| Stat | Starting Value | Min | Max |
| --- | :---: | :---: | :---: |
| **Fullness** | 80 | 0 | 100 |
| **Energy** | 80 | 0 | 100 |
| **Happiness** | 80 | 0 | 100 |

---

## 2. Controls

Keys are case-insensitive (both lowercase and uppercase work):

| Key | Action | Behavior |
| :---: | --- | --- |
| **F** | Feed | Feeds the pet and briefly shows the eating sprite |
| **P** | Play | Plays with the pet and briefly shows the playing sprite |
| **S** | Sleep | Puts the pet to sleep and briefly shows the sleeping sprite |
| **R** | Reset | Opens a Y/N confirmation prompt; **Y** resets stats to 80, clears streaks/tick count, and overwrites the save file |
| **Q** | Quit | Opens a Y/N confirmation prompt; **Y** saves the pet and exits |

---

## 3. Player Actions & Repetition Rules

Repeating the exact same action consecutively weakens its benefit and adds penalties.

- Switching to a **different** action resets the repeat streak back to **1**.
- Passive time ticks and random events do **not** reset the streak.

### Feed (F)

| Consecutive Use | Fullness | Energy | Happiness | Notes |
| :---: | :---: | :---: | :---: | --- |
| 1st | +10 | -1 | +3 | Normal meal |
| 2nd | +5 | -1 | 0 | Getting full; less rewarding |
| 3rd+ | +2 | -3 | -3 | Overfeeding causes sluggishness and discomfort |

### Play (P)

| Consecutive Use | Fullness | Energy | Happiness | Notes |
| :---: | :---: | :---: | :---: | --- |
| 1st | -3 | -6 | +10 | Fun play session |
| 2nd | -3 | -9 | +5 | Getting tired; less fun |
| 3rd+ | -6 | -12 | +2 | Overplaying drains energy and increases hunger |

### Sleep (S)

| Consecutive Use | Fullness | Energy | Happiness | Notes |
| :---: | :---: | :---: | :---: | --- |
| 1st | -3 | +12 | 0 | Restful nap |
| 2nd | -3 | +6 | -3 | Oversleeping is less restful and mildly boring |
| 3rd+ | -6 | +2 | -6 | Prolonged sleep causes boredom and hunger |

---

## 4. Time Decay

The game loop runs a tick every **10 seconds** (`state_tick`). Stats drop on a paced schedule using an internal tick counter:

| Stat | Drop | Frequency | Effective Rate |
| --- | :---: | --- | --- |
| **Fullness** | -1 | Every 2 ticks | -1 every 20s (-3 per minute) |
| **Energy** | -1 | Every 3 ticks | -1 every 30s (-2 per minute) |
| **Happiness** | -1 | Every 3 ticks | -1 every 30s (-2 per minute) |

---

## 5. Moods & Priority

The displayed sprite and status line are chosen in this priority order:

1. **Current Activity** (shown for one redraw right after pressing **F**, **P**, or **S**).
2. **Low Stat Warning** (if the lowest stat is below **30**).
3. **Happy** (if all three stats are **70 or higher**).
4. **Idle** (otherwise).

| Priority | Mood | Status Line | When It Shows |
| :---: | --- | --- | --- |
| 1 | **Eating** (`MOOD_EATING`) | Nom noms! | Right after pressing **F** |
| 1 | **Playing** (`MOOD_PLAYING`) | Having so much fun! | Right after pressing **P** |
| 1 | **Sleeping** (`MOOD_SLEEPING`) | Honk shoo mimimimi ~ | Right after pressing **S** |
| 2 | **Hungry** (`MOOD_HUNGRY`) | Tumtum hurts. | Lowest stat is Fullness (< 30) |
| 2 | **Tired** (`MOOD_TIRED`) | Eepy. | Lowest stat is Energy (< 30) |
| 2 | **Sad** (`MOOD_SAD`) | Blossom is sad. | Lowest stat is Happiness (< 30) |
| 3 | **Happy** (`MOOD_HAPPY`) | Over the moon! | All three stats >= 70 |
| 4 | **Idle** (`MOOD_IDLE`) | Just chilling. | Default state |

### Pet Sprites

| Idle | Happy | Eating | Playing |
|:---:|:---:|:---:|:---:|
| ![Idle](../assets/sprites/idle.png) | ![Happy](../assets/sprites/happy.png) | ![Eating](../assets/sprites/eating.png) | ![Playing](../assets/sprites/playing.png) |

| Sleeping | Hungry | Tired | Sad |
|:---:|:---:|:---:|:---:|
| ![Sleeping](../assets/sprites/sleeping.png) | ![Hungry](../assets/sprites/hungry.png) | ![Tired](../assets/sprites/tired.png) | ![Sad](../assets/sprites/sad.png) |

---

## 6. Random Events

Once per tick (every 10 seconds), `events_tick` rolls a number from 0 to 99:

| Roll | Chance | Event | Stat Effect | Message Duration |
| :---: | :---: | --- | --- | --- |
| 0–4 | 5% | **Sickness** | Energy -15 (clamped at 0) | 8 seconds |
| 5–9 | 5% | **Tantrum** | Happiness -15 (clamped at 0) | 8 seconds |
| 10–99 | 90% | **None** | No change | — |

---

## 7. Saving & Offline Aging

- When you quit (or confirm Reset), the pet's stats and current timestamp are saved to `saves/tamagotchi.sav`.
- When you relaunch the game, the saved stats are loaded and aged using `state_tick`:
  - **1 tick per 60 seconds** the game was closed.
  - **Capped at 30 ticks** maximum (so even after a long break, stats drop at most **-15 Fullness**, **-10 Energy**, and **-10 Happiness**).
