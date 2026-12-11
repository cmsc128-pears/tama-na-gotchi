# tama-na-gotchi

A terminal Tamagotchi-style virtual pet in x86 32-bit NASM assembly.

made by **pears**  

**P**ercie Louise Y. Samaniego  
**E**rine Lourdes L. Medalla  
**A**drienne Nicole V. Tipon  
**R**yona Cassandra P. Honrado  
**S**amantha F. Mok

## What you need

- Windows 10 or 11
- **Git Bash** (or MSYS2 MINGW32) with `nasm` and `mingw-w64-i686-toolchain` on PATH

`make` only works inside Git Bash / MSYS2, not in PowerShell.

## Build and run

Open Git Bash in the repo folder:

```bash
make          # build tama.exe
make run      # build and play
make check    # run all the tests (make test does the same)
make clean    # delete build output
```

`make run` works in Git Bash because it starts the game through `winpty` (included with Git for Windows). Git Bash's own window is not a real Windows console, so if you start the game by hand there, use `winpty ./tama.exe`.

To play in **PowerShell or Windows Terminal**, build in Git Bash first, then from the repo folder run:

```powershell
.\tama.exe
```

Always start the game from the repo folder, so the save file is written to `saves/tamagotchi.sav`.

## How to play

| Key | Action |
| --- | --- |
| `F` | Feed: raises fullness |
| `P` | Play: raises happiness, uses energy |
| `S` | Sleep: raises energy |
| `R` | Reset the pet to a fresh start (asks Y/N first) |
| `Q` | Save and quit (asks Y/N first) |

- Your pet has three stats, **fullness**, **energy** and **happiness**, from 0 to 100. They slowly go down over time.
- The picture and status line change with the pet's mood (happy, hungry, tired, sad, eating, playing, sleeping...).
- Doing the same action many times in a row helps less each time, so mix it up.
- Sometimes the pet gets **sick** (energy drops) or throws a **tantrum** (happiness drops). Play or feed it to help it recover.
- The pet is saved when you quit. While the game is closed it ages a little, but only up to a limit, so a long break won't empty its stats.
