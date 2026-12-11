%include "pet.inc"                              ; bring in the shared pet layout and constants

; ----- event tuning ----
%define EVENT_ROLL_RANGE   100                  ; roll is a number 0..99
%define SICK_CHANCE        5                    ; rolls 0..4   -> sickness  (5%)
%define TANTRUM_CHANCE     5                    ; rolls 5..9   -> tantrum   (5%)
%define RNG_FALLBACK_SEED  2463534242           ; used if the seed would be 0

%define EVENT_NONE      0               
%define EVENT_SICKNESS  1               
%define EVENT_TANTRUM   2               

extern state_apply_event                        ; state.asm: lowers the stat for an event


%macro CFUNC 1                                  ; start of a helper that makes a label callable from C
    global %1                                   ; make the name visible to other files
  %ifidn __OUTPUT_FORMAT__, win32                      
    global _%1                          
_%1:                                            ; the Windows-style label (C on Windows adds _)
  %endif                                
%1:                                             ; the normal label itself
%endmacro                               

segment .data                                   
CFUNC rng_state                                 ; the random generator's state, visible to C (tests)
       dd RNG_FALLBACK_SEED                     ; xorshift state; never allowed to be 0

msg_none        db 0                                    
msg_sick        db "Your pet got sick! Energy -15. Let it sleep.", 0 
msg_tantrum     db "Your pet threw a tantrum! Happiness -15. Play with it.", 0 

msg_table       dd msg_none, msg_sick, msg_tantrum ; list of message addresses, in event id order

segment .text                          

; void rng_seed(void)
; Seeds the generator from the processor's time-stamp (cycle) counter.
CFUNC rng_seed                                 
        rdtsc                                   ; EDX:EAX = cycles since reset (different every run)
        xor     eax, edx                        ; fold high half into low half
        jnz     .store                          ; if the result is not 0, it is a good seed: go save it
        mov     eax, RNG_FALLBACK_SEED          ; it was 0 (xorshift breaks on 0), so use the backup seed
.store:                                         
        mov     [rng_state], eax                ; save the seed as the generator's state
        ret                                    


; void rng_seed_with(unsigned seed)
; Fixed seed, for tests and for reproducing a bug. 0 becomes the fallback.

CFUNC rng_seed_with                    
        mov     eax, [esp+4]                    ; EAX = the seed the caller passed in
        test    eax, eax                        ; check if the seed is 0
        jnz     .store                          ; not 0: it is fine, go save it
        mov     eax, RNG_FALLBACK_SEED          ; it was 0, so use the backup seed instead
.store:                                                 
        mov     [rng_state], eax                ; save the seed as the generator's state
        ret                                     ; go back to the caller


; unsigned rng_next(void)
; Saves x as the new state and returns it in EAX. Period is 2^32 - 1.
CFUNC rng_next                          
        mov     eax, [rng_state]                ; EAX = x, the current state
        mov     edx, eax                        
        shl     edx, 13                         ; shift the copy left by 13 bits
        xor     eax, edx                        ; x ^= x << 13 (mix the shifted bits into x)
        mov     edx, eax               
        shr     edx, 17                         ; shift the copy right by 17 bits
        xor     eax, edx                        ; x ^= x >> 17 (mix again)
        mov     edx, eax                        
        shl     edx, 5                          ; shift the copy left by 5 bits
        xor     eax, edx                        ; x ^= x << 5 (last mix)
        mov     [rng_state], eax                ; save x as the new state for next time
        ret                                     ; return x in EAX as the random number

; unsigned rng_range(unsigned n)
; Returns a number from 0 to n-1 (the remainder of rng_next / n)
CFUNC rng_range                        
        mov     ecx, [esp+4]                    ; ECX = n, the size of the range
        test    ecx, ecx                        ; check if n is 0
        jz      .zero                           ; n is 0: dividing by 0 would crash, so skip
        call    rng_next                       
        xor     edx, edx                        ; EDX:EAX = 0:value, unsigned divide
        div     ecx                             ; EAX = quotient, EDX = remainder (0..n-1)
        mov     eax, edx                        ; return the remainder as the answer
        ret                                     ; go back to the caller
.zero:                                          ; reached only when n was 0
        xor     eax, eax                        ; return 0
        ret                                    


; int events_tick(void)
; Called once per tick by the game loop, after state_tick. Rolls for an event
; and lets state.asm apply it to the pet. Returns the event id (0, 1 or 2).
CFUNC events_tick                       
        push    ebx                             ; save EBX, because the caller expects it unchanged

        push    EVENT_ROLL_RANGE                ; argument: n = 100
        call    rng_range                       ; EAX = 0..99
        add     esp, 4                          ; remove the argument from the stack

        cmp     eax, SICK_CHANCE                ; compare the roll with 5
        jb      .sick                  
        cmp     eax, SICK_CHANCE + TANTRUM_CHANCE ; compare the roll with 10
        jb      .tantrum                
        mov     eax, EVENT_NONE                 ; roll 10..99: no event, return 0
        jmp     .done                           ; skip the event code and finish
.sick:                                 
        mov     ebx, EVENT_SICKNESS             ; EBX = 1 (sickness)
        jmp     .apply                          ; go apply it to the pet
.tantrum:                              
        mov     ebx, EVENT_TANTRUM              ; EBX = 2 (tantrum)
.apply:                                         ; shared code for both events
        push    ebx                    
        call    state_apply_event               ; energy or happiness -15, clamped at 0
        add     esp, 4                          ; remove the argument from the stack
        mov     eax, ebx                        ; return the event id
.done:                                          
        pop     ebx                             ; put back the caller's EBX
        ret                                     ; return the event id in EAX


; char *event_message(int event_id)
; Returns a pointer to the null-terminated message for the renderer
CFUNC event_message                    
        mov     eax, [esp+4]                    ; EAX = the event id passed in
        cmp     eax, EVENT_TANTRUM              ; compare the id with 2, the biggest valid id
        ja      .unknown                        
        mov     eax, [msg_table + eax*4]        ; look up the message address (4 bytes per entry)
        ret                                     ; return the message address in EAX
.unknown:                               
        mov     eax, msg_none                   ; return the empty message, so nothing breaks
        ret                                   
