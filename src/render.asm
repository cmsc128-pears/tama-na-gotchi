; =============================================================================
; render.asm - decides the pet's mood and builds the screen frame
;   get_mood(fullness, energy, happiness, activity) -> eax = mood ID
;   build_frame -> fills frame_buf with the complete screen text
; main.asm only has to: call build_frame, print frame_buf, then
; call state_clear_activity.
; needs: pet.inc (offsets, MOOD_*, ACTION_*, thresholds), sprites.asm (table)
; =============================================================================

%include "pet.inc"

extern pet                  ; pet state block (defined in state.asm)
extern sprite_table         ; mood ID -> sprite address (in sprites.asm)
extern fmt_uint             ; writes digits plus a 0 byte at buf

global frame_buf            ; main.asm prints this
global build_frame          ; main.asm calls this
global get_mood             ; exported so a test program can call it
global render_message       ; a line main.asm can write to for the event message
global render_controls

segment .bss
frame_buf       resb 4096   ;   whole screen
digits_buf      resb 12     ; scratch space for number -> text (optional)
render_message  resd 1      ; address of message text
render_controls resd 1      ; address of replacement control text

segment .data
; ANSI codes: 27 = ESC.
; start with the clear version for the turn-based prototype
; try home_seq alone later for flicker-free redraws
clear_seq   db 27, "[2J", 27, "[H", 0
home_seq    db 27, "[H", 0
msg_indent          db "   ", 0

; ANSI colors (foreground only, so the ESC[K that main.asm adds is harmless).
col_reset   db 27, "[0m", 0
col_red     db 27, "[91m", 0
col_yellow  db 27, "[93m", 0
col_green   db 27, "[92m", 0
col_pink    db 27, "[95m", 0

title_text  db "╔══════════════════════════════════════╗", 10
            db "║            TAMA-NA-GOTCHI            ║", 10
            db "╚══════════════════════════════════════╝", 10, 10, 0


lbl_full    db "   Fullness [", 0
lbl_en      db "     Energy [", 0
lbl_happy   db "  Happiness [", 0
bar_end     db "]   ", 0
newline     db 10, 0
divider_txt db "  ────────────────────────────────────", 10, 0
ctrl_txt    db "    [", KEY_FEED, "] Feed   [", KEY_PLAY, "] Play   [", KEY_SLEEP, "] Sleep", 10
            db "         [", KEY_QUIT, "] Quit    [", KEY_RESET, "] Reset", 0


; one status message per mood, same index as the mood ID (like sprite_table)
msg_idle        db "   Status: Just chilling.", 10, 0
msg_happy       db "   Status: Over the moon!", 10, 0
msg_hungry      db "   Status: Tumtum hurts.", 10, 0
msg_tired       db "   Status: Eepy.", 10, 0
msg_sleeping    db "   Status: Honk shoo mimimimi ~", 10, 0
msg_eating      db "   Status: Nom noms!", 10, 0
msg_sad         db "   Status: Blossom is sad.", 10, 0
msg_playing     db "   Status: Having so much fun!", 10, 0

status_table:
    dd msg_idle         ; 0 MOOD_IDLE
    dd msg_happy        ; 1 MOOD_HAPPY
    dd msg_hungry       ; 2 MOOD_HUNGRY
    dd msg_tired        ; 3 MOOD_TIRED
    dd msg_sleeping     ; 4 MOOD_SLEEPING
    dd msg_eating       ; 5 MOOD_EATING
    dd msg_sad          ; 6 MOOD_SAD
    dd msg_playing      ; 7 MOOD_PLAYING

segment .text

; =============================================================================
; get_mood  (cdecl)
;   in : [ebp+8]=fullness  [ebp+12]=energy  [ebp+16]=happiness
;        [ebp+20]=activity (an ACTION_* value)
;   out: eax = mood ID.
; priority: 1) activity  2) lowest stat below LOW_THRESHOLD
;           3) all stats >= HIGH_THRESHOLD -> happy   4) otherwise idle
; =============================================================================
get_mood:
    push ebp                    ; save caller's base pointer
    mov ebp, esp                ; set up routine's stack frame

; --- step 1: is the pet doing something right now? ----------------------------
    mov eax, [ebp + 20]         ; eax = activity
    
    cmp eax, ACTION_FEED        ; pet is being fed, so use MOOD_EATING
    je .eating

    cmp eax, ACTION_PLAY        ; pet is playing, so use MOOD_PLAYING
    je .playing
    
    cmp eax, ACTION_SLEEP       ; pet is sleeping, so use MOOD_SLEEPING
    je .sleeping

    jmp .check_stats             ; if not doing an action, decide mood from stats

