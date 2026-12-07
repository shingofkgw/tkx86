; ============================================================
;  Sample P2 : Moving dot
;  A yellow dot moves left to right and draws a wave.
;  At the right edge: clear the screen and start again.
;
;  The wave is a "spring":   V = V - (Y - CENTER) / 10
;                            Y = Y + V
;  Y is the row x 100 (Y = 1700 means row 17), so no decimals are needed.
;
;  nasm -f bin sp2.asm -o sp2.bin   (loaded at 5000:0000)
; ============================================================
        cpu     8086
        org     0

WAIT_TICKS  equ 2               ; 18.2 ticks = 1 s  ->  about 9 steps / s
CENTER      equ 1200            ; row 12
START_Y     equ 1700            ; start at row 17 (bottom of the wave)

start:
        push    cs
        pop     ds

again:
        mov     ax, 0003h       ; 80x25 text, clear screen
        int     10h
        mov     ah, 01h         ; hide the cursor
        mov     cx, 2000h
        int     10h

        mov     ax, 0B800h      ; ES = text screen
        mov     es, ax
        mov     si, msg         ; "To quit [Esc]" at top left
        mov     di, 0
        mov     ah, 07h         ;   white
.text:  lodsb
        or      al, al
        jz      .init
        stosw                   ;   [ES:DI] = char + color
        jmp     .text

.init:  mov     word [x], 0     ; X = 0
        mov     word [y], START_Y
        mov     word [v], 0     ; V = 0

step:
        ; ---- draw the dot at (X, Y/100) ----
        mov     ax, 0B800h
        mov     es, ax
        mov     ax, [y]         ; row = Y / 100
        mov     bl, 100
        div     bl              ;   AL = row
        mov     bl, 80          ; DI = (row * 80 + X) * 2
        mul     bl
        add     ax, [x]
        shl     ax, 1
        mov     di, ax
        mov     ax, 0E07h       ; yellow (0Eh), dot (07h)
        mov     [es:di], ax

        ; ---- V = V - (Y - CENTER) / 10 ----
        mov     ax, [y]
        sub     ax, CENTER
        cwd
        mov     bx, 10
        idiv    bx
        sub     [v], ax

        ; ---- Y = Y + V ----
        mov     ax, [v]
        add     [y], ax

        ; ---- wait WAIT_TICKS (and look for Esc) ----
        mov     ax, 0040h       ; BIOS timer count is at 0040:006C
        mov     es, ax
        mov     bx, [es:006Ch]
.wait:  mov     ah, 01h         ; key pressed?
        int     16h
        jz      .tick
        mov     ah, 00h
        int     16h
        cmp     al, 27          ; Esc -> quit
        je      quit
.tick:  hlt                     ; rest until the next interrupt
        mov     ax, [es:006Ch]
        sub     ax, bx
        cmp     ax, WAIT_TICKS
        jb      .wait

        ; ---- X = X + 1, right edge -> again ----
        inc     word [x]
        cmp     word [x], 80
        jb      step
        jmp     again

quit:
        mov     ax, 0003h       ; normal screen (cursor back)
        int     10h
        int     20h             ; back to TKx86

msg     db      'To quit [Esc]', 0
x       dw      0
y       dw      0
v       dw      0
