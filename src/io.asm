; =============================================================================
; io.asm - Windows console module: setup, key input, timed wait, clocks
; =============================================================================
;
; Calls the Windows API directly (functions listed in winapi.inc) and does four jobs: 
; set up the console, read a key without waiting for Enter, wait for a key with a time
; limit, and read the system clock. Drawing text stays with [TODO] asm_io
; (print_string); this file never writes to the screen.
;
; Needs 32-bit Windows (nasm -f win32). Call io_init once at startup and
; io_shutdown before the program ends.
;
; Public routines (cdecl, result in EAX, EBX/ESI/EDI/EBP unchanged):
;   int      io_init(void)             console setup; 1 = keyboard is a console, 0 = redirected
;   void     io_shutdown(void)         put the console back the way it was
;   int      io_read_key(void)         wait as long as it takes for one key, no Enter needed
;   int      io_wait_key(unsigned ms)  wait up to ms for one key
;   unsigned io_time_ms(void)          milliseconds since Windows started: for tick intervals
;   unsigned io_wall_time(void)        real date and time, seconds since 1 Jan 1970: for the save file
;
; io_read_key and io_wait_key return the character code (0..255), or
;   IO_KEY_EOF     (-1)  input ended or failed (same value main.asm already checks)
;   IO_KEY_TIMEOUT (-2)  io_wait_key ran out of time (never from io_read_key)

%include "winapi.inc"

%define IO_KEY_EOF      -1
%define IO_KEY_TIMEOUT  -2

%macro CFUNC 1
    global %1
  %ifidn __OUTPUT_FORMAT__, win32
    global _%1
_%1:
  %endif
%1:
%endmacro

segment .bss
h_in:           resd 1              ; keyboard handle (input)
h_out:          resd 1              ; screen handle (output)
in_mode:        resd 1              ; keyboard mode before io_init (saved input settings )
out_mode:       resd 1              ; screen mode before io_init (saved output settings )
is_console:     resd 1              ; 1 if input is a terminal window
out_changed:    resd 1              ; 1 if output settings are changed

segment .text

; int io_init(void)
; Sets up input and output. If input comes from a terminal window (not a
; file), keys work right away without waiting for Enter or showing on screen.
; Ctrl+C still quits, and old keypresses are ignored. Also lets text codes
; clear the screen and move the cursor.

CFUNC io_init
        push    STD_INPUT_HANDLE
        call    _GetStdHandle@4
        mov     [h_in], eax
        push    STD_OUTPUT_HANDLE
        call    _GetStdHandle@4
        mov     [h_out], eax

        mov     dword [is_console], 0
        mov     dword [out_changed], 0

        push    in_mode
        push    dword [h_in]
        call    _GetConsoleMode@8   ; fails if the input is a file or pipe
        test    eax, eax
        jz      .output
        mov     dword [is_console], 1
        mov     eax, [in_mode]
        and     eax, ~(ENABLE_LINE_INPUT | ENABLE_ECHO_INPUT)
        push    eax
        push    dword [h_in]
        call    _SetConsoleMode@8
        push    dword [h_in]
        call    _FlushConsoleInputBuffer@4

.output:
        push    out_mode
        push    dword [h_out]
        call    _GetConsoleMode@8
        test    eax, eax
        jz      .done
        mov     eax, [out_mode]
        or      eax, ENABLE_PROCESSED_OUTPUT | ENABLE_VIRTUAL_TERMINAL_PROCESSING
        push    eax
        push    dword [h_out]
        call    _SetConsoleMode@8
        mov     [out_changed], eax  ; 1 only if it worked
.done:
        mov     eax, [is_console]
        ret

; void io_shutdown(void)
CFUNC io_shutdown
        cmp     dword [is_console], 0
        je      .out
        push    dword [in_mode]
        push    dword [h_in]
        call    _SetConsoleMode@8
.out:
        cmp     dword [out_changed], 0
        je      .done
        push    dword [out_mode]
        push    dword [h_out]
        call    _SetConsoleMode@8
.done:
        xor     eax, eax
        ret

; int io_read_key(void)
CFUNC io_read_key
        push    INFINITE
        call    io_wait_key
        add     esp, 4
        ret

