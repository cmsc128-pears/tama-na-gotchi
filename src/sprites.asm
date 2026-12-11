; =============================================================================
; sprites.asm - the pet's pictures and the mood -> picture lookup table
; DATA ONLY: no code here. render.asm reads the table through "sprite_table".
; =============================================================================
%include "pet.inc"              ; MOOD_* IDs and MOOD_COUNT

segment .data                   ; data section: pictures live here
global sprite_table             ; export table so render.asm can use it

; --- one sprite per mood: 7 lines x 40 chars ---
spr_idle:
    db "             ✿           ✿              ", 10
    db "             ⠘⡄         ⢠⠃              ", 10
    db "            ⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀             ", 10
    db "            ⣾             ⣷             ", 10
    db "            ⣿   ˶● ω ●˵   ⣿             ", 10
    db "            ⢿             ⡿             ", 10
    db "            ⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁             ", 10, 0

spr_happy:
    db "             ✿           ✿              ", 10
    db "             ⠘⡄         ⢠⠃              ", 10
    db "            ⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀             ", 10
    db "            ⣾             ⣷             ", 10
    db "            ⣿   ˶ᵔ ᗜ ᵔ˵   ⣿             ", 10
    db "            ⢿             ⡿             ", 10
    db "            ⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁             ", 10, 0

spr_hungry:
    db "             ✿           ✿              ", 10
    db "             ⠘⡄         ⢠⠃              ", 10
    db "            ⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀             ", 10
    db "            ⣾             ⣷             ", 10
    db "            ⣿   ˶>  ᆺ <˵   ⣿             ", 10
    db "            ⢿             ⡿             ", 10
    db "            ⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁             ", 10, 0

spr_tired:
    db "             ✿           ✿              ", 10
    db "             ⠘⡄         ⢠⠃              ", 10
    db "            ⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀             ", 10
    db "            ⣾             ⣷             ", 10
    db "            ⣿   ˶‾ ⌓ ‾˵   ⣿             ", 10
    db "            ⢿             ⡿             ", 10
    db "            ⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁             ", 10, 0

spr_sleeping:
    db "             ✿           ✿              ", 10
    db "             ⠘⡄         ⢠⠃   zzZ        ", 10
    db "            ⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀             ", 10
    db "            ⣾             ⣷             ", 10
    db "            ⣿   ˶∪ ω ∪˵   ⣿             ", 10
    db "            ⢿             ⡿             ", 10
    db "            ⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁             ", 10, 0

spr_eating:
    db "             ✿           ✿              ", 10
    db "             ⠘⡄         ⢠⠃              ", 10
    db "            ⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀             ", 10
    db "            ⣾             ⣷             ", 10
    db "            ⣿   ˶● ⤙ ●˵   ⣿             ", 10
    db "            ⢿             ⡿             ", 10
    db "            ⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁             ", 10, 0

spr_sad:
    db "             ✿           ✿              ", 10
    db "             ⠘⡄         ⢠⠃              ", 10
    db "            ⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀             ", 10
    db "            ⣾             ⣷             ", 10
    db "            ⣿   ˶T ◠ T˵   ⣿             ", 10
    db "            ⢿             ⡿             ", 10
    db "            ⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁             ", 10, 0

spr_playing:
    db "             ✿           ✿              ", 10
    db "             ⠘⡄         ⢠⠃              ", 10
    db "            ⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀             ", 10
    db "            ⣾             ⣷             ", 10
    db "            ⣿   ˶● ᴗ –˵   ⣿             ", 10
    db "            ⢿             ⡿             ", 10
    db "            ⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁             ", 10, 0


; --- drawers: index = mood ID, each entry is address of a sprite  ---
sprite_table:
    dd spr_idle         ; 0 MOOD_IDLE
    dd spr_happy        ; 1 MOOD_HAPPY
    dd spr_hungry       ; 2 MOOD_HUNGRY
    dd spr_tired        ; 3 MOOD_TIRED
    dd spr_sleeping     ; 4 MOOD_SLEEPING
    dd spr_eating       ; 5 MOOD_EATING
    dd spr_sad          ; 6 MOOD_SAD
    dd spr_playing      ; 7 MOOD_PLAYING

;  --- safety check: make the build fail if the table isn't MOOD_COUNT*4 bytes ---
times (($ - sprite_table) - MOOD_COUNT * 4) db 0    ; errors if too few entries
times (MOOD_COUNT * 4 - ($ - sprite_table)) db 0    ; errors if too many entries
