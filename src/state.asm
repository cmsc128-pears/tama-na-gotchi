; =============================================================================
; state.asm - the pet's stats and the rules that change them
; =============================================================================
;
;   The pet's data is in here and every routine that modifies it:
;   player actions, passive decay over time, and random events.
;
; PUBLIC ROUTINES
;   state_init             reset everything for a new game
;   state_feed             player action, returns streak count
;   state_play             player action, returns streak count
;   state_sleep            player action, returns streak count
;   state_tick             apply passive decay (call once per time tick)
;   state_clear_activity   set the pet back to idle
;   state_apply_event      apply a random event by ID
;   state_event_sickness   sickness event, returns new energy
;   state_event_tantrum    tantrum event, returns new happiness
;
; STREAKS
;   Choosing the same action again gives weaker or harsher results.
;   There are three tiers: 1st, 2nd, and 3rd or later in a row.
;   Only a DIFFERENT action resets the streak. Time ticks and random
;   events leave it alone.
;
; BALANCE (fullness / energy / happiness)
;              1st             2nd             3rd+
;   Feed    +10  -1  +3      +5  -1   0      +2  -3  -3
;   Play     -3  -6 +10      -3  -9  +5      -6 -12  +2
;   Sleep    -3 +12   0      -3  +6  -3      -6  +2  -6
;
;   To rebalance, edit the %define values below and update this table.
;
; All stats are clamped to STAT_MIN..STAT_MAX (shared constants: pet.inc).
; =============================================================================

%include "pet.inc"

; --- Passive decay -----------------------------------------------------------
; main.asm calls state_tick every 10s, so with these settings fullness drops
; every 20s, and energy and happiness every 30s.

%define DECAY_FULLNESS       -1
%define DECAY_ENERGY         -1
%define DECAY_HAPPINESS      -1
%define FULLNESS_TICK_EVERY   2
%define ENERGY_TICK_EVERY     3
%define HAPPINESS_TICK_EVERY  3

; --- Random events -----------------------------------------------------------
; If you change these, also update the event messages that mention "15"
%define SICKNESS_ENERGY_DELTA  -15
%define TANTRUM_HAPPINESS_DELTA -15

; Feed stat changes (1st time, 2nd in a row, 3rd+ overfeeding)
%define FEED_1_FULL   10
%define FEED_1_EN     -1
%define FEED_1_HAPPY   3

%define FEED_2_FULL    5
%define FEED_2_EN     -1
%define FEED_2_HAPPY   0

%define FEED_3_FULL    2
%define FEED_3_EN     -3
%define FEED_3_HAPPY  -3

; Play stat changes (1st time, 2nd in a row, 3rd+ exhaustion)
%define PLAY_1_FULL   -3
%define PLAY_1_EN     -6
%define PLAY_1_HAPPY  10

%define PLAY_2_FULL   -3
%define PLAY_2_EN     -9
%define PLAY_2_HAPPY   5

%define PLAY_3_FULL   -6
%define PLAY_3_EN    -12
%define PLAY_3_HAPPY   2

; Sleep stat changes (1st time, 2nd in a row, 3rd+ oversleeping)
%define SLEEP_1_FULL  -3
%define SLEEP_1_EN    12
%define SLEEP_1_HAPPY  0

%define SLEEP_2_FULL  -3
%define SLEEP_2_EN     6
%define SLEEP_2_HAPPY -3

%define SLEEP_3_FULL  -6
%define SLEEP_3_EN     2
%define SLEEP_3_HAPPY -6


segment .bss
    global pet                      ; share pet block with other files (main.asm)
pet:            resb PET_SIZE       ; 16 bytes: fullness (+0), energy (+4), happiness (+8), activity (+12)

last_action:    resd 1              ; remembers the last action pressed (1=feed, 2=play, 3=sleep)
repeat_count:   resd 1              ; counts how many times that action was pressed in a row
tick_count:     resd 1              ; counts how many times state_tick has run (for paced decay)


segment .text
    global state_init
    global state_feed
    global state_play
    global state_sleep
    global state_tick
    global state_event_sickness
    global state_event_tantrum
    global state_apply_event
    global state_clear_activity

