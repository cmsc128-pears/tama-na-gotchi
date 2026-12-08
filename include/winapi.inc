; =============================================================================
; winapi.inc - Win32 imports and constants used by io.asm (32-bit, nasm -f win32)
; =============================================================================
;
; The Win32 functions use the stdcall convention: arguments are pushed right to
; left and the function removes them from the stack itself (do NOT add esp
; afterwards). They keep EBX, ESI, EDI and EBP and may change EAX, ECX, EDX,
; the same registers our own cdecl routines are allowed to change.
; Names are decorated _Name@N, where N is the bytes of arguments.
; They come from kernel32 (libkernel32.a when linking with MinGW gcc).

%ifndef WINAPI_INC
%define WINAPI_INC

extern _GetStdHandle@4              ; HANDLE GetStdHandle(DWORD which)
extern _GetConsoleMode@8            ; BOOL GetConsoleMode(HANDLE, LPDWORD mode)
extern _SetConsoleMode@8            ; BOOL SetConsoleMode(HANDLE, DWORD mode)
extern _FlushConsoleInputBuffer@4   ; BOOL FlushConsoleInputBuffer(HANDLE)
extern _WaitForSingleObject@8       ; DWORD WaitForSingleObject(HANDLE, DWORD ms)
extern _ReadConsoleInputA@16        ; BOOL ReadConsoleInputA(HANDLE, PINPUT_RECORD, DWORD count, LPDWORD read)
extern _ReadFile@20                 ; BOOL ReadFile(HANDLE, LPVOID, DWORD bytes, LPDWORD read, LPOVERLAPPED)
extern _GetSystemTimeAsFileTime@4   ; void GetSystemTimeAsFileTime(LPFILETIME out)  (stores 8 bytes)
extern _GetTickCount@0              ; DWORD GetTickCount(void)

; GetStdHandle
%define STD_INPUT_HANDLE    -10
%define STD_OUTPUT_HANDLE   -11

; FILETIME = 100-nanosecond steps since 1 Jan 1601 (64 bits, low half first).
; The Unix epoch (1 Jan 1970) is 116444736000000000 steps later = 0x019DB1DE_D53E8000.
%define FILETIME_UNIX_LO    0xD53E8000
%define FILETIME_UNIX_HI    0x019DB1DE
%define FILETIME_PER_SEC    10000000

; Console input mode flags (SetConsoleMode on the input handle)
%define ENABLE_PROCESSED_INPUT  0x0001  ; Ctrl+C still stops the program
%define ENABLE_LINE_INPUT       0x0002  ; wait for Enter before giving input
%define ENABLE_ECHO_INPUT       0x0004  ; show typed keys

; Console output mode flags (SetConsoleMode on the output handle)
%define ENABLE_PROCESSED_OUTPUT             0x0001
%define ENABLE_VIRTUAL_TERMINAL_PROCESSING  0x0004  ; understand ANSI escape codes

; WaitForSingleObject
%define INFINITE            0xFFFFFFFF
%define WAIT_OBJECT_0       0
%define WAIT_TIMEOUT        0x102

; INPUT_RECORD from ReadConsoleInputA (20 bytes) - only the key event part
%define INPUT_RECORD_SIZE   20
%define IR_EVENT_TYPE       0       ; WORD:  KEY_EVENT (1) for a keyboard event
%define IR_KEY_DOWN         4       ; DWORD: nonzero = pressed, 0 = released
%define IR_ASCII_CHAR       14      ; BYTE:  the character, 0 for keys like arrows
%define KEY_EVENT           1

%endif
