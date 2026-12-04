; =============================================================================
; state.asm - Virtual pet state storage and game rules (Member 1)
; =============================================================================

%include "pet.inc"                  ; load shared constants (stat limits, offsets)

; Base stat changes for each player action
%define FEED_FULL    20             ; feeding increases fullness by 20
%define FEED_EN      -2             ; feeding uses a tiny bit of energy (-2)
%define FEED_HAPPY    5             ; feeding makes the pet a little happier (+5)

%define PLAY_FULL    -5             ; playing makes the pet a bit hungrier (-5)
%define PLAY_EN     -10             ; playing tires the pet out (-10)
%define PLAY_HAPPY   20             ; playing boosts happiness (+20)

%define SLEEP_FULL   -5             ; sleeping uses a little fullness (-5)
%define SLEEP_EN     25             ; sleeping restores lots of energy (+25)
%define SLEEP_HAPPY   0             ; sleeping does not change happiness

segment .bss                        ; uninitialized data (blank memory at start)
    global pet                      ; let other files (like main.asm) see "pet"
pet:            resb PET_SIZE       ; reserve 12 bytes for fullness, energy, happiness

segment .text                       ; instructions go here, make global states callable from other files
    global state_init
    global state_feed
    global state_play
    global state_sleep
    global state_tick

; Helper: force EAX to stay inside [0, 100]
clamp_stat:
    cmp eax, STAT_MIN               ; is EAX less than 0?
    jge .check_max                  ; if >= 0, skip to checking the upper limit
    mov eax, STAT_MIN               ; otherwise clamp it up to 0
    ret                             ; return clamped value in EAX
.check_max:
    cmp eax, STAT_MAX               ; is EAX greater than 100?
    jle .done                       ; if <= 100, it is already valid
    mov eax, STAT_MAX               ; otherwise clamp it down to 100
.done:
    ret                             ; return clamped value in EAX

; Helper: add a signed change (EDX) to one stat at [pet + ECX] and clamp it
add_stat:
    mov eax, [pet + ecx]            ; read the current stat value
    add eax, edx                    ; add the change (positive or negative)
    call clamp_stat                 ; keep the result between 0 and 100
    mov [pet + ecx], eax            ; save the updated stat back to memory
    ret                             ; return new stat value in EAX

; Set all three starting stats to 80 (STAT_START)
state_init:
    push ebp                        ; save caller's base pointer
    mov ebp, esp                    ; mark start of this function's stack frame

    mov dword [pet + PET_FULLNESS], STAT_START   ; set fullness = 80
    mov dword [pet + PET_ENERGY], STAT_START     ; set energy = 80
    mov dword [pet + PET_HAPPINESS], STAT_START  ; set happiness = 80

    xor eax, eax                    ; return 0
    pop ebp                         ; restore caller's base pointer
    ret                             ; return to caller

; Feed the pet: +20 fullness, -2 energy, +5 happiness (clamped 0..100)
state_feed:
    push ebp                        ; save caller's base pointer
    mov ebp, esp                    ; set up stack frame

    mov ecx, PET_FULLNESS           ; select fullness stat
    mov edx, FEED_FULL              ; change by +20
    call add_stat                   ; apply and clamp

    mov ecx, PET_ENERGY             ; select energy stat
    mov edx, FEED_EN                ; change by -2
    call add_stat                   ; apply and clamp

    mov ecx, PET_HAPPINESS          ; select happiness stat
    mov edx, FEED_HAPPY             ; change by +5
    call add_stat                   ; apply and clamp

    xor eax, eax                    ; return 0
    pop ebp                         ; restore caller's base pointer
    ret                             ; return to caller

; Play with the pet: -5 fullness, -10 energy, +20 happiness (clamped 0..100)
state_play:
    push ebp                        ; save caller's base pointer
    mov ebp, esp                    ; set up stack frame

    mov ecx, PET_FULLNESS           ; select fullness stat
    mov edx, PLAY_FULL              ; change by -5
    call add_stat                   ; apply and clamp

    mov ecx, PET_ENERGY             ; select energy stat
    mov edx, PLAY_EN                ; change by -10
    call add_stat                   ; apply and clamp

    mov ecx, PET_HAPPINESS          ; select happiness stat
    mov edx, PLAY_HAPPY             ; change by +20
    call add_stat                   ; apply and clamp

    xor eax, eax                    ; return 0
    pop ebp                         ; restore caller's base pointer
    ret                             ; return to caller

; Put the pet to sleep: -5 fullness, +25 energy, +0 happiness (clamped 0..100)
state_sleep:
    push ebp                        ; save caller's base pointer
    mov ebp, esp                    ; set up stack frame

    mov ecx, PET_FULLNESS           ; select fullness stat
    mov edx, SLEEP_FULL             ; change by -5
    call add_stat                   ; apply and clamp

    mov ecx, PET_ENERGY             ; select energy stat
    mov edx, SLEEP_EN               ; change by +25
    call add_stat                   ; apply and clamp

    mov ecx, PET_HAPPINESS          ; select happiness stat
    mov edx, SLEEP_HAPPY            ; change by 0
    call add_stat                   ; apply and clamp

    xor eax, eax                    ; return 0
    pop ebp                         ; restore caller's base pointer
    ret                             ; return to caller

; Temporary stub for time decay
state_tick:
    xor eax, eax                    ; return 0 (does nothing yet)
    ret                             ; return to caller
