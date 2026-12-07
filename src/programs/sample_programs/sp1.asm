; ============================================================
;  Sample P1 : Hello World
;  Write text on the screen, wait for Esc, return.
;
;  nasm -f bin sp1.asm -o sp1.bin   (loaded at 5000:0000)
; ============================================================
        cpu     8086
        org     0

start:
        push    cs              ; DS = this program
        pop     ds

        mov     ax, 0003h       ; SCREEN: 80x25 text, clear
        int     10h

        mov     si, msg         ; PRINT msg
next:   lodsb                   ;   AL = next char
        or      al, al          ;   0 = end of text
        jz      waitkey
        mov     ah, 0Eh         ;   BIOS: write one char
        int     10h
        jmp     next

waitkey:
        mov     ah, 00h         ; wait for a key
        int     16h
        cmp     al, 27          ; Esc ?
        jne     waitkey
        int     20h             ; back to TKx86

msg     db      'Hello World', 13, 10
        db      'To quit [Esc]', 0
