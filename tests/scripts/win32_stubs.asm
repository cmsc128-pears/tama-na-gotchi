; 
; win32_stubs.asm - a pretend Windows, so io.asm can be tested on Linux (elf32)
; 
; Defines the Windows functions io.asm calls (stdcall: "ret N" cleans the
; arguments) and lets the test script control what they return. Not used on
; Windows, where the real functions are linked instead.
;
;   stub_tick, stub_is_console, stub_ft_lo/hi, stub_byte, stub_nread  - set by the test
;   stub_ev[8][20], stub_ev_count   - queue of INPUT_RECORDs the "keyboard" delivers
;   stub_read_cost                  - milliseconds the fake clock moves per event read
;   stub_last_wait, stub_wait_calls, stub_set_*, stub_flush_n  - what io.asm asked for
; A wait with nothing in the queue "times out" and moves the fake clock forward
; by the time it was asked to wait.

%define WAIT_TIMEOUT 0x102

segment .bss
global stub_tick, stub_is_console, stub_ft_lo, stub_ft_hi, stub_byte, stub_nread
global stub_read_cost, stub_last_wait, stub_wait_calls
global stub_ev, stub_ev_count, stub_ev_idx
global stub_set_n, stub_set_handle, stub_set_mode, stub_flush_n
stub_tick:        resd 1
stub_is_console:  resd 1
stub_ft_lo:       resd 1
stub_ft_hi:       resd 1
stub_byte:        resd 1
stub_nread:       resd 1
stub_read_cost:   resd 1
stub_last_wait:   resd 1
stub_wait_calls:  resd 1
stub_ev:          resb 20*8
stub_ev_count:    resd 1
stub_ev_idx:      resd 1
stub_set_n:       resd 1
stub_set_handle:  resd 8
stub_set_mode:    resd 8
stub_flush_n:     resd 1

segment .text

global _GetStdHandle@4
_GetStdHandle@4:                    ; handle = 0x2000 + which  (-10 -> 0x1FF6, -11 -> 0x1FF5)
        mov     eax, [esp+4]
        add     eax, 0x2000
        ret     4

global _GetConsoleMode@8
_GetConsoleMode@8:                  ; works only if stub_is_console; mode is 3
        xor     eax, eax
        cmp     dword [stub_is_console], 0
        je      .no
        mov     edx, [esp+8]
        mov     dword [edx], 3
        mov     eax, 1
.no:    ret     8

global _SetConsoleMode@8
_SetConsoleMode@8:                  ; records handle and mode
        mov     ecx, [stub_set_n]
        mov     eax, [esp+4]
        mov     [stub_set_handle+ecx*4], eax
        mov     eax, [esp+8]
        mov     [stub_set_mode+ecx*4], eax
        inc     dword [stub_set_n]
        mov     eax, 1
        ret     8

global _FlushConsoleInputBuffer@4
_FlushConsoleInputBuffer@4:
        inc     dword [stub_flush_n]
        mov     eax, 1
        ret     4

global _WaitForSingleObject@8
_WaitForSingleObject@8:
        mov     eax, [esp+8]        ; ms
        mov     [stub_last_wait], eax
        inc     dword [stub_wait_calls]
        mov     ecx, [stub_ev_idx]
        cmp     ecx, [stub_ev_count]
        jb      .signalled
        cmp     eax, -1
        je      .done               ; INFINITE: do not move the clock
        add     [stub_tick], eax    ; the wait used up its time
.done:  mov     eax, WAIT_TIMEOUT
        ret     8
.signalled:
        xor     eax, eax            ; WAIT_OBJECT_0
        ret     8

global _ReadConsoleInputA@16
_ReadConsoleInputA@16:              ; hands over the next queued INPUT_RECORD
        mov     ecx, [stub_ev_idx]
        imul    ecx, ecx, 20
        lea     edx, [stub_ev+ecx]
        mov     eax, [esp+8]
        mov     ecx, [edx]
        mov     [eax], ecx
        mov     ecx, [edx+4]
        mov     [eax+4], ecx
        mov     ecx, [edx+8]
        mov     [eax+8], ecx
        mov     ecx, [edx+12]
        mov     [eax+12], ecx
        mov     ecx, [edx+16]
        mov     [eax+16], ecx
        inc     dword [stub_ev_idx]
        mov     edx, [esp+16]
        mov     dword [edx], 1
        mov     ecx, [stub_read_cost]
        add     [stub_tick], ecx
        mov     eax, 1
        ret     16

global _ReadFile@20
_ReadFile@20:                       ; redirected input: one byte, or none at the end
        mov     edx, [esp+8]
        mov     eax, [stub_byte]
        mov     [edx], al
        mov     edx, [esp+16]
        mov     eax, [stub_nread]
        mov     [edx], eax
        mov     eax, 1
        ret     20

global _GetTickCount@0
_GetTickCount@0:
        mov     eax, [stub_tick]
        ret

global _GetSystemTimeAsFileTime@4
_GetSystemTimeAsFileTime@4:
        mov     edx, [esp+4]
        mov     eax, [stub_ft_lo]
        mov     [edx], eax
        mov     eax, [stub_ft_hi]
        mov     [edx+4], eax
        ret     4