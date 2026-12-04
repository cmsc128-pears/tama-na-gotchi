%include "asm_io.inc"
%include "pet.inc"

extern pet, state_init, state_feed, state_play, state_sleep, state_tick

segment .data
face      db "(o.o)", 0
lbl_full  db "Fullness:  ", 0
lbl_en    db "Energy:    ", 0
lbl_happy db "Happiness: ", 0
menu      db "[f]eed [p]lay [s]leep [q]uit: ", 0

segment .text
global asm_main
asm_main:
    enter 0, 0
    pusha
    call state_init

.loop:
    mov eax, face
    call print_string
    call print_nl

    mov eax, lbl_full
    call print_string
    mov eax, [pet + PET_FULLNESS]
    call print_int
    call print_nl

    mov eax, lbl_en
    call print_string
    mov eax, [pet + PET_ENERGY]
    call print_int
    call print_nl

    mov eax, lbl_happy
    call print_string
    mov eax, [pet + PET_HAPPINESS]
    call print_int
    call print_nl

    mov eax, menu
    call print_string

.read:
    call read_char
    cmp eax, -1          ; end of input
    je .done
    cmp al, 10           ; skip Enter
    je .read
    cmp al, 13
    je .read
    cmp al, KEY_QUIT
    je .done
    cmp al, KEY_FEED
    je .feed
    cmp al, KEY_PLAY
    je .play
    cmp al, KEY_SLEEP
    je .sleep
    jmp .loop

.feed:
    call state_feed
    jmp .tick
.play:
    call state_play
    jmp .tick
.sleep:
    call state_sleep
.tick:
    call state_tick
    jmp .loop

.done:
    popa
    mov eax, 0
    leave
    ret