; int io_wait_key(unsigned ms)
; Waiting on the keyboard handle alone is not enough: it is also signalled by
; key releases and other events, and a plain read would then block with no key
; available. So each time it is signalled, one event is read and checked, and
; only a key press with a character counts (arrows, Shift etc. are skipped).
; The time left is worked out again every round with the tick counter, so
; skipped events do not stretch the time limit. If time has run out, one last
; zero-length wait still picks up a key that is already waiting.
; Redirected input (file/pipe, used by tests) cannot be waited on this way: it
; just reads one byte and ms is ignored.
;
; Locals: [ebp-4] start tick, [ebp-8] events read, [ebp-28] INPUT_RECORD
CFUNC io_wait_key
        push    ebp
        mov     ebp, esp
        sub     esp, 28
        push    ebx

        cmp     dword [is_console], 0
        je      .redirected

        call    _GetTickCount@0
        mov     [ebp-4], eax        ; start time

.loop:
        mov     ebx, [ebp+8]        ; ms limit
        cmp     ebx, INFINITE
        je      .wait               ; no limit: wait with INFINITE
        call    _GetTickCount@0
        sub     eax, [ebp-4]        ; elapsed (unsigned, safe when the counter wraps)
        sub     ebx, eax            ; time left
        jae     .wait
        xor     ebx, ebx            ; time is up: check once without waiting
.wait:
        push    ebx
        push    dword [h_in]
        call    _WaitForSingleObject@8
        cmp     eax, WAIT_OBJECT_0
        je      .read
        cmp     eax, WAIT_TIMEOUT
        mov     eax, IO_KEY_TIMEOUT
        je      .done
        mov     eax, IO_KEY_EOF     ; wait failed
        jmp     .done

.read:
        lea     eax, [ebp-8]
        push    eax                 ; events read
        push    1                   ; read one event
        lea     eax, [ebp-28]
        push    eax                 ; INPUT_RECORD
        push    dword [h_in]
        call    _ReadConsoleInputA@16
        test    eax, eax
        jz      .eof
        cmp     word [ebp-28+IR_EVENT_TYPE], KEY_EVENT
        jne     .loop               ; mouse, focus, resize...
        cmp     dword [ebp-28+IR_KEY_DOWN], 0
        je      .loop               ; key release
        movzx   eax, byte [ebp-28+IR_ASCII_CHAR]
        test    eax, eax
        jz      .loop               ; key with no character
        jmp     .done

.redirected:
        lea     eax, [ebp-8]
        push    0                   ; no OVERLAPPED
        push    eax                 ; bytes read
        push    1
        lea     eax, [ebp-28]
        push    eax                 ; one byte goes here
        push    dword [h_in]
        call    _ReadFile@20
        test    eax, eax
        jz      .eof
        cmp     dword [ebp-8], 0
        je      .eof                ; 0 bytes = end of input
        movzx   eax, byte [ebp-28]
        jmp     .done
.eof:
        mov     eax, IO_KEY_EOF
.done:
        pop     ebx
        leave
        ret

; unsigned io_time_ms(void)
; Milliseconds since Windows started (GetTickCount). Steps about every 15 ms
; and wraps after 49.7 days, and starts again from 0 after a restart. Use it
; for the tick interval and the once-a-second redraw, measuring time as
; unsigned (later - earlier). Do NOT save it in the save file: use io_wall_time.
CFUNC io_time_ms
        call    _GetTickCount@0
        ret

; unsigned io_wall_time(void)
; The real clock: whole seconds since 1 Jan 1970. This is the timestamp for
; the save file, and it still makes sense after the game was closed and the PC
; restarted, so (now - saved) is how long the pet was left alone.
; Windows gives 64-bit steps of 100 ns since 1601. Take away the steps up to
; 1970 and divide by 10,000,000. The 64-bit divide cannot overflow: the result
; is below 2^32 until the year 2106. A clock set before 1970 gives 0.
CFUNC io_wall_time
        sub     esp, 8              ; room for the 64-bit FILETIME
        push    esp                 ; its address (value of ESP before this push)
        call    _GetSystemTimeAsFileTime@4
        mov     eax, [esp]          ; low half
        mov     edx, [esp+4]        ; high half
        add     esp, 8
        sub     eax, FILETIME_UNIX_LO
        sbb     edx, FILETIME_UNIX_HI
        jc      .before_1970
        mov     ecx, FILETIME_PER_SEC
        div     ecx                 ; EDX:EAX / 10,000,000 -> EAX seconds
        ret
.before_1970:
        xor     eax, eax
        ret
        