.eating:
    mov eax, MOOD_EATING        ; store mood in eax
    jmp .done

.playing:
    mov eax, MOOD_PLAYING
    jmp .done

.sleeping:
    mov eax, MOOD_SLEEPING
    jmp .done

; --- step 2: find the lowest stat -----------------------------------------------
.check_stats:
    mov ecx, [ebp + 8]          ; store fullness as current lowest stat
    mov edx, MOOD_HUNGRY        ; mood of current lowest stat

    mov eax, [ebp + 12]         ; energy stat
    cmp eax, ecx                ; check which of the two is lower
    jge .skip_energy            ; if greater or equal, keep what we currently have
    mov ecx, eax                ; else set current lowest stat to energy
    mov edx, MOOD_TIRED         ; mood of current lowest stat

.skip_energy:
    mov eax, [ebp + 16]         ; happiness stat
    cmp eax, ecx                ; check which of the two is lower 
    jge .skip_happiness         ; if greater or equal, keep what we currently have
    mov ecx, eax                ; else set current lowest stat to happiness
    mov edx, MOOD_SAD           ; mood of current lowest stat

; --- step 3: is the lowest stat below threshold? ------------------------------------
.skip_happiness:
    cmp ecx, LOW_THRESHOLD      ; see if current lowest stat needs a status update
    jge .check_high_threshold   ; if greater than or equal LOW_THRESHOLD, check if it's above HIGH_THRESHOLD
    mov eax, edx                ; else set corresponding mood
    jmp .done

; --- step 4: is the lowest stat above threshold? -------------------------------------
.check_high_threshold:
    cmp ecx, HIGH_THRESHOLD     
    jl  .set_idle               ; if lower than HIGH_THRESHOLD, neither bad nor good so maintain idleness
    mov eax, MOOD_HAPPY         ; else set corresponding mood to happy
    jmp .done

.set_idle:
    mov eax, MOOD_IDLE          ; stat is neither bad nor good

.done:
    pop ebp                     ; restore caller's base pointer
    ret

; =============================================================================
; INTERNAL HELPERS (not cdecl): edi is the "write cursor" that moves forward.
; =============================================================================

; append_str: copy the 0-terminated string at esi to edi
; leaves edi at the new end, so next append continues from there
append_str:
.loop:
    mov al, [esi]               ; read one byte of the source string
    cmp al, 0                   ; check if it is the terminator
    je .end                     ; if yes, stop (0 is not copied)
    mov [edi], al               ; write byte to the frame buffer
    inc esi                     ; next source byte
    inc edi                     ; next free slot in the buffer
    jmp .loop

.end:
    ret

; build_bar: write 10 cells, e.g. "▆▆▆       " at edi for value in eax
; (E2 96 86 = U+2586 lower three quarters block), an empty cell is one space.
build_bar:
    mov ecx, 10                 ; ecx = divisor
    xor edx, edx                ; clear edx for div
    div ecx                     ; eax = value/10 = number of filled slots
    mov ecx, eax                ; ecx = number of full cells to write
    mov edx, 10                 ; edx = total slots
    sub edx, ecx                ; edx = number of empty cells to write

; write full cells
.fill:
    cmp ecx, 0                  ; check if there is still a full cell to be written
    jle .empty_part             ; if none, move on
    mov byte [edi],   0xE2      ; U+2586 LOWER THREE QUARTERS BLOCK in UTF-8: E2 96 86
    mov byte [edi+1], 0x96
    mov byte [edi+2], 0x86
    add edi, 3                  ; move writer cursor forward 3 bytes
    dec ecx                     ; one less full cell to be written
    jmp .fill

; write empty cells
.empty_part:
    cmp edx, 0                  ; check if there is still an empty cell to be written
    jle .done                   ; if none, move on
    mov byte [edi], ' '         ; blank cell
    inc edi                     ; move writer cursor forward 1 byte
    dec edx                     ; one less empty cell to be written
    jmp .empty_part

.done:
    ret

; colored_bar: like build_bar, but wrapped in a color chosen from the value in eax
;   below LOW_THRESHOLD = red, below HIGH_THRESHOLD = yellow, else green
;   (same thresholds get_mood uses, so bar and mood always agree)
colored_bar:
    push eax                    ; keep the value (append_str changes al)
    mov  esi, col_red
    cmp  eax, LOW_THRESHOLD
    jl   .pick
    mov  esi, col_yellow
    cmp  eax, HIGH_THRESHOLD
    jl   .pick
    mov  esi, col_green
