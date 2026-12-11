# =============================================================================
# Makefile - tama-na-gotchi (32-bit NASM + MinGW, Windows)
#
#   make          build tama.exe
#   make run      build and play
#   make check    build and run all tests (tests/scripts/run_tests.sh)
#   make test     same as make check
#   make clean    remove all build output
#
# Run from Git Bash or MSYS2 with mingw-w64-i686-toolchain and nasm on PATH.
# =============================================================================

NASM     := nasm
CC       := gcc

# -f win32 : 32-bit Windows COFF objects (matches the i686 MinGW toolchain)
# -I       : search paths for %include; the trailing slash is required by NASM
# -d COFF_TYPE : used by the course asm_io.asm for Windows objects
#               (remove it if your copy of asm_io.asm does not use it)
NASMFLAGS := -f win32 -d COFF_TYPE -I include/ -I src/ -I ./
CFLAGS    := -m32 -O0 -Wall -Iinclude -Isrc -I.

# The course starter files (driver.c, asm_io.asm) may sit in src/ or in the
# repo root; use whichever exists.
DRIVER_SRC := $(firstword $(wildcard src/driver.c driver.c))
ASMIO_SRC  := $(firstword $(wildcard src/asm_io.asm asm_io.asm))
ifeq ($(DRIVER_SRC),)
$(error driver.c not found in src/ or the repo root - copy it from the lab starter)
endif
ifeq ($(ASMIO_SRC),)
$(error asm_io.asm not found in src/ or the repo root - copy it from the lab starter)
endif
# -static : put the C runtime parts into tama.exe so it also starts from
#           PowerShell / Windows Terminal, where MinGW's DLLs are not on PATH
LDFLAGS   := -m32 -static

# Debug build: make DEBUG=1
ifdef DEBUG
NASMFLAGS += -g
CFLAGS    += -g
endif

SRC_DIR   := src
TEST_DIR  := tests
BUILD_DIR := build

TARGET      := tama.exe

# --- Game modules (main.asm is kept separate so tests can swap it out) -------
MODULES := state render sprites fmt io events save asm_io
MAIN    := main

MODULE_OBJS := $(addprefix $(BUILD_DIR)/,$(addsuffix .o,$(MODULES)))
MAIN_OBJ    := $(BUILD_DIR)/$(MAIN).o
DRIVER_OBJ  := $(BUILD_DIR)/driver.o

# Every assembly file depends on the shared include files
INCLUDES := $(wildcard include/*.inc)

.PHONY: all run check test clean dirs

all: $(TARGET)

# --- Link the game -----------------------------------------------------------
$(TARGET): $(DRIVER_OBJ) $(MAIN_OBJ) $(MODULE_OBJS)
	$(CC) $(LDFLAGS) -o $@ $^

# --- Compile rules -----------------------------------------------------------
$(BUILD_DIR)/%.o: $(SRC_DIR)/%.asm $(INCLUDES) | dirs
	$(NASM) $(NASMFLAGS) -o $@ $<

$(BUILD_DIR)/asm_io.o: $(ASMIO_SRC) $(INCLUDES) | dirs
	$(NASM) $(NASMFLAGS) -o $@ $<

$(BUILD_DIR)/driver.o: $(DRIVER_SRC) | dirs
	$(CC) $(CFLAGS) -c -o $@ $<

dirs:
	@mkdir -p $(BUILD_DIR)

# --- Convenience targets -----------------------------------------------------
# Git Bash's own window (mintty) is not a real Windows console, so key input
# does not reach the game there. winpty (comes with Git for Windows) fixes that.
run: $(TARGET)
	@if [ "$$TERM_PROGRAM" = "mintty" ] && command -v winpty >/dev/null 2>&1; \
	then winpty ./$(TARGET); else ./$(TARGET); fi

# The tests are C programs (tests/scripts/test_*.c) that call the assembly
# routines; run_tests.sh builds and runs them itself, so check needs no build step.
check:
	@bash $(TEST_DIR)/scripts/run_tests.sh

# make test is kept as another name for make check
test: check

clean:
	rm -rf $(BUILD_DIR) $(TARGET)