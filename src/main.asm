; =============================================================================
; main.asm - real-time game loop
; Uses render.asm (build_frame / frame_buf), state.asm, events.asm, io.asm.
; HOW THE PROGRAM FLOWS
;
;   START UP
;     1. Console set to UTF-8 (old setting saved so it can be restored)
;     2. state_init   - pet starts at 80 / 80 / 80
;     3. save_load    - a saved pet replaces it and ages for the time away
;     4. rng_seed     - start the random numbers for events
;     5. io_init      - console in game mode (keys work without Enter)
;     6. Clear the screen and hide the cursor
;     7. io_time_ms   - note the start time for the aging timer
;
;   MAIN GAME LOOP (.loop, repeats about 2x a second until the player quits)
;     1. draw_frame           - build the screen and print it
;                               (a Yes/No question replaces the message and
;                               controls while one is open)
;     2. state_clear_activity - eating/playing/sleeping face lasts one redraw
;     3. io_wait_key          - wait up to REDRAW_MS (500 ms) for a key
;           -1 (no more input) -> .quit
;           -2 (no key)        -> .timers
;     4. A key arrived:
;           question open?  yes -> .confirm_key
;                                    n = close the question
;                                    y = quit (.quit) or reset the pet
;                           no  -> key dispatch
;                                    f / p / s = state_feed / play / sleep
;                                    r / q     = open the Reset? / Quit? question
;                                    other     = ignored
;     5. .timers - runs after every key and every timeout
;           10 seconds (TICK_MS) passed?
;             yes -> state_tick   (stats drop)
;                    events_tick  (maybe sickness or a tantrum)
;                    event_message (turn the event into text to show)
;     6. .expire - an event message disappears after MSG_SHOW_MS (8 s)
;     7. Go back to 1
;
;   QUIT (.quit, the only exit)
;     save_write -> colours off + cursor back -> io_shutdown ->
;     restore the character set -> return to driver.c
;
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
confirm_keys_txt  db "            [Y] Yes   [N] No", 0
reset_txt           db "Your pet has been reset to a fresh start.", 0

segment .bss
out_buf     resb 8192               ; frame_buf copy with erase-to-end-of-line added
last_tick   resd 1
msg_time    resd 1
old_cp      resd 1
confirming  resd 1                  ; CONFIRM_NONE / CONFIRM_RESET / CONFIRM_QUIT

segment .text
global asm_main

; copy_str: copies a piece of the text
copy_str:
.l: 
    mov al, [esi]       ; esi is pointer to where the text is, its in al, reads
    test al, al         ; check if the letter is zero
    jz .e               ; jump to .e if zero meaning end of text
    mov [edi], al       ; write the letter to edi
    inc esi             ; move to the next read position
    inc edi             ; move to the next write position
    jmp .l              ; loop till the end
.e:  
    ret                 ; finish loop

; ---------------------------------------------------------------------------
; draw_frame: build the frame with render.asm, then print it in place.
; ---------------------------------------------------------------------------
draw_frame:
    pusha                             ; push the registers
    push dword [render_message]       ; save the current event message (or 0) on the pile
    mov  eax, [confirming]            ; read which question is open: 0, 1 or 2
    cmp  eax, CONFIRM_NONE            ; is it 0 (no question)?
    je   .build                       ; yes -> skip the swap, draw the normal screen
    mov  ecx, confirm_reset_txt       ; a question is open: assume it's the reset question
    cmp  eax, CONFIRM_RESET           ; is it really the reset one?
    je   .use_prompt                  ; yes -> keep that text
    mov  ecx, confirm_quit_txt        ; no -> it's the quit question, use that text
.use_prompt:
    mov  [render_message], ecx        ; put the question where the message normally goes
    mov  dword [render_controls], confirm_keys_txt  ; put "[Y] Yes [N] No" where the controls go
