; =============================================================================
; state.asm - Virtual pet state storage and game rules
; =============================================================================

%include "pet.inc"                  ; load shared constants (stat limits, offsets)

segment .bss                        ; uninitialized data (blank memory at start)
    global pet                      ; let other files (like main.asm) see "pet"
pet:            resb PET_SIZE       ; reserve 12 bytes for fullness, energy, happiness

segment .text                       ; instructions go here, make global states callable from other files
    global state_init
    global state_feed
    global state_play
    global state_sleep
    global state_tick

; Set all three starting stats to 80 (STAT_START)
state_init:
    push ebp                        ; save caller's base pointer (standard setup)
    mov ebp, esp                    ; mark the start of this function's stack frame

    mov dword [pet + PET_FULLNESS], STAT_START   ; set fullness = 80
    mov dword [pet + PET_ENERGY], STAT_START     ; set energy = 80
    mov dword [pet + PET_HAPPINESS], STAT_START  ; set happiness = 80

    xor eax, eax                    ; set return value (EAX) to 0
    pop ebp                         ; restore caller's base pointer
    ret                             ; return to caller

; Temporary placeholder stubs so main.asm can link right away
state_feed:
    xor eax, eax                    ; return 0 (does nothing yet)
    ret                             ; return to caller

state_play:
    xor eax, eax                    ; return 0 (does nothing yet)
    ret                             ; return to caller

state_sleep:
    xor eax, eax                    ; return 0 (does nothing yet)
    ret                             ; return to caller

state_tick:
    xor eax, eax                    ; return 0 (does nothing yet)
    ret                             ; return to caller