.pick:
    call append_str             ; write the color code
    pop  eax                    ; value again
    call build_bar              ; the 10-char bar
    mov  esi, col_reset
    call append_str             ; back to normal color
    ret

; =============================================================================
; build_frame: assemble the whole screen in frame_buf. No arguments.
; Saves all registers (pusha/popa) so main.asm's registers are untouched.
; =============================================================================
build_frame:
    pusha                          ; save every register for the caller

    mov  edi, frame_buf            ; edi = write cursor, start of buffer

    mov  esi, clear_seq            ; 1) clear the screen and go to top-left
    call append_str
    mov  esi, title_text            ; 2) title block
    call append_str

    ; 3) pick the mood: push arguments RIGHT-TO-LEFT, then clean up the stack
    mov  eax, [pet + PET_ACTIVITY] ; the LAST argument is pushed first
    push eax
    mov eax, [pet + PET_HAPPINESS]
    push eax
    mov eax, [pet + PET_ENERGY]
    push eax
    mov eax, [pet + PET_FULLNESS]
    push eax

    call get_mood                  ; eax = mood ID
    add  esp, 16                   ; remove the 4 pushed arguments (4 x 4 bytes)
    mov  ebx, eax                  ; ebx = mood ID (safe: popa restores ebx)

    ; 4) sprite: look up the drawer for this mood
    mov  esi, col_pink
    call append_str
    mov  esi, [sprite_table + ebx * 4] ; esi = address of this mood's sprite
    call append_str
    mov  esi, col_reset            ; stop coloring after the sprite
    call append_str
    mov  esi, newline
    call append_str
    mov  esi, newline
    call append_str

    ; 5) three stat rows
    ; -- fullness --------------------
    mov  esi, lbl_full
    call append_str

    mov eax, [pet + PET_FULLNESS]
    call colored_bar

    mov  esi, bar_end
    call append_str

    mov eax, [pet + PET_FULLNESS]       ; stat value
    push edi                            ; argument 2: buf = write cursor
    push eax                            ; argument 1: value
    call fmt_uint                       ; writes digits at edi; eax = how many digits
    add esp, 8                          ; caller cleans up 2 arguments (2 x 4 bytes)
    add edi, eax                        ; move cursor past the digits

    mov esi, newline
    call append_str

    ; -- energy -----------------------
    mov  esi, lbl_en
    call append_str

    mov eax, [pet + PET_ENERGY]
    call colored_bar

    mov  esi, bar_end
    call append_str

    mov eax, [pet + PET_ENERGY]         ; stat value
    push edi                            ; argument 2: buf = write cursor
    push eax                            ; argument 1: value
    call fmt_uint                       ; writes digits at edi; eax = how many digits
    add esp, 8                          ; caller cleans up 2 arguments (2 x 4 bytes)
    add edi, eax                        ; move cursor past the digits

    mov esi, newline
    call append_str

    ; -- happiness --------------------
    mov  esi, lbl_happy
    call append_str

    mov eax, [pet + PET_HAPPINESS]
    call colored_bar

    mov  esi, bar_end
    call append_str

    mov eax, [pet + PET_HAPPINESS]      ; stat value
    push edi                            ; argument 2: buf = write cursor
    push eax                            ; argument 1: value
    call fmt_uint                       ; writes digits at edi; eax = how many digits
    add esp, 8                          ; caller cleans up 2 arguments (2 x 4 bytes)
    add edi, eax                        ; move cursor past the digits

    mov esi, newline
    call append_str

    ; 6) status line
    mov esi, newline
    call append_str

    mov esi, [status_table + ebx*4]
    call append_str

    ; 7) event message
    mov esi,[render_message]            ; esi = message text, 0 if none
    test esi, esi                       ; check if there is a message
    jz .no_event                        ; no message, skip append
    push esi                            ; keep text address (since append_str changes esi)
    mov  esi, col_yellow
    call append_str
    mov esi, msg_indent
    call append_str                     ; copy buffer space
    pop esi                             ; get text address back
    call append_str                     ; copy message text

.no_event:
    mov  esi, col_reset          ; always end the event line in the normal color
    call append_str
    mov  esi, newline
    call append_str

    ; 8) controls line (ctrl_txt)
    mov esi, divider_txt                ; divider
    call append_str

    mov esi, [render_controls]          ; esi = replacement text, 0 if none
    test esi, esi                       ; check if there is a need for replacement
    jnz .have_controls                  ; yes, change it
    mov esi, ctrl_txt                   ; no need, preserve normal controls

.have_controls:
    call append_str                     ; copy replacement controls
    mov byte [edi], 0


    popa                           ; restore every register
    ret