; -----------------------------------------------------------------------------
; Helper: clamp_stat
; Keeps the number in EAX between 0 (STAT_MIN) and 100 (STAT_MAX)
; -----------------------------------------------------------------------------
clamp_stat:
    cmp eax, STAT_MIN               ; is the value below 0?
    jge .check_max                  ; if 0 or higher, go check the top limit
    mov eax, STAT_MIN               ; if below 0, set it to 0
    ret                             ; return 0 in EAX

.check_max:
    cmp eax, STAT_MAX               ; is the value above 100?
    jle .done                       ; if 100 or lower, it is already valid
    mov eax, STAT_MAX               ; if above 100, set it to 100

.done:
    ret                             ; return clamped value in EAX

; -----------------------------------------------------------------------------
; Helper: add_stat
; Adds a change (EDX) to one pet stat at [pet + ECX] and clamps it to 0..100
; -----------------------------------------------------------------------------
add_stat:
    mov eax, [pet + ecx]            ; load current stat value into EAX
    add eax, edx                    ; add the positive or negative change
    call clamp_stat                 ; force the result to stay within 0..100
    mov [pet + ecx], eax            ; save the updated stat back to memory
    ret                             ; return the new stat value in EAX

; -----------------------------------------------------------------------------
; Helper: record_action
; Updates the repeat streak for the action ID in EAX and returns the new count
; -----------------------------------------------------------------------------
record_action:
    cmp eax, [last_action]          ; did the player press the same action as last time?
    jne .new_action                 ; if it's a different action, restart the streak at 1

    mov eax, [repeat_count]         ; load the current streak count
    inc eax                         ; add 1 to the streak
    mov [repeat_count], eax         ; save the new streak count
    ret                             ; return the streak count in EAX

.new_action:
    mov [last_action], eax          ; remember this new action as the latest one
    mov dword [repeat_count], 1     ; set streak count back to 1
    mov eax, 1                      ; put 1 in EAX as the return value
    ret                             ; return 1 to the caller

; -----------------------------------------------------------------------------
; state_init
; Sets fullness, energy, and happiness to 80 and clears the repeat counter
; -----------------------------------------------------------------------------
state_init:
    push ebp                        ; save caller's base pointer
    mov ebp, esp                    ; set up this function's stack frame

    mov dword [pet + PET_FULLNESS], STAT_START   ; set fullness = 80
    mov dword [pet + PET_ENERGY], STAT_START     ; set energy = 80
    mov dword [pet + PET_HAPPINESS], STAT_START  ; set happiness = 80
    mov dword [pet + PET_ACTIVITY], ACTION_NONE  ; set initial activity to none

    mov dword [last_action], ACTION_NONE         ; clear last action history
    mov dword [repeat_count], 0                  ; reset streak counter to 0
    mov dword [tick_count], 0                    ; reset tick counter to 0

    xor eax, eax                    ; set return value to 0
    pop ebp                         ; restore caller's base pointer
    ret                             ; return to caller

; -----------------------------------------------------------------------------
; state_feed
; Feeds the pet; weakens if repeated in a row (returns streak count in EAX)
; -----------------------------------------------------------------------------
state_feed:
    push ebp                        ; save caller's base pointer
    mov ebp, esp                    ; set up stack frame

    mov eax, ACTION_FEED                        ; pass FEED action ID
    call record_action                          ; update streak and get repeat_count in EAX
    mov dword [pet + PET_ACTIVITY], ACTION_FEED ; update current activity to eating
    push eax                                    ; save repeat_count on stack to return later

    cmp eax, 1                      ; is this the 1st feed in a row?
    je .tier1                       ; if yes, jump to tier 1
    cmp eax, 2                      ; is this the 2nd feed in a row?
    je .tier2                       ; if yes, jump to tier 2

    ; 3rd+ feed in a row (overfeeding): fullness +5, energy -5, happiness -5
    mov ecx, PET_FULLNESS           ; pick fullness
    mov edx, FEED_3_FULL            ; change by +5
    call add_stat                   ; apply and clamp

    mov ecx, PET_ENERGY             ; pick energy
    mov edx, FEED_3_EN              ; change by -5
    call add_stat                   ; apply and clamp

    mov ecx, PET_HAPPINESS          ; pick happiness
    mov edx, FEED_3_HAPPY           ; change by -5
    call add_stat                   ; apply and clamp
    jmp .done                       ; finished, jump to exit

