; =============================================================================
; main.asm - real-time game loop (Week 2)
; Uses render.asm (build_frame / frame_buf), state.asm, events.asm, io.asm.
; =============================================================================
%include "asm_io.inc"
%include "pet.inc"

%define TICK_MS        9999         ; stat decay + event roll interval
%define REDRAW_MS      500          ; redraw 4x per second
%define MSG_SHOW_MS    8000         ; how long an event message stays up
%define IO_KEY_EOF     -1
%define IO_KEY_TIMEOUT -2

extern pet, state_init, state_feed, state_play, state_sleep, state_tick
extern state_clear_activity
extern build_frame, frame_buf
extern rng_seed, events_tick, event_message
extern io_init, io_shutdown, io_wait_key, io_time_ms
extern save_load, save_write, save_default_name
extern _fflush
extern _GetConsoleOutputCP@0, _SetConsoleOutputCP@4

segment .data
ansi_init   db 27, "[2J", 27, "[H", 27, "[?25l", 0    ; clear, home, hide cursor
ansi_exit   db 27, "[0m", 27, "[?25h", 10, 0          ; reset, show cursor
tail_seq    db 27, "[K", 27, "[J", 0                  ; erase rest of line + below

segment .bss
out_buf     resb 8192               ; frame_buf copy with erase-to-end-of-line added
last_tick   resd 1
msg_ptr     resd 1
msg_time    resd 1
old_cp      resd 1

segment .text
global asm_main

; copy_str: append the 0-terminated string at esi to edi (edi moves on)
copy_str:
.l: mov al, [esi]
    test al, al
    jz .e
    mov [edi], al
    inc esi
    inc edi
    jmp .l
.e: ret

; ---------------------------------------------------------------------------
; draw_frame: build the frame with render.asm, then print it in place.
; render.asm starts frame_buf with ESC[2J (4 bytes) then ESC[H. Skipping those
; 4 bytes gives a redraw without clearing (no flicker). ESC[K is added before
; every newline so shorter lines do not leave old characters behind.
; ---------------------------------------------------------------------------
draw_frame:
    pusha
    call build_frame

    mov esi, frame_buf + 4          ; skip the ESC[2J clear
    mov edi, out_buf
.copy:
    mov al, [esi]
    inc esi
    test al, al
    jz .msg
    cmp al, 10
    jne .put
    mov byte [edi], 27              ; ESC[K before each newline
    mov byte [edi + 1], '['
    mov byte [edi + 2], 'K'
    add edi, 3
    mov al, 10
.put:
    mov [edi], al
    inc edi
    jmp .copy

.msg:
    mov esi, [msg_ptr]              ; event message under the controls line
    test esi, esi
    jz .tail
    call copy_str
.tail:
    mov esi, tail_seq
    call copy_str
    mov byte [edi], 0

    mov eax, out_buf
    call print_string
    push 0
    call _fflush                    ; make the frame appear now
    add esp, 4
    popa
    ret

; ---------------------------------------------------------------------------
asm_main:
    enter 0, 0
    pusha

    call _GetConsoleOutputCP@0      ; remember the code page, switch to UTF-8
    mov [old_cp], eax               ; (sprites contain UTF-8 characters)
    push 65001
    call _SetConsoleOutputCP@4

    call state_init
    push save_default_name          ; load the saved pet (if any) and age it
    call save_load                  ; no save yet -> keeps the state_init stats
    add esp, 4
    call rng_seed
    call io_init
    mov eax, ansi_init
    call print_string
    call io_time_ms
    mov [last_tick], eax
    mov dword [msg_ptr], 0

.loop:
    call draw_frame
    call state_clear_activity       ; each action's sprite shows for one redraw

    push REDRAW_MS
    call io_wait_key                ; waits up to REDRAW_MS for a key
    add esp, 4

    cmp eax, IO_KEY_EOF
    je .quit
    cmp eax, IO_KEY_TIMEOUT
    je .timers

    or al, 0x20                     ; accept upper-case keys too
    cmp al, KEY_QUIT
    je .quit
    cmp al, KEY_FEED
    je .feed
    cmp al, KEY_PLAY
    je .play
    cmp al, KEY_SLEEP
    je .sleep
    jmp .timers

.feed:
    call state_feed
    jmp .timers
.play:
    call state_play
    jmp .timers
.sleep:
    call state_sleep

.timers:
    call io_time_ms
    mov ebx, eax                    ; EBX = now
    sub eax, [last_tick]
    cmp eax, TICK_MS
    jb .expire
    mov [last_tick], ebx
    call state_tick                 ; decay
    call events_tick                ; maybe sickness / tantrum
    test eax, eax
    jz .expire
    push eax
    call event_message
    add esp, 4
    mov [msg_ptr], eax
    mov [msg_time], ebx

.expire:
    cmp dword [msg_ptr], 0
    je .loop
    mov eax, ebx
    sub eax, [msg_time]
    cmp eax, MSG_SHOW_MS
    jb .loop
    mov dword [msg_ptr], 0          ; message has been up long enough
    jmp .loop

.quit:
    push save_default_name          ; save the pet and the time before exiting
    call save_write
    add esp, 4
    mov eax, ansi_exit
    call print_string
    call io_shutdown
    push dword [old_cp]
    call _SetConsoleOutputCP@4      ; put the code page back
    popa
    mov eax, 0
    leave
    ret