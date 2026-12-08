%include "pet.inc"

; ----- save file ----
; 20 bytes, 5 dwords: magic 'TAMA', fullness, energy, happiness, timestamp
%define SAVE_MAGIC         'TAMA'
%define SAVE_SIZE          20

; ----- offline aging ----
%define OFFLINE_SECS_PER_TICK  60   ; one state_tick per 60 s the game was closed
%define OFFLINE_MAX_TICKS      30   ; cap: at most 30 ticks however long it was closed

extern pet, state_tick              ; state.asm
extern io_wall_time                 ; io.asm: seconds since 1 Jan 1970

; file calls go through the C runtime that MinGW links (C names get a _ on win32)
%ifidn __OUTPUT_FORMAT__, win32
  %define c_fopen  _fopen
  %define c_fread  _fread
  %define c_fwrite _fwrite
  %define c_fclose _fclose
%else
  %define c_fopen  fopen
  %define c_fread  fread
  %define c_fwrite fwrite
  %define c_fclose fclose
%endif
extern c_fopen, c_fread, c_fwrite, c_fclose


%macro CFUNC 1
    global %1
  %ifidn __OUTPUT_FORMAT__, win32
    global _%1
_%1:
  %endif
%1:
%endmacro

segment .data
CFUNC save_default_name
       db "saves/tamagotchi.sav", 0
mode_wb         db "wb", 0
mode_rb         db "rb", 0

segment .bss
save_buf        resd 5              ; magic, fullness, energy, happiness, timestamp

segment .text


; int save_age_pet(int elapsed_seconds)
; Runs state_tick once per full 60 s the game was closed, at most 30 times.
; A negative time (clock moved back) counts as 0. Returns the ticks run.
CFUNC save_age_pet
        push    ebx
        push    esi
        mov     eax, [esp+12]       ; EAX = elapsed seconds (signed)
        test    eax, eax
        jge     .not_negative
        xor     eax, eax
.not_negative:
        xor     edx, edx
        mov     ecx, OFFLINE_SECS_PER_TICK
        div     ecx                 ; EAX = full ticks while closed
        cmp     eax, OFFLINE_MAX_TICKS
        jbe     .capped
        mov     eax, OFFLINE_MAX_TICKS
.capped:
        mov     ebx, eax            ; EBX = ticks left to run
        mov     esi, eax            ; ESI = total, returned at the end
.loop:
        test    ebx, ebx
        jz      .done
        call    state_tick          ; same decay as in the game, clamped at 0
        dec     ebx
        jmp     .loop
.done:
        mov     eax, esi
        pop     esi
        pop     ebx
        ret


; int save_write(char *filename)
; Writes the pet's stats and the current time. Call when the game closes.
; Returns 1 if the file was written, 0 if not.
CFUNC save_write
        push    ebx
        push    esi
        mov     ebx, [esp+12]       ; EBX = filename

        mov     dword [save_buf], SAVE_MAGIC
        mov     eax, [pet+PET_FULLNESS]
        mov     [save_buf+4], eax
        mov     eax, [pet+PET_ENERGY]
        mov     [save_buf+8], eax
        mov     eax, [pet+PET_HAPPINESS]
        mov     [save_buf+12], eax
        call    io_wall_time
        mov     [save_buf+16], eax

        push    mode_wb
        push    ebx
        call    c_fopen             ; EAX = FILE* or 0
        add     esp, 8
        test    eax, eax
        jz      .fail
        mov     ebx, eax            ; EBX = FILE*

        push    ebx
        push    1
        push    SAVE_SIZE
        push    save_buf
        call    c_fwrite            ; fwrite(buf, 20, 1, f)
        add     esp, 16
        mov     esi, eax            ; ESI = records written

        push    ebx
        call    c_fclose
        add     esp, 4

        cmp     esi, 1
        jne     .fail
        mov     eax, 1
        jmp     .done
.fail:
        xor     eax, eax
.done:
        pop     esi
        pop     ebx
        ret


; int save_load(char *filename)
; Reads the save into pet and ages it for the time the game was closed.
; Call on startup, after state_init. Returns 1 if loaded, 0 if there is no
; valid save (pet keeps the stats from state_init).
CFUNC save_load
        push    ebx
        mov     ebx, [esp+8]        ; EBX = filename

        push    mode_rb
        push    ebx
        call    c_fopen
        add     esp, 8
        test    eax, eax
        jz      .fail               ; no save file yet
        mov     ebx, eax            ; EBX = FILE*

        push    ebx
        push    1
        push    SAVE_SIZE
        push    save_buf
        call    c_fread             ; fread(buf, 20, 1, f)
        add     esp, 16
        push    eax                 ; keep records read across fclose
        push    ebx
        call    c_fclose
        add     esp, 4
        pop     eax
        cmp     eax, 1
        jne     .fail               ; file too short

        cmp     dword [save_buf], SAVE_MAGIC
        jne     .fail               ; not a save file
        cmp     dword [save_buf+4], STAT_MAX
        ja      .fail               ; unsigned: also catches < 0
        cmp     dword [save_buf+8], STAT_MAX
        ja      .fail
        cmp     dword [save_buf+12], STAT_MAX
        ja      .fail

        mov     eax, [save_buf+4]
        mov     [pet+PET_FULLNESS], eax
        mov     eax, [save_buf+8]
        mov     [pet+PET_ENERGY], eax
        mov     eax, [save_buf+12]
        mov     [pet+PET_HAPPINESS], eax

        call    io_wall_time
        sub     eax, [save_buf+16]  ; EAX = seconds the game was closed
        push    eax
        call    save_age_pet
        add     esp, 4

        mov     eax, 1
        jmp     .done
.fail:
        xor     eax, eax
.done:
        pop     ebx
        ret
