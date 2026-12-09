# =============================================================================
# Makefile - tama-na-gotchi (32-bit NASM + MinGW, Windows)
#
#   make          build tama.exe
#   make run      build and play
#   make test     build the test program and run tests/run_tests.sh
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
LDFLAGS   := -m32

# Debug build: make DEBUG=1
ifdef DEBUG
NASMFLAGS += -g
CFLAGS    += -g
endif

SRC_DIR   := src
TEST_DIR  := tests
BUILD_DIR := build

TARGET      := tama.exe
TEST_TARGET := $(BUILD_DIR)/test_game.exe

# --- Game modules (main.asm is kept separate so tests can swap it out) -------
MODULES := state render sprites fmt io events save asm_io
MAIN    := main

MODULE_OBJS := $(addprefix $(BUILD_DIR)/,$(addsuffix .o,$(MODULES)))
MAIN_OBJ    := $(BUILD_DIR)/$(MAIN).o
DRIVER_OBJ  := $(BUILD_DIR)/driver.o

# Every assembly file depends on the shared include files
INCLUDES := $(wildcard include/*.inc)

.PHONY: all run test clean dirs

all: $(TARGET)

# --- Link the game -----------------------------------------------------------
$(TARGET): $(DRIVER_OBJ) $(MAIN_OBJ) $(MODULE_OBJS)
	$(CC) $(LDFLAGS) -o $@ $^

# --- Link the test program (test_game.asm replaces main.asm) -----------------
$(TEST_TARGET): $(DRIVER_OBJ) $(BUILD_DIR)/test_game.o $(MODULE_OBJS)
	$(CC) $(LDFLAGS) -o $@ $^

# --- Compile rules -----------------------------------------------------------
$(BUILD_DIR)/%.o: $(SRC_DIR)/%.asm $(INCLUDES) | dirs
	$(NASM) $(NASMFLAGS) -o $@ $<

$(BUILD_DIR)/asm_io.o: $(ASMIO_SRC) $(INCLUDES) | dirs
	$(NASM) $(NASMFLAGS) -o $@ $<

$(BUILD_DIR)/test_game.o: $(TEST_DIR)/test_game.asm $(INCLUDES) | dirs
	$(NASM) $(NASMFLAGS) -o $@ $<

$(BUILD_DIR)/driver.o: $(DRIVER_SRC) | dirs
	$(CC) $(CFLAGS) -c -o $@ $<

dirs:
	@mkdir -p $(BUILD_DIR)

# --- Convenience targets -----------------------------------------------------
run: $(TARGET)
	./$(TARGET)

test: $(TEST_TARGET)
	@bash $(TEST_DIR)/run_tests.sh $(TEST_TARGET)

clean:
	rm -rf $(BUILD_DIR) $(TARGET)