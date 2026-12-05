%include "pet.inc"

; ----- event tuning ----
%define EVENT_ROLL_RANGE   100      ; roll is a number 0..99
%define SICK_CHANCE        5        ; rolls 0..4   -> sickness  (5%)
%define TANTRUM_CHANCE     5        ; rolls 5..9   -> tantrum   (5%)
%define RNG_FALLBACK_SEED  2463534242  ; used if the seed would be 0

; event ids returned by events_tick (same numbers as EVENT_* in state.asm)
%define EVENT_NONE      0
%define EVENT_SICKNESS  1
%define EVENT_TANTRUM   2

extern state_apply_event            ; state.asm: lowers the stat for an event


%macro CFUNC 1
    global %1
  %ifidn __OUTPUT_FORMAT__, win32
    global _%1
_%1:
  %endif
%1:
%endmacro

segment .data
CFUNC rng_state
       dd RNG_FALLBACK_SEED    ; xorshift state; never allowed to be 0

msg_none        db 0
msg_sick        db "Your pet got sick! Energy -15. Let it sleep.", 0
msg_tantrum     db "Your pet threw a tantrum! Happiness -15. Play with it.", 0

msg_table       dd msg_none, msg_sick, msg_tantrum

segment .text


; void rng_seed(void)
; Seeds the generator from the processor's time-stamp (cycle) counter.
CFUNC rng_seed
        rdtsc                       ; EDX:EAX = cycles since reset
        xor     eax, edx            ; fold high half into low half
        jnz     .store
        mov     eax, RNG_FALLBACK_SEED
.store:
        mov     [rng_state], eax
        ret


; void rng_seed_with(unsigned seed)
; Fixed seed, for tests and for reproducing a bug. 0 becomes the fallback.

CFUNC rng_seed_with
        mov     eax, [esp+4]
        test    eax, eax
        jnz     .store
        mov     eax, RNG_FALLBACK_SEED
.store:
        mov     [rng_state], eax
        ret


; unsigned rng_next(void)
; Saves x as the new state and returns it in EAX. Period is 2^32 - 1.
CFUNC rng_next
        mov     eax, [rng_state]
        mov     edx, eax
        shl     edx, 13
        xor     eax, edx            ; x ^= x << 13
        mov     edx, eax
        shr     edx, 17
        xor     eax, edx            ; x ^= x >> 17
        mov     edx, eax
        shl     edx, 5
        xor     eax, edx            ; x ^= x << 5
        mov     [rng_state], eax
        ret

; unsigned rng_range(unsigned n)
; Returns a number from 0 to n-1 (the remainder of rng_next / n)
CFUNC rng_range
        mov     ecx, [esp+4]        ; ECX = n
        test    ecx, ecx
        jz      .zero
        call    rng_next            ; EAX = random 32-bit value (ECX not used)
        xor     edx, edx            ; EDX:EAX = 0:value, unsigned divide
        div     ecx                 ; EAX = quotient, EDX = remainder
        mov     eax, edx
        ret
.zero:
        xor     eax, eax
        ret


; int events_tick(void)
; Called once per tick by the game loop, after state_tick. Rolls for an event
; and lets state.asm apply it to the pet. Returns the event id (0, 1 or 2).
CFUNC events_tick
        push    ebx

        push    EVENT_ROLL_RANGE
        call    rng_range                       ; EAX = 0..99
        add     esp, 4

        cmp     eax, SICK_CHANCE
        jb      .sick
        cmp     eax, SICK_CHANCE + TANTRUM_CHANCE
        jb      .tantrum
        mov     eax, EVENT_NONE
        jmp     .done
.sick:
        mov     ebx, EVENT_SICKNESS
        jmp     .apply
.tantrum:
        mov     ebx, EVENT_TANTRUM
.apply:
        push    ebx
        call    state_apply_event               ; energy or happiness -15, clamped at 0
        add     esp, 4
        mov     eax, ebx                        ; return the event id
.done:
        pop     ebx
        ret


; char *event_message(int event_id)
; Returns a pointer to the null-terminated message for the renderer
CFUNC event_message
        mov     eax, [esp+4]
        cmp     eax, EVENT_TANTRUM
        ja      .unknown                        ; unsigned: also catches < 0
        mov     eax, [msg_table + eax*4]
        ret
.unknown:
        mov     eax, msg_none
        ret
