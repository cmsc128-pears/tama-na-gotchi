#!/bin/sh
# Builds each test, runs it, and compares its output with tests/expected/<name>.expected.
# Needs nasm and a 32-bit gcc. Run from the project root:  sh tests/scripts/run_tests.sh
#   Linux:           test_fmt, test_game, and test_io_logic (io.asm against the pretend Windows in win32_stubs.asm)
#   Windows (MinGW): test_fmt, test_game, and test_io (io.asm against the real Windows functions)
set -u
cd "$(dirname "$0")/../.." || exit 1
out=$(mktemp -d); fails=0

check() {   # check <command that prints the test output>   (uses $name)
    # Line endings (CRLF) and a missing final newline are ignored in the comparison.
    tr -d '\r' < "tests/expected/$name.expected" | sed -e '$a\' > "$out/expected.txt"
    "$@" > "$out/raw.txt" 2>&1; status=$?
    tr -d '\r' < "$out/raw.txt" | sed -e '$a\' > "$out/actual.txt"
    if [ $status -eq 0 ] && diff -u "$out/expected.txt" "$out/actual.txt"; then
        echo "PASS  $name"
    else
        echo "FAIL  $name (exit code $status)"; fails=$((fails + 1))
    fi
}

if [ "$(uname -s | cut -c1-5)" = "Linux" ]; then
    nasm -f elf32 -Iinclude/ src/fmt.asm -o "$out/fmt.o" &&
    nasm -f elf32 -Iinclude/ src/io.asm  -o "$out/io.o" &&
    nasm -f elf32 -Iinclude/ src/state.asm -o "$out/state.o" &&
    nasm -f elf32 tests/scripts/win32_stubs.asm -o "$out/stubs.o" &&
    gcc -m32 -fno-pie -no-pie -Itests/scripts tests/scripts/test_fmt.c "$out/fmt.o" -o "$out/test_fmt" 2>/dev/null &&
    gcc -m32 -fno-pie -no-pie -Itests/scripts tests/scripts/test_game.c "$out/state.o" -o "$out/test_game" 2>/dev/null &&
    gcc -m32 -fno-pie -no-pie -Itests/scripts tests/scripts/test_io_logic.c "$out/io.o" "$out/stubs.o" -o "$out/test_io_logic" 2>/dev/null || exit 1
    name=test_fmt;      check "$out/test_fmt"
    name=test_game;     check "$out/test_game"
    name=test_io_logic; check "$out/test_io_logic"
else
    nasm -f win32 -Iinclude/ src/fmt.asm -o "$out/fmt.obj" &&
    nasm -f win32 -Iinclude/ src/io.asm  -o "$out/io.obj" &&
    nasm -f win32 --prefix _ -Iinclude/ src/state.asm -o "$out/state.obj" &&
    gcc -m32 -Itests/scripts tests/scripts/test_fmt.c "$out/fmt.obj" -o "$out/test_fmt.exe" &&
    gcc -m32 -Itests/scripts tests/scripts/test_game.c "$out/state.obj" -o "$out/test_game.exe" &&
    gcc -m32 -Itests/scripts tests/scripts/test_io.c "$out/io.obj" -o "$out/test_io.exe" || exit 1
    name=test_fmt;   check "$out/test_fmt.exe"
    name=test_game;  check "$out/test_game.exe"
    name=test_io;  check sh -c "printf ab | '$out/test_io.exe'"
fi
rm -rf "$out"
[ "$fails" -eq 0 ] && echo "ALL PASSED" || { echo "$fails FAILED"; exit 1; }