.tier1:
    ; 1st feed: fullness +20, energy -2, happiness +5
    mov ecx, PET_FULLNESS           ; pick fullness
    mov edx, FEED_1_FULL            ; change by +20
    call add_stat                   ; apply and clamp

    mov ecx, PET_ENERGY             ; pick energy
    mov edx, FEED_1_EN              ; change by -2
    call add_stat                   ; apply and clamp

    mov ecx, PET_HAPPINESS          ; pick happiness
    mov edx, FEED_1_HAPPY           ; change by +5
    call add_stat                   ; apply and clamp
    jmp .done                       ; finished, jump to exit

.tier2:
    ; 2nd feed in a row: fullness +10, energy -2, happiness +0
    mov ecx, PET_FULLNESS           ; pick fullness
    mov edx, FEED_2_FULL            ; change by +10
    call add_stat                   ; apply and clamp

    mov ecx, PET_ENERGY             ; pick energy
    mov edx, FEED_2_EN              ; change by -2
    call add_stat                   ; apply and clamp

    mov ecx, PET_HAPPINESS          ; pick happiness
    mov edx, FEED_2_HAPPY           ; change by +0
    call add_stat                   ; apply and clamp

.done:
    pop eax                         ; restore repeat_count into EAX to return it
    pop ebp                         ; restore caller's base pointer
    ret                             ; return to caller

; -----------------------------------------------------------------------------
; state_play
; Plays with the pet; less fun and more tiring if repeated (returns streak)
; -----------------------------------------------------------------------------
state_play:
    push ebp                        ; save caller's base pointer
    mov ebp, esp                    ; set up stack frame

    mov eax, ACTION_PLAY                        ; pass PLAY action ID
    call record_action                          ; update streak and get repeat_count in EAX
    mov dword [pet + PET_ACTIVITY], ACTION_PLAY ; update current activity to playing
    push eax                                    ; save repeat_count on stack to return later

    cmp eax, 1                      ; is this the 1st play in a row?
    je .tier1                       ; if yes, jump to tier 1
    cmp eax, 2                      ; is this the 2nd play in a row?
    je .tier2                       ; if yes, jump to tier 2

    ; 3rd+ play in a row (exhaustion): fullness -10, energy -20, happiness +5
    mov ecx, PET_FULLNESS           ; pick fullness
    mov edx, PLAY_3_FULL            ; change by -10
    call add_stat                   ; apply and clamp

    mov ecx, PET_ENERGY             ; pick energy
    mov edx, PLAY_3_EN              ; change by -20
    call add_stat                   ; apply and clamp

    mov ecx, PET_HAPPINESS          ; pick happiness
    mov edx, PLAY_3_HAPPY           ; change by +5
    call add_stat                   ; apply and clamp
    jmp .done                       ; finished, jump to exit

.tier1:
    ; 1st play: fullness -5, energy -10, happiness +20
    mov ecx, PET_FULLNESS           ; pick fullness
    mov edx, PLAY_1_FULL            ; change by -5
    call add_stat                   ; apply and clamp

    mov ecx, PET_ENERGY             ; pick energy
    mov edx, PLAY_1_EN              ; change by -10
    call add_stat                   ; apply and clamp

    mov ecx, PET_HAPPINESS          ; pick happiness
    mov edx, PLAY_1_HAPPY           ; change by +20
    call add_stat                   ; apply and clamp
    jmp .done                       ; finished, jump to exit

.tier2:
    ; 2nd play in a row: fullness -5, energy -15, happiness +10
    mov ecx, PET_FULLNESS           ; pick fullness
    mov edx, PLAY_2_FULL            ; change by -5
    call add_stat                   ; apply and clamp

    mov ecx, PET_ENERGY             ; pick energy
    mov edx, PLAY_2_EN              ; change by -15
    call add_stat                   ; apply and clamp

    mov ecx, PET_HAPPINESS          ; pick happiness
    mov edx, PLAY_2_HAPPY           ; change by +10
    call add_stat                   ; apply and clamp

.done:
    pop eax                         ; restore repeat_count into EAX to return it
    pop ebp                         ; restore caller's base pointer
    ret                             ; return to caller

