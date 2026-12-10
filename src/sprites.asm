; =============================================================================
; sprites.asm - the pet's pictures and the mood -> picture lookup table
; DATA ONLY: no code here. render.asm reads the table through "sprite_table".
; =============================================================================
%include "pet.inc"              ; MOOD_* IDs and MOOD_COUNT

segment .data                   ; data section: pictures live here
global sprite_table             ; export table so render.asm can use it

; --- one sprite per mood: 8 lines x 19 chars  ---
spr_idle:
    db "             ", 27, "[95m✿           ✿", 27, "[0m              ", 10
    db "             ", 27, "[95m⠘⡄         ⢠⠃", 27, "[0m              ", 10
    db "            ", 27, "[95m⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀", 27, "[0m             ", 10
    db "           ", 27, "[95m ⣾             ⣷ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⣿   ˶● ω ●˵   ⣿ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⢿             ⡿ ", 27, "[0m            ", 10
    db "            ", 27, "[95m⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁", 27, "[0m             ", 10, 0

spr_happy:
    db "             ", 27, "[95m✿           ✿", 27, "[0m              ", 10
    db "             ", 27, "[95m⠘⡄         ⢠⠃", 27, "[0m              ", 10
    db "            ", 27, "[95m⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀", 27, "[0m             ", 10
    db "           ", 27, "[95m ⣾             ⣷ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⣿   ˶ᵔ ◡ ᵔ˵   ⣿ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⢿             ⡿ ", 27, "[0m            ", 10
    db "            ", 27, "[95m⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁", 27, "[0m             ", 10, 0

spr_hungry:
    db "             ", 27, "[95m✿           ✿", 27, "[0m              ", 10
    db "             ", 27, "[95m⠘⡄         ⢠⠃", 27, "[0m              ", 10
    db "            ", 27, "[95m⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀", 27, "[0m             ", 10
    db "           ", 27, "[95m ⣾             ⣷ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⣿   ˶>  ᆺ <˵   ⣿ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⢿             ⡿ ", 27, "[0m            ", 10
    db "            ", 27, "[95m⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁", 27, "[0m             ", 10, 0

spr_tired:
    db "             ", 27, "[95m✿           ✿", 27, "[0m              ", 10
    db "             ", 27, "[95m⠘⡄         ⢠⠃", 27, "[0m              ", 10
    db "            ", 27, "[95m⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀", 27, "[0m             ", 10
    db "           ", 27, "[95m ⣾             ⣷ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⣿   ˶‾ ⌓ ‾˵   ⣿ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⢿             ⡿ ", 27, "[0m            ", 10
    db "            ", 27, "[95m⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁", 27, "[0m             ", 10, 0

spr_sleeping:
    db "             ", 27, "[95m✿           ✿", 27, "[0m              ", 10
    db "             ", 27, "[95m⠘⡄         ⢠⠃   zzZ", 27, "[0m        ", 10
    db "            ", 27, "[95m⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀", 27, "[0m             ", 10
    db "           ", 27, "[95m ⣾             ⣷ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⣿   ˶∪ ω ∪˵   ⣿ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⢿             ⡿ ", 27, "[0m            ", 10
    db "            ", 27, "[95m⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁", 27, "[0m             ", 10, 0

spr_eating:
    db "             ", 27, "[95m✿           ✿", 27, "[0m              ", 10
    db "             ", 27, "[95m⠘⡄         ⢠⠃", 27, "[0m              ", 10
    db "            ", 27, "[95m⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀", 27, "[0m             ", 10
    db "           ", 27, "[95m ⣾             ⣷ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⣿   ˶● ⤙ ●˵   ⣿ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⢿             ⡿ ", 27, "[0m            ", 10
    db "            ", 27, "[95m⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁", 27, "[0m             ", 10, 0

spr_sad:
    db "             ", 27, "[95m✿           ✿", 27, "[0m              ", 10
    db "             ", 27, "[95m⠘⡄         ⢠⠃", 27, "[0m              ", 10
    db "            ", 27, "[95m⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀", 27, "[0m             ", 10
    db "           ", 27, "[95m ⣾             ⣷ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⣿   ˶T ◠ T˵   ⣿ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⢿             ⡿ ", 27, "[0m            ", 10
    db "            ", 27, "[95m⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁", 27, "[0m             ", 10, 0

spr_playing:
    db "             ", 27, "[95m✿           ✿", 27, "[0m              ", 10
    db "             ", 27, "[95m⠘⡄         ⢠⠃", 27, "[0m              ", 10
    db "            ", 27, "[95m⢀⡴⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⠛⢦⡀", 27, "[0m             ", 10
    db "           ", 27, "[95m ⣾             ⣷ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⣿   ˶● ᴗ –˵   ⣿ ", 27, "[0m            ", 10
    db "           ", 27, "[95m ⢿             ⡿ ", 27, "[0m            ", 10
    db "            ", 27, "[95m⠈⠳⣄⣀⣀⣀⣀⣀⣀⣀⣀⣀⣠⠞⠁", 27, "[0m             ", 10, 0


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