.build:
    call build_frame                  ; draw the screen using those slots
    pop  dword [render_message]       ; take the saved event message back off the pile
    mov  dword [render_controls], 0   ; 0 = go back to the normal controls line next time
    mov  esi, frame_buf + 4           ; skip the ESC[2J clear, reads the screen at the start
    mov  edi, out_buf                 ; sets the write position at the start
.copy:
    mov al, [esi]                   ; reads the next letter of the screen text
    inc esi                         ; move to the next position
    test al, al                     ; if the letter is 0 
    jz .tail                        ; screen text is finish, jump to tail
    cmp al, 10                      ; this checks whether the current letter is a new line (10)
    jne .put                        ; if not jump to .put
    mov byte [edi], 27              ; this writes the escape character
    mov byte [edi + 1], '['         ; writes [
    mov byte [edi + 2], 'K'         ; write K, together they write ESC[K which is the escape instruction
    add edi, 3                      ; move the write position past those 3 characters
    mov al, 10                      ; put the newline charcater back in al
.put:
    mov [edi], al                   ; writes the letter into edi
    inc edi                         ; move the write position forward
    jmp .copy                       ; goes back for the next letter
    
.tail:
    mov esi, tail_seq               ; erase rest of line and everything to clear any leftover text
    call copy_str                   ; 
    mov byte [edi], 0               ; write 0 so printer knows where the text ends

    mov eax, out_buf                ; where the finished text is
    call print_string               ; prints on the screen
    push 0                          ;forces the text to appear
    call _fflush                    ; make the frame appear now
    add esp, 4                      ; clear the 0
    popa                            ; pop registers
    ret                             ; go back to the caller

;  this is where the game really starts
; ---------------------------------------------------------------------------
asm_main:
    enter 0, 0
    pusha

    call _GetConsoleOutputCP@0      ; asks windows which character set the console uses
    mov [old_cp], eax               ; store the answer so it can be restored
    push 65001                      ; switches the console to UTF-8
    call _SetConsoleOutputCP@4      ; this is for the flowers and bar blocks

    call state_init                 ; percie: gives the pet the starting stat
    push save_default_name          ; give the save files name
    call save_load                  ; eyd: no save yet -> keeps the state_init stats otherwise it saves
    add esp, 4                      ; goes back
    call rng_seed                   ; eyd: random number generator for the events
    call io_init                    ; sam: call sam's io , which console in game
    mov eax, ansi_init              ; hide cursor codes
    call print_string               ; main: print string
    call io_time_ms                 ; sam: reads the clock
    mov [last_tick], eax            ; stores it as the pet last aged just now
    mov dword [render_message], 0   ; start with no message
    mov dword [confirming], CONFIRM_NONE    ; start with no question

.loop:
    call draw_frame                 ; yona: draws the screen
    call state_clear_activity       ; percie: sets the pets current action to nothing

    push REDRAW_MS                  ; the redraw 
    call io_wait_key                ; waits up to REDRAW_MS for a key
    add esp, 4                      ; clears

    cmp eax, IO_KEY_EOF             ; gets the value of io_key_eof
    je .quit                        ; -1 leave the game, jump to quit
    cmp eax, IO_KEY_TIMEOUT         ; gets the value of timeout
    je .timers                      ; if the answer is -2 jump to timers

    cmp dword [confirming], CONFIRM_NONE ; a prompt is open? then this key answers it
    jne .confirm_key                ; jump to confirm key

    or al, 0x20                     ; turns uppercases to lowercase
    cmp al, KEY_QUIT                ; Q, check the key that the user clickeds
    je .ask_quit
    cmp al, KEY_FEED                ; F
    je .feed
    cmp al, KEY_PLAY                ; P
    je .play
    cmp al, KEY_SLEEP               ; S
    je .sleep
    cmp al, KEY_RESET               ; R
    je .ask_reset
    jmp .timers                     ; ignore the key none matched

.ask_reset:
    mov dword [confirming], CONFIRM_RESET   ; user answers the prompt for reset
    jmp .timers                             ; jump to timers

.ask_quit:
    mov dword [confirming], CONFIRM_QUIT    ; user answers the prompt for quit
    jmp .timers

.confirm_key:
    or al, 0x20                     ; accepts either lower case or uppercase
    cmp al, 'n'                     ; if user entered n
    je .cancel_prompt               ; cancel the prompt, continue the game
    cmp al, 'y'                     ; if y 
    jne .timers                     ; any other key is ignored, if not y prompt stays open
    cmp dword [confirming], CONFIRM_QUIT  ; if it was y
    je .quit                        ;  leave the game
    mov dword [confirming], CONFIRM_NONE   ; Y on the reset prompt: close it and reset
    call state_init                 ; percie: stats back to start, streaks and tick count cleared
    call io_time_ms                 ; sam: restarts aging tier
    mov [last_tick], eax            ; restart the decay timer
    mov [msg_time], eax             ; shows that the pet has been reset
    mov dword [render_message], reset_txt  ; show a confirmation message
    push save_default_name          ; overwrite the save right away
    call save_write                 ; eyd: saves the new pet
    add esp, 4
    jmp .timers                     ; carry on

.cancel_prompt:
    mov dword [confirming], CONFIRM_NONE    ; N: close the prompt, nothing changes
    jmp .timers

; from the key commands above
.feed:
    call state_feed               
    jmp .timers
.play:
    call state_play
    jmp .timers
.sleep:
    call state_sleep

.timers:
    call io_time_ms                 ; sam: reads the clock
    mov ebx, eax                    ; copy of "now" in ex
    sub eax, [last_tick]            ; how long it has been
    cmp eax, TICK_MS                ; compare to the tick time
    jb .expire                      ; if below jump to expire
    mov [last_tick], ebx            ; the pet just aged
    call state_tick                 ; percie: lowers the stats
    call events_tick                ; eyd: maybe sickness / tantrum
    test eax, eax                   ; skip if the answer is 0
    jz .expire                      ; 0 means nothing happened nothing to show
    push eax                        
    call event_message              ; turns the event number to its message text
    add esp, 4  
    mov [render_message], eax       ; store message
    mov [msg_time], ebx             ; when it appeared

.expire:
    cmp dword [render_message], 0   ; if thers no message
    je .loop                        ; jump to loop
    mov eax, ebx                    ; gets how long the message has been    
    sub eax, [msg_time]             ; subtracts
    cmp eax, MSG_SHOW_MS            ; under 8 seconds 
    jb .loop                        ; continue the loop
    mov dword [render_message], 0   ; message has been up long enough
    jmp .loop                       ; jump to loop

.quit:
    push save_default_name          ; save the pet and the time before exiting
    call save_write                 ; eyd: saves the file
    add esp, 4
    mov eax, ansi_exit              ; turns off the colors and the hid cursor
    call print_string               ; prints a new line
    call io_shutdown                ; sam: puts console to normal mode
    push dword [old_cp]             ; puts the original chracter set back
    call _SetConsoleOutputCP@4      ; put the code page back
    popa
    mov eax, 0                      ; finished with no  problems
    leave
    ret