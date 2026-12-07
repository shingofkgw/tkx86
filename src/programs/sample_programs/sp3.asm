; ============================================================
;  Sample P3 : Tower of Hanoi
;  Key input: type 1-3 (from), 1-3 (to), then Enter.
;  The top block moves at once. A move that is not allowed shows [x].
;
;  nasm -f bin sp3.asm -o sp3.bin   (loaded at 5000:0000)
; ============================================================
        cpu     8086
        org     0

; ---------- screen layout (40x25) ----------
POLE_TOP    equ 8               ; pole rows 8..11
BOTTOM      equ 11              ; lowest block row
BASE_ROW    equ 12
NUM_ROW     equ 13
IN_ROW      equ 15
IN_COL      equ 15              ; "[ ] ",1Ah," [ ]"
FROM_COL    equ IN_COL+1
TO_COL      equ IN_COL+7

start:
        push    cs
        pop     ds
        mov     ax, 0001h       ; 40x25 color text, clear
        int     10h
        mov     ax, 0B800h      ; ES = text screen
        mov     es, ax

        ; ---- fixed parts ----
        mov     dx, 0000h       ; "To quit [Esc]"
        mov     si, s_quit
        call    print
        mov     dh, BASE_ROW    ; base line
        mov     dl, 3
        mov     ax, 07C4h       ;   white, "-"
.base:  call    put
        inc     dl
        cmp     dl, 37
        jb      .base
        mov     dx, NUM_ROW*256 + 8     ; numbers under the poles
        mov     ax, 0731h               ;   "1"
.num:   call    put
        add     dl, 12
        inc     al
        cmp     al, '4'
        jb      .num
        mov     dx, IN_ROW*256 + IN_COL ; "[ ] -> [ ]"
        mov     si, s_input
        call    print

        call    draw_pegs

; ---------- key loop ----------
keyloop:
        mov     dh, IN_ROW      ; cursor in the [ ] to fill
        mov     dl, FROM_COL
        cmp     byte [src], 0
        je      .cur
        mov     dl, TO_COL
.cur:   mov     ah, 02h
        mov     bh, 0
        int     10h

        mov     ah, 00h         ; wait for a key
        int     16h
        cmp     al, 27          ; Esc
        je      quit
        cmp     al, 13          ; Enter
        je      enter
        cmp     al, '1'
        jb      keyloop
        cmp     al, '3'
        ja      keyloop

        ; ---- a number 1-3 ----
        cmp     byte [src], 0
        jne     .to
        mov     [src], al      ; first number -> left [ ]
        mov     ah, 07h
        mov     dx, IN_ROW*256 + FROM_COL
        call    put
        mov     al, ' '         ; clear right [ ] (it may show x)
        mov     dl, TO_COL
        call    put
        jmp     keyloop
.to:    cmp     byte [dst], 0
        jne     keyloop         ; both are full: wait for Enter
        mov     [dst], al        ; second number -> right [ ]
        mov     ah, 07h
        mov     dx, IN_ROW*256 + TO_COL
        call    put
        jmp     keyloop

; ---------- Enter: move the top block ----------
enter:
        cmp     byte [dst], 0    ; right [ ] empty: do nothing
        je      keyloop

        mov     al, [src]      ; BX = from peg * 4
        call    peg4
        mov     bx, ax
        mov     al, [dst]        ; SI = to peg * 4
        call    peg4
        mov     si, ax

        cmp     bx, si          ; same peg: not allowed
        je      .bad
        mov     cl, [peg+bx]    ; CL = blocks on "from"
        cmp     cl, 0           ; empty: not allowed
        je      .bad
        mov     ch, [peg+si]    ; CH = blocks on "to"
        xor     ah, ah
        mov     di, bx          ; DL = top block of "from"
        mov     al, cl
        add     di, ax
        mov     dl, [peg+di]
        cmp     ch, 0           ; "to" empty: OK
        je      .ok
        mov     di, si          ; bigger than the top of "to": not allowed
        mov     al, ch
        add     di, ax
        cmp     dl, [peg+di]
        ja      .bad

