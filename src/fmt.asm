; fmt.asm - Number to text (decimal) so values can be printed
;
; int fmt_uint(unsigned value, char *buf)
; int fmt_int(int value, char *buf)
;
; Both write the decimal digits of value into buf, add a 0 byte at the end,
; and return the number of characters written (not counting the 0 byte).
; buf must have room for FMT_UINT_BUF bytes (fmt_uint) or FMT_INT_BUF bytes
; (fmt_int), see below. Neither routine looks at pet.inc or any Win32 call.
;
; cdecl: arguments on the stack, result in EAX, EBX/ESI/EDI/EBP unchanged.

%define FMT_UINT_BUF  11            ; "4294967295" is 10 digits + the 0 byte
%define FMT_INT_BUF   12            ; "-2147483648" is 11 characters + the 0 byte

%macro CFUNC 1
    global %1
  %ifidn __OUTPUT_FORMAT__, win32
    global _%1
_%1:
  %endif
%1:
%endmacro

segment .text

; int fmt_uint(unsigned value, char *buf)
; Divides by 10 again and again. Each remainder is the next digit, but the
; digits come out last-first, so they are pushed on the stack and then popped
; back off to write them in the right order.
CFUNC fmt_uint
        push    ebx
        push    edi
        mov     eax, [esp+12]       ; EAX = value
        mov     edi, [esp+16]       ; EDI = buf
        mov     ebx, 10             ; divisor
        xor     ecx, ecx            ; ECX = number of digits so far
.divide:
        xor     edx, edx            ; EDX:EAX = 0:value (unsigned divide)
        div     ebx                 ; EAX = value / 10, EDX = value % 10
        add     edx, '0'            ; remainder -> ASCII digit
        push    edx
        inc     ecx
        test    eax, eax
        jnz     .divide             ; do-while, so 0 still gives one digit "0"

        mov     eax, ecx            ; return value = number of digits
.emit:
        pop     edx                 ; first pop is the most significant digit
        mov     [edi], dl
        inc     edi
        dec     ecx
        jnz     .emit
        mov     byte [edi], 0       ; end of string
        pop     edi
        pop     ebx
        ret

; int fmt_int(int value, char *buf)
; Same as fmt_uint, with a leading '-' for negative numbers. neg on the
; smallest int (-2147483648) leaves 0x80000000, which fmt_uint reads as the
; unsigned number 2147483648, so that case needs no special handling.
CFUNC fmt_int
        mov     eax, [esp+4]        ; EAX = value
        mov     ecx, [esp+8]        ; ECX = buf
        xor     edx, edx            ; EDX = extra characters (the '-')
        test    eax, eax
        jns     .go
        mov     byte [ecx], '-'
        inc     ecx                 ; digits go after the sign
        neg     eax                 ; magnitude, as an unsigned number
        mov     edx, 1
.go:
        push    edx                 ; fmt_uint changes EDX, so keep it
        push    ecx                 ; buf
        push    eax                 ; value
        call    fmt_uint
        add     esp, 8
        pop     edx
        add     eax, edx            ; count the '-' too
        ret
        