; -----------------------------------------------------------------------------
; state_sleep
; Puts the pet to sleep; less restful and boring if repeated (returns streak)
; -----------------------------------------------------------------------------
state_sleep:
    push ebp                                     ; save caller's base pointer
    mov ebp, esp                                 ; set up stack frame
    mov dword [pet + PET_ACTIVITY], ACTION_SLEEP ; update current activity to sleeping
    mov eax, ACTION_SLEEP                        ; pass SLEEP action ID
    call record_action                           ; update streak and get repeat_count in EAX
    
    push eax                        ; save repeat_count on stack to return later

    cmp eax, 1                      ; is this the 1st sleep in a row?
    je .tier1                       ; if yes, jump to tier 1
    cmp eax, 2                      ; is this the 2nd sleep in a row?
    je .tier2                       ; if yes, jump to tier 2

    ; 3rd+ sleep in a row (oversleeping): fullness -10, energy +5, happiness -10
    mov ecx, PET_FULLNESS           ; pick fullness
    mov edx, SLEEP_3_FULL           ; change by -10
    call add_stat                   ; apply and clamp

    mov ecx, PET_ENERGY             ; pick energy
    mov edx, SLEEP_3_EN             ; change by +5
    call add_stat                   ; apply and clamp

    mov ecx, PET_HAPPINESS          ; pick happiness
    mov edx, SLEEP_3_HAPPY          ; change by -10
    call add_stat                   ; apply and clamp
    jmp .done                       ; finished, jump to exit

.tier1:
    ; 1st sleep: fullness -5, energy +25, happiness +0
    mov ecx, PET_FULLNESS           ; pick fullness
    mov edx, SLEEP_1_FULL           ; change by -5
    call add_stat                   ; apply and clamp

    mov ecx, PET_ENERGY             ; pick energy
    mov edx, SLEEP_1_EN             ; change by +25
    call add_stat                   ; apply and clamp

    mov ecx, PET_HAPPINESS          ; pick happiness
    mov edx, SLEEP_1_HAPPY          ; change by +0
    call add_stat                   ; apply and clamp
    jmp .done                       ; finished, jump to exit

.tier2:
    ; 2nd sleep in a row: fullness -5, energy +12, happiness -5
    mov ecx, PET_FULLNESS           ; pick fullness
    mov edx, SLEEP_2_FULL           ; change by -5
    call add_stat                   ; apply and clamp

    mov ecx, PET_ENERGY             ; pick energy
    mov edx, SLEEP_2_EN             ; change by +12
    call add_stat                   ; apply and clamp

    mov ecx, PET_HAPPINESS          ; pick happiness
    mov edx, SLEEP_2_HAPPY          ; change by -5
    call add_stat                   ; apply and clamp

.done:
    pop eax                         ; restore repeat_count into EAX to return it
    pop ebp                         ; restore caller's base pointer
    ret                             ; return to caller

; -----------------------------------------------------------------------------
; state_tick
; Drops stats at a balanced pace using tick_count (clamped at 0):
;   - Fullness drops -1 every 2 ticks (20s in-game)
;   - Energy and Happiness drop -1 every 3 ticks (30s in-game)
; Keeps the player's action repeat streak unchanged.
; -----------------------------------------------------------------------------
state_tick:
    push ebp                        ; save caller's base pointer
    mov ebp, esp                    ; set up stack frame

    inc dword [tick_count]          ; advance the tick counter by 1

    ; Check if it's time to drop fullness (every 2 ticks)
    mov eax, [tick_count]           ; load current tick count
    xor edx, edx                    ; clear EDX before unsigned division
    mov ecx, FULLNESS_TICK_EVERY    ; divisor = 2
    div ecx                         ; EDX = tick_count % 2
    test edx, edx                   ; is the remainder 0?
    jnz .check_energy               ; if not divisible by 2, skip fullness drop

    mov ecx, PET_FULLNESS           ; pick fullness
    mov edx, DECAY_FULLNESS         ; drop by 1
    call add_stat                   ; apply and clamp to 0..100

.check_energy:
    ; Check if it's time to drop energy (every 3 ticks)
    mov eax, [tick_count]           ; load current tick count
    xor edx, edx                    ; clear EDX before unsigned division
    mov ecx, ENERGY_TICK_EVERY      ; divisor = 3
    div ecx                         ; EDX = tick_count % 3
    test edx, edx                   ; is the remainder 0?
    jnz .check_happiness            ; if not divisible by 3, skip energy drop

    mov ecx, PET_ENERGY             ; pick energy
    mov edx, DECAY_ENERGY           ; drop by 1
    call add_stat                   ; apply and clamp to 0..100

.check_happiness:
    ; Check if it's time to drop happiness (every 3 ticks)
    mov eax, [tick_count]           ; load current tick count
    xor edx, edx                    ; clear EDX before unsigned division
    mov ecx, HAPPINESS_TICK_EVERY   ; divisor = 3
    div ecx                         ; EDX = tick_count % 3
    test edx, edx                   ; is the remainder 0?
    jnz .done                       ; if not divisible by 3, skip happiness drop

    mov ecx, PET_HAPPINESS          ; pick happiness
    mov edx, DECAY_HAPPINESS        ; drop by 1
    call add_stat                   ; apply and clamp to 0..100

.done:
    xor eax, eax                    ; set return value to 0
    pop ebp                         ; restore caller's base pointer
    ret                             ; return to caller

; -----------------------------------------------------------------------------
; state_clear_activity
; Sets PET_ACTIVITY back to ACTION_NONE. main.asm calls this right after the
; frame is drawn, so each action's sprite shows for exactly one redraw.
; -----------------------------------------------------------------------------
state_clear_activity:
    push ebp                        ; save caller's base pointer
    mov ebp, esp                    ; set up stack frame

    mov dword [pet + PET_ACTIVITY], ACTION_NONE     ; pet is idle again

    xor eax, eax                    ; set return value to 0
    pop ebp                         ; restore caller's base pointer
    ret                             ; return to caller

; -----------------------------------------------------------------------------
; state_event_sickness
; Random event: sickness drops energy by 15 (clamped to 0); returns new energy
; -----------------------------------------------------------------------------
state_event_sickness:
    push ebp                        ; save caller's base pointer
    mov ebp, esp                    ; set up stack frame

    mov ecx, PET_ENERGY             ; pick energy stat
    mov edx, SICKNESS_ENERGY_DELTA  ; drop by 15
    call add_stat                   ; apply and clamp (new energy is in EAX)

    pop ebp                         ; restore caller's base pointer
    ret                             ; return new energy in EAX

; -----------------------------------------------------------------------------
; state_event_tantrum
; Random event: tantrum drops happiness by 15 (clamped to 0); returns new value
; -----------------------------------------------------------------------------
state_event_tantrum:
    push ebp                        ; save caller's base pointer
    mov ebp, esp                    ; set up stack frame

    mov ecx, PET_HAPPINESS          ; pick happiness stat
    mov edx, TANTRUM_HAPPINESS_DELTA ; drop by 15
    call add_stat                   ; apply and clamp (new happiness is in EAX)

    pop ebp                         ; restore caller's base pointer
    ret                             ; return new happiness in EAX

; -----------------------------------------------------------------------------
; state_apply_event (cdecl: int state_apply_event(int event_id))
; Applies a random event by ID: 1=sickness, 2=tantrum, 0/other=do nothing.
; Returns 1 if an event was applied, or 0 if nothing happened.
; -----------------------------------------------------------------------------
state_apply_event:
    push ebp                        ; save caller's base pointer
    mov ebp, esp                    ; set up stack frame

    mov eax, [ebp + 8]              ; read event_id argument from the stack
    cmp eax, EVENT_SICKNESS         ; is it sickness (1)?
    je .sickness                    ; if yes, jump to sickness
    cmp eax, EVENT_TANTRUM          ; is it tantrum (2)?
    je .tantrum                     ; if yes, jump to tantrum

    xor eax, eax                    ; otherwise do nothing and return 0
    pop ebp                         ; restore caller's base pointer
    ret                             ; return 0 to caller

.sickness:
    call state_event_sickness       ; apply sickness (-15 energy)
    mov eax, 1                      ; return 1 to mean an event happened
    pop ebp                         ; restore caller's base pointer
    ret                             ; return to caller

.tantrum:
    call state_event_tantrum        ; apply tantrum (-15 happiness)
    mov eax, 1                      ; return 1 to mean an event happened
    pop ebp                         ; restore caller's base pointer
    ret                             ; return to caller