.ok:    dec     byte [peg+bx]   ; take it from "from"
        mov     di, si          ; put it on "to"
        mov     al, ch
        add     di, ax
        mov     [peg+di+1], dl
        inc     byte [peg+si]
        call    draw_pegs
        mov     al, ' '         ; clear both [ ]
        jmp     .show
.bad:   mov     al, 'x'         ; [x] -> [x]
.show:  mov     ah, 07h
        mov     dx, IN_ROW*256 + FROM_COL
        call    put
        mov     dl, TO_COL
        call    put
        mov     byte [src], 0
        mov     byte [dst], 0
        jmp     keyloop

quit:
        mov     ax, 0003h       ; back to 80x25
        int     10h
        int     20h             ; back to TKx86

; ============================================================
; peg4: AL = '1'..'3'  ->  AX = (peg number - 1) * 4   (0, 4, 8)
peg4:
        sub     al, '1'
        xor     ah, ah
        shl     ax, 1
        shl     ax, 1
        ret

; draw_pegs: draw all 3 poles and their blocks
draw_pegs:
        xor     bx, bx          ; BX = peg * 4
        mov     dl, 8           ; DL = pole column
.peg:   mov     dh, POLE_TOP    ; clear 5 columns, draw the pole
.row:   push    dx
        sub     dl, 2
        mov     ax, 0720h       ;   space
        mov     cx, 5
.clr:   call    put
        inc     dl
        loop    .clr
        pop     dx
        mov     ax, 07B3h       ;   "|"
        call    put
        inc     dh
        cmp     dh, BOTTOM+1
        jb      .row

        mov     dh, BOTTOM      ; blocks, from the bottom up
        mov     si, 1           ; SI = block 1, 2, 3
.blk:   mov     al, [peg+bx]    ; past the last block?
        xor     ah, ah
        cmp     si, ax
        ja      .next
        mov     di, bx
        add     di, si
        mov     cl, [peg+di]    ; CL = size 1..3
        xor     ch, ch
        mov     di, cx          ; color by size
        mov     ah, [color+di-1]
        mov     al, 0FEh        ; block char
        push    dx
        sub     dl, cl          ; start column = pole - size + 1
        inc     dl
        shl     cx, 1           ; width = size * 2 - 1
        dec     cx
.w:     call    put
        inc     dl
        loop    .w
        pop     dx
        dec     dh              ; next row up
        inc     si
        jmp     .blk
.next:  add     dl, 12          ; next pole
        add     bx, 4
        cmp     bx, 12
        jb      .peg
        ret

; put: AL = char, AH = color, DH = row, DL = column
put:
        push    di
        push    ax
        mov     al, dh          ; DI = (row * 40 + column) * 2
        mov     ah, 40
        mul     ah
        add     al, dl
        adc     ah, 0
        shl     ax, 1
        mov     di, ax
        pop     ax
        mov     [es:di], ax
        pop     di
        ret

; print: SI = text (ends with 0), DH = row, DL = column. White.
print:
        lodsb
        or      al, al
        jz      .end
        mov     ah, 07h
        call    put
        inc     dl
        jmp     print
.end:   ret

; ============================================================
s_quit  db      'To quit [Esc]', 0
s_input db      '[ ] ', 1Ah, ' [ ]', 0
color   db      0Eh, 09h, 0Ch   ; size 1 yellow, 2 blue, 3 red
src     db      0               ; '1'..'3', 0 = empty
dst     db      0
; each peg: number of blocks, then sizes from the bottom (1 small .. 3 big)
peg     db      3, 3, 2, 1      ; peg 1 (all blocks at start)
        db      0, 0, 0, 0      ; peg 2
        db      0, 0, 0, 0      ; peg 3
