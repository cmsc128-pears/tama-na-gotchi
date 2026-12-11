%include "pet.inc"                              ; bring in the shared pet layout and constants

; ----- save file ----
; 20 bytes, 5 dwords: magic 'TAMA', fullness, energy, happiness, timestamp
%define SAVE_MAGIC         'TAMA'               ; 4 letters at the start that mark our save file
%define SAVE_SIZE          20                   ; the save file is 20 bytes long

; ----- offline aging ----
%define OFFLINE_SECS_PER_TICK  60               ; one state_tick per 60 s the game was closed
%define OFFLINE_MAX_TICKS      30               ; cap: at most 30 ticks however long it was closed

extern pet, state_tick                          ; state.asm: the pet's stats and the decay function
extern io_wall_time                             ; io.asm: seconds since 1 Jan 1970

; file calls go through the C runtime that MinGW links (C names get a _ on win32)
%ifidn __OUTPUT_FORMAT__, win32                 ; when building for Windows...
  %define c_fopen  _fopen                  
  %define c_fread  _fread                       
  %define c_fwrite _fwrite                     
  %define c_fclose _fclose                     

%else                                           ; when building for Linux...
  %define c_fopen  fopen                        
  %define c_fread  fread                       
  %define c_fwrite fwrite                       
  %define c_fclose fclose                       
%endif                                 
extern c_fopen, c_fread, c_fwrite, c_fclose     ; these file functions live in the C library


%macro CFUNC 1                                  ; start of a helper that makes a label callable from C
    global %1                                   ; make the name visible to other files
  %ifidn __OUTPUT_FORMAT__, win32               ; only when building for Windows...
    global _%1                          
_%1:                                            ; the Windows-style label (C on Windows adds _)
  %endif                                
%1:                                             ; the normal label itself
%endmacro                               

segment .data                           
CFUNC save_default_name                         ; the default save file path, visible to C
       db "saves/tamagotchi.sav", 0             
mode_wb         db "wb", 0                      ; fopen mode: write, binary
mode_rb         db "rb", 0                      ; fopen mode: read, binary

segment .bss                            
save_buf        resd 5                          ; magic, fullness, energy, happiness, timestamp

segment .text                                   


; int save_age_pet(int elapsed_seconds)
; Runs state_tick once per full 60 s the game was closed, at most 30 times.
; A negative time (clock moved back) counts as 0. Returns the ticks run.
CFUNC save_age_pet                     
        push    ebx                             ; save EBX
        push    esi                             ; save ESI
        mov     eax, [esp+12]                   ; EAX = elapsed seconds (signed)
        test    eax, eax                        ; check if the time is negative
        jge     .not_negative                   
        xor     eax, eax                        ; negative (clock went back): treat it as 0

.not_negative:                          
        xor     edx, edx                        ; EDX = 0, needed before an unsigned divide
        mov     ecx, OFFLINE_SECS_PER_TICK      ; ECX = 60
        div     ecx                             ; EAX = full ticks while closed (seconds / 60)
        cmp     eax, OFFLINE_MAX_TICKS          ; compare the ticks with the cap of 30
        jbe     .capped                         
        mov     eax, OFFLINE_MAX_TICKS          ; more than 30: use 30 instead

.capped:                              
        mov     ebx, eax                        ; EBX = ticks left to run
        mov     esi, eax                        ; ESI = total, returned at the end

.loop:                                  
        test    ebx, ebx                        ; check if any ticks are left
        jz      .done                           
        call    state_tick                      ; same decay as in the game, clamped at 0
        dec     ebx                                     
        jmp     .loop                   

.done:                                 
        mov     eax, esi                        ; return the total ticks run
        pop     esi                             ; put back the caller's ESI
        pop     ebx                             ; put back the caller's EBX
        ret                             


