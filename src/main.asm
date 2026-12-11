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
%define CONFIRM_NONE   0            ; values of the "confirming" flag
%define CONFIRM_RESET  1            ; reset prompt is showing
%define CONFIRM_QUIT   2            ; quit prompt is showing

extern pet, state_init, state_feed, state_play, state_sleep, state_tick
extern state_clear_activity
extern build_frame, frame_buf
extern rng_seed, events_tick, event_message
extern io_init, io_shutdown, io_wait_key, io_time_ms
extern save_load, save_write, save_default_name
extern _fflush
extern _GetConsoleOutputCP@0, _SetConsoleOutputCP@4
extern render_message
extern render_controls

segment .data
ansi_init           db 27, "[2J", 27, "[H", 27, "[?25l", 0    ; clear, home, hide cursor
ansi_exit           db 27, "[0m", 27, "[?25h", 10, 0          ; reset, show cursor
tail_seq            db 27, "[K", 27, "[J", 0                  ; erase rest of line + below
confirm_reset_txt db "Reset your pet? All progress is lost.", 0
confirm_quit_txt  db "Quit the game? Your pet will be saved.", 0
confirm_keys_txt  db "    [Y] Yes   [N] No", 0
reset_txt           db "Your pet has been reset to a fresh start.", 0

segment .bss
out_buf     resb 8192               ; frame_buf copy with erase-to-end-of-line added
last_tick   resd 1
msg_time    resd 1
old_cp      resd 1
confirming  resd 1                  ; CONFIRM_NONE / CONFIRM_RESET / CONFIRM_QUIT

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
    push dword [render_message]       ; remember the real event message
    mov  eax, [confirming]
    cmp  eax, CONFIRM_NONE
    je   .build                       ; no prompt open: keep the event message
    mov  ecx, confirm_reset_txt
    cmp  eax, CONFIRM_RESET
    je   .use_prompt                  ; fixed
    mov  ecx, confirm_quit_txt
.use_prompt:
    mov  [render_message], ecx                      ; the prompt replaces the message for this frame
    mov  dword [render_controls], confirm_keys_txt  ; Y/N keys replace controls
.build:
    call build_frame
    pop  dword [render_message]       ; restore the real event message
    mov  dword [render_controls], 0   ; back to normal controls for next time
    mov  esi, frame_buf + 4           ; skip the ESC[2J clear
    mov  edi, out_buf
.copy:
    mov al, [esi]
    inc esi
    test al, al
    jz .tail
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
    mov dword [render_message], 0
    mov dword [confirming], CONFIRM_NONE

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

    cmp dword [confirming], CONFIRM_NONE ; a prompt is open? then this key answers it
    jne .confirm_key

    or al, 0x20                     ; accept upper-case keys too
    cmp al, KEY_QUIT
    je .ask_quit
    cmp al, KEY_FEED
    je .feed
    cmp al, KEY_PLAY
    je .play
    cmp al, KEY_SLEEP
    je .sleep
    cmp al, KEY_RESET
    je .ask_reset
    jmp .timers

.ask_reset:
    mov dword [confirming], CONFIRM_RESET   ; next Y/N answers the prompt
    jmp .timers

.ask_quit:
    mov dword [confirming], CONFIRM_QUIT
    jmp .timers

.confirm_key:
    or al, 0x20                     ; accept Y/N in either case
    cmp al, 'n'
    je .cancel_prompt
    cmp al, 'y'
    jne .timers                     ; any other key is ignored, prompt stays open
    cmp dword [confirming], CONFIRM_QUIT
    je .quit                        ; Y on the quit prompt: leave the game
    mov dword [confirming], CONFIRM_NONE    ; Y on the reset prompt: close it and reset
    call state_init                 ; stats back to start, streaks and tick count cleared
    call io_time_ms
    mov [last_tick], eax            ; restart the decay timer
    mov [msg_time], eax
    mov dword [render_message], reset_txt  ; show a confirmation message
    push save_default_name          ; overwrite the save right away
    call save_write
    add esp, 4
    jmp .timers

.cancel_prompt:
    mov dword [confirming], CONFIRM_NONE    ; N: close the prompt, nothing changes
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
    mov [render_message], eax
    mov [msg_time], ebx

.expire:
    cmp dword [render_message], 0
    je .loop
    mov eax, ebx
    sub eax, [msg_time]
    cmp eax, MSG_SHOW_MS
    jb .loop
    mov dword [render_message], 0          ; message has been up long enough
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