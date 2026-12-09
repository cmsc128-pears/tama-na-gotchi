; =============================================================================
; asm_io.asm - minimal print/read routines (replacement for the lab asm_io)
;
; Same names and register rules as the course library:
;   print_int     print EAX as a signed decimal number
;   print_char    print the character in AL
;   print_string  print the 0-terminated string whose address is in EAX
;   print_nl      print a newline
;   read_int      read a number, returned in EAX
;   read_char     read one character, returned in EAX (-1 at end of input)
; All registers are kept except EAX for the two read routines.
; Uses the C library that MinGW already links in (printf, putchar, ...).
; =============================================================================

extern _printf, _putchar, _getchar, _scanf, _fflush

segment .data
int_format      db "%d", 0

segment .text
global print_int, print_char, print_string, print_nl, read_int, read_char

print_int:
        pusha
        push    eax
        push    int_format
        call    _printf
        add     esp, 8
        popa
        ret

print_char:
        pusha
        movzx   eax, al
        push    eax
        call    _putchar
        add     esp, 4
        popa
        ret

print_string:
        pusha
        mov     esi, eax
.next:
        movzx   eax, byte [esi]
        test    eax, eax
        jz      .done
        push    eax
        call    _putchar
        add     esp, 4
        inc     esi
        jmp     .next
.done:
        popa
        ret

print_nl:
        pusha
        push    10
        call    _putchar
        add     esp, 4
        popa
        ret

read_int:
        push    ecx
        push    edx
        push    0
        call    _fflush             ; show any prompt first
        add     esp, 4
        sub     esp, 4              ; local int
        push    esp                 ; address of the local
        push    int_format
        call    _scanf
        add     esp, 8
        mov     eax, [esp]
        add     esp, 4
        pop     edx
        pop     ecx
        ret

read_char:
        push    ecx
        push    edx
        push    0
        call    _fflush             ; show the menu prompt before waiting
        add     esp, 4
        call    _getchar
        pop     edx
        pop     ecx
        ret