; int save_write(char *filename)
; Writes the pet's stats and the current time. Call when the game closes.
; Returns 1 if the file was written, 0 if not.
CFUNC save_write                        
        push    ebx                             ; save EBX
        push    esi                             ; save ESI
        mov     ebx, [esp+12]                   ; EBX = filename

        mov     dword [save_buf], SAVE_MAGIC    ; slot 1: the 'TAMA' marker
        mov     eax, [pet+PET_FULLNESS]         ; EAX = the pet's fullness
        mov     [save_buf+4], eax               ; slot 2: fullness
        mov     eax, [pet+PET_ENERGY]           ; EAX = the pet's energy
        mov     [save_buf+8], eax               ; slot 3: energy
        mov     eax, [pet+PET_HAPPINESS]        ; EAX = the pet's happiness
        mov     [save_buf+12], eax              ; slot 4: happiness
        call    io_wall_time                    ; EAX = the current time in seconds
        mov     [save_buf+16], eax              ; slot 5: the time we saved

        push    mode_wb                         ; argument 2: "wb" (write, binary)
        push    ebx                             ; argument 1: the filename
        call    c_fopen                         ; EAX = FILE* or 0
        add     esp, 8                          ; remove the 2 arguments from the stack
        test    eax, eax                        ; check if the file opened
        jz      .fail                 
        mov     ebx, eax                        ; EBX = FILE*

        push    ebx                             ; argument 4: the file
        push    1                               ; argument 3: write 1 record
        push    SAVE_SIZE                       ; argument 2: the record is 20 bytes
        push    save_buf                        ; argument 1: the data to write
        call    c_fwrite                        ; fwrite(buf, 20, 1, f)
        add     esp, 16                         ; remove the 4 arguments from the stack
        mov     esi, eax                        ; ESI = records written

        push    ebx                             ; argument: the file
        call    c_fclose                        ; close the file so the data is really saved
        add     esp, 4                          ; remove the argument from the stack

        cmp     esi, 1                          ; check if 1 record was written
        jne     .fail                           
        mov     eax, 1                          ; yes: return 1 (success)
        jmp     .done                          

.fail:                                          
        xor     eax, eax                        ; return 0 (failure)

.done:                                  
        pop     esi                             ; put back the caller's ESI
        pop     ebx                             ; put back the caller's EBX
        ret                                  


; int save_load(char *filename)
; Reads the save into pet and ages it for the time the game was closed.
; Call on startup, after state_init. Returns 1 if loaded, 0 if there is no
; valid save (pet keeps the stats from state_init).
CFUNC save_load                        
        push    ebx                             ; save EBX
        mov     ebx, [esp+8]                    ; EBX = filename

        push    mode_rb                         ; argument 2: "rb" (read, binary)
        push    ebx                             ; argument 1: the filename
        call    c_fopen                         ; EAX = FILE* or 0
        add     esp, 8                          ; remove the 2 arguments from the stack
        test    eax, eax                        ; check if the file opened
        jz      .fail                           ; no save file yet
        mov     ebx, eax                        ; EBX = FILE*

        push    ebx                             ; argument 4: the file
        push    1                               ; argument 3: read 1 record
        push    SAVE_SIZE                       ; argument 2: the record is 20 bytes
        push    save_buf                        ; argument 1: where to put the data
        call    c_fread                         ; fread(buf, 20, 1, f)
        add     esp, 16                         ; remove the 4 arguments from the stack
        push    eax                             ; keep records read across fclose
        push    ebx                             ; argument: the file
        call    c_fclose                        ; close the file, we are done reading
        add     esp, 4                          ; remove the argument from the stack
        pop     eax                             ; EAX = records read (saved before fclose)
        cmp     eax, 1                          ; check if 1 record was read
        jne     .fail                           

        cmp     dword [save_buf], SAVE_MAGIC    ; check if file starts with 'TAMA'
        jne     .fail                           
        cmp     dword [save_buf+4], STAT_MAX    ; check if fullness above the max
        ja      .fail                           
        cmp     dword [save_buf+8], STAT_MAX    ; check if energy above the max
        ja      .fail                           
        cmp     dword [save_buf+12], STAT_MAX   ; check if happiness above the max?
        ja      .fail                          

        mov     eax, [save_buf+4]               ; EAX = saved fullness
        mov     [pet+PET_FULLNESS], eax         ; copy it into the pet
        mov     eax, [save_buf+8]               ; EAX = saved energy
        mov     [pet+PET_ENERGY], eax           ; copy it into the pet
        mov     eax, [save_buf+12]              ; EAX = saved happiness
        mov     [pet+PET_HAPPINESS], eax        ; copy it into the pet

        call    io_wall_time                    ; EAX = the time now in seconds
        sub     eax, [save_buf+16]              ; EAX = seconds the game was closed
        push    eax                             ; argument: seconds away
        call    save_age_pet                    ; age the pet for the time it was closed
        add     esp, 4                          ; remove the argument from the stack

        mov     eax, 1                          ; return 1 (loaded)
        jmp     .done                   
.fail:                                          
        xor     eax, eax                        ; return 0 (pet keeps its starting stats)
.done:                                  
        pop     ebx                             ; put back the caller's EBX
        ret                             
