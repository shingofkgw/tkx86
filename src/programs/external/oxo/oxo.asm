; ============================================================
;  OXO  -  TKx86 External sample
;  Noughts and crosses on a 35x16 dot screen.
;  Based on OXO (1952, EDSAC, Cambridge) by A. S. Douglas.
;
;  nasm -f bin oxo.asm -o oxo.bin
;  Loaded at 5000:0000, returns with INT 20h.
;
;  Test builds:
;    -DTESTSTAT : computer vs random player, many games, no wait.
;                 Shows the counts and returns (computer must never lose).
;    -DTESTSTAT -DTESTSELF : computer vs computer (all games must be draws).
; ============================================================
        cpu     8086
        org     0

; ---------- tuning table ----------
BLINK_TICKS     equ 9           ; blink half period (18.2 ticks = 1 s)
THINK_TICKS     equ 18          ; computer waits this long before moving
%ifndef STAT_GAMES
STAT_GAMES      equ 2000        ; games for -DTESTSTAT
%endif

; ---------- screen layout ----------
SCR_ROW         equ 2           ; dot screen top row
SCR_COL         equ 22          ; dot screen left column
DOTS_W          equ 35
DOTS_H          equ 16
GUIDE_ROW       equ 20
GUIDE_COL       equ 29

CH_ON           equ 80h         ; lit dot (own font)
CH_OFF          equ 81h         ; dark dot (own font)
AT_ON           equ 0Ah         ; bright green
AT_OFF          equ 02h         ; dark green
AT_GUIDE        equ 02h         ; dark green

MK_O            equ 1
MK_X            equ 2

; ============================================================
start:
        push    cs
        pop     ds
        mov     [save_sp], sp
        cld
        sti

        mov     ah, 0Fh                 ; save video mode
        int     10h
        mov     [save_mode], al
        mov     ah, 03h                 ; save cursor shape
        mov     bh, 0
        int     10h
        mov     [save_curs], cx

        mov     ax, 0003h               ; 80x25 text
        int     10h
        push    cs
        pop     es
        mov     ax, 1100h               ; load 2 own chars
        mov     bp, font
        mov     cx, 2
        mov     dx, CH_ON
        mov     bx, 1000h               ; 16 bytes/char, block 0
        int     10h
        mov     ah, 01h                 ; hide cursor
        mov     cx, 2000h
        int     10h

        mov     ax, 0B800h
        mov     es, ax

        call    get_tick                ; random seed
        mov     [seed], ax

%ifdef TESTSTAT
        jmp     stat_test
%endif
        call    draw_guide
        mov     byte [first], 0         ; 0 = computer first

; ---------- one game ----------
new_game:
        mov     di, board
        mov     cx, 9
        xor     al, al
.clr:   mov     [di], al
        inc     di
        loop    .clr
        mov     byte [empties], 9
        call    draw_dots

        ; first player has O
        mov     byte [comp_mk], MK_O
        mov     byte [user_mk], MK_X
        cmp     byte [first], 0
        je      .cf
        mov     byte [comp_mk], MK_X
        mov     byte [user_mk], MK_O
        jmp     user_turn
.cf:
comp_turn:
        call    get_tick
        mov     [t0], ax
        call    comp_choose             ; AX = cell
        mov     [comp_cell], al
.wait:  call    poll_key                ; keys while thinking: only Esc
        call    get_tick
        sub     ax, [t0]
        cmp     ax, THINK_TICKS
        jb      .wait
        mov     al, [comp_cell]
        xor     ah, ah
        mov     si, ax
        mov     bl, [comp_mk]
        mov     [board+si], bl
        mov     al, bl
        mov     dl, CH_ON
        call    draw_mark
        mov     bl, [comp_mk]
        call    check_win
        test    al, al
        jnz     game_over
        dec     byte [empties]
        jz      game_over

user_turn:
        mov     byte [sel], 0FFh        ; nothing selected
.loop:  call    poll_key
        jz      .blink
        cmp     al, 0Dh
        je      .ok
        cmp     al, ' '
        je      .ok
        cmp     al, '1'
        jb      .blink
        cmp     al, '9'
        ja      .blink
        ; key k -> cell 9-k  (9 8 7 / 6 5 4 / 3 2 1)
        mov     ah, '9'
        sub     ah, al
        mov     al, ah
        xor     ah, ah
        mov     si, ax
        cmp     byte [board+si], 0
        jne     .blink
        cmp     al, [sel]
        je      .blink
        push    ax
        call    erase_sel
        pop     ax
        mov     [sel], al
        mov     byte [phase], 1
        call    draw_sel
        call    get_tick
        mov     [t0], ax
        jmp     .loop
.blink: cmp     byte [sel], 0FFh
        je      .idle
        call    get_tick
        sub     ax, [t0]
        cmp     ax, BLINK_TICKS
        jb      .idle
        add     [t0], ax
        xor     byte [phase], 1
        call    draw_sel
.idle:  hlt
        jmp     .loop
.ok:    cmp     byte [sel], 0FFh
        je      .loop
        mov     byte [phase], 1
        call    draw_sel
        mov     al, [sel]
        xor     ah, ah
        mov     si, ax
        mov     bl, [user_mk]
        mov     [board+si], bl
        call    check_win
        test    al, al
        jnz     game_over
        dec     byte [empties]
        jz      game_over
        jmp     comp_turn

; ---------- board stays; Enter / Space -> next game ----------
game_over:
.w:     call    poll_key
        jz      .h
        cmp     al, 0Dh
        je      .next
        cmp     al, ' '
        je      .next
.h:     hlt
        jmp     .w
.next:  xor     byte [first], 1
        jmp     new_game

; ============================================================
;  Keys
; ============================================================
; poll_key: ZF=1 no key. ZF=0 AL = ascii. Esc exits the program.
poll_key:
        mov     ah, 01h
        int     16h
        jz      .none
        mov     ah, 00h
        int     16h
        cmp     al, 1Bh
        je      quit
        or      ah, 1                   ; ZF=0
.none:  ret

quit:
        mov     sp, [save_sp]
        mov     ah, 00h                 ; back to the saved mode (ROM font)
        mov     al, [save_mode]
        int     10h
        mov     ah, 01h
        mov     cx, [save_curs]
        int     10h
        int     20h

; ============================================================
;  Computer move  (never loses; random among equal best moves)
; ============================================================
; out AX = cell 0..8
comp_choose:
        call    get_tick                ; stir the dice with human timing
        xor     [seed], ax
        cmp     byte [empties], 9
        jne     .search
        mov     al, 9
        call    random
        ret
.search:
        mov     dx, -1000               ; best score
        xor     si, si
.l1:    mov     word [score_tab+si], -2000
        push    si
        shr     si, 1
        cmp     byte [board+si], 0
        jne     .n1
        mov     bl, [comp_mk]
        mov     cl, [empties]
        xor     ch, ch
        call    try_move                ; AX = score for computer
        pop     si
        push    si
        mov     [score_tab+si], ax
        cmp     ax, dx
        jle     .n1
        mov     dx, ax
.n1:    pop     si
        add     si, 2
        cmp     si, 18
        jb      .l1
        ; count candidates
        xor     si, si
        xor     cl, cl
.l2:    cmp     [score_tab+si], dx
        jne     .n2
        inc     cl
.n2:    add     si, 2
        cmp     si, 18
        jb      .l2
        mov     al, cl
        call    random                  ; AL = 0..count-1
        mov     cl, al
        xor     si, si
.l3:    cmp     [score_tab+si], dx
        jne     .n3
        test    cl, cl
        jz      .got
        dec     cl
.n3:    add     si, 2
        jmp     .l3
.got:   mov     ax, si
        shr     ax, 1
        ret

; try_move: place BL at cell SI (empty), CX = empties before the move.
; out AX = score for the player BL. Board is restored.
try_move:
        mov     [board+si], bl
        call    check_win
        test    al, al
        jz      .nw
        mov     ax, 100
        add     ax, cx                  ; sooner win = higher
        jmp     .done
.nw:    xor     ax, ax
        cmp     cx, 1
        je      .done                   ; board full: draw
        xor     bl, 3
        dec     cx
        call    search
        inc     cx
        xor     bl, 3
        neg     ax
.done:  mov     byte [board+si], 0
        ret

; search: BL = side to move, CX = empties. out AX = best score for BL.
search:
        push    dx
        push    si
        mov     dx, -1000
        xor     si, si
.l:     cmp     byte [board+si], 0
        jne     .n
        call    try_move
        cmp     ax, dx
        jle     .n
        mov     dx, ax
.n:     inc     si
        cmp     si, 9
        jb      .l
        mov     ax, dx
        pop     si
        pop     dx
        ret

; check_win: BL = mark. out AL = 1 if three in a row.
check_win:
        push    si
        push    di
        push    cx
        mov     di, lines
        mov     cx, 8
.l:     mov     al, [di]
        cbw
        mov     si, ax
        cmp     [board+si], bl
        jne     .n
        mov     al, [di+1]
        cbw
        mov     si, ax
        cmp     [board+si], bl
        jne     .n
        mov     al, [di+2]
        cbw
        mov     si, ax
        cmp     [board+si], bl
        jne     .n
        mov     al, 1
        jmp     .out
.n:     add     di, 3
        loop    .l
        xor     al, al
.out:   pop     cx
        pop     di
        pop     si
        ret

; random: AL = n (1..255). out AX = 0..n-1
random:
        push    bx
        push    dx
        mov     bl, al
        mov     ax, [seed]
        mov     dx, 25173
        mul     dx
        add     ax, 13849
        mov     [seed], ax
        mov     al, ah
        xor     ah, ah
        div     bl
        mov     al, ah
        xor     ah, ah
        pop     dx
        pop     bx
        ret

get_tick:
        push    ds
        xor     ax, ax
        mov     ds, ax
        mov     ax, [046Ch]
        pop     ds
        ret

; ============================================================
;  Drawing (ES = B800)
; ============================================================
; dot_addr: BL = x, BH = y  ->  DI
dot_addr:
        push    ax
        mov     al, bh
        add     al, SCR_ROW
        mov     ah, 80
        mul     ah
        add     al, bl
        adc     ah, 0
        add     ax, SCR_COL
        shl     ax, 1
        mov     di, ax
        pop     ax
        ret

; put_dot: BL = x, BH = y, DL = CH_ON / CH_OFF
put_dot:
        push    ax
        call    dot_addr
        mov     al, dl
        mov     ah, AT_ON
        cmp     dl, CH_ON
        je      .p
        mov     ah, AT_OFF
.p:     mov     [es:di], ax
        pop     ax
        ret

; draw_dots: dark screen, then the grid
draw_dots:
        mov     bh, 0
.r:     mov     bl, 0
.c:     mov     dl, CH_OFF
        call    put_dot
        inc     bl
        cmp     bl, DOTS_W
        jb      .c
        inc     bh
        cmp     bh, DOTS_H
        jb      .r
        mov     dl, CH_ON
        mov     bh, 0                   ; vertical lines, 2 dots wide
.v:     mov     bl, 11
        call    put_dot
        inc     bl
        call    put_dot
        mov     bl, 22
        call    put_dot
        inc     bl
        call    put_dot
        inc     bh
        cmp     bh, DOTS_H
        jb      .v
        mov     bl, 2                   ; horizontal lines
.h:     mov     bh, 5
        call    put_dot
        mov     bh, 10
        call    put_dot
        inc     bl
        cmp     bl, 33
        jb      .h
        ret

; draw_mark: SI = cell, AL = MK_O / MK_X, DL = CH_ON / CH_OFF
; only the dots of the mark are written.
draw_mark:
        push    ax
        push    bx
        push    cx
        push    si
        push    bp
        mov     bp, pat_o
        cmp     al, MK_O
        je      .p
        mov     bp, pat_x
.p:     mov     ax, si                  ; row = cell/3, col = cell%3
        mov     cl, 3
        div     cl
        mov     cl, ah
        mov     bh, al                  ; y0 = 1 + row*5
        mov     al, 5
        mul     bh
        inc     al
        mov     bh, al
        mov     al, 11                  ; x0 = 4 + col*11
        mul     cl
        add     al, 4
        mov     cl, al
        mov     ch, 4                   ; 4 rows
.row:   mov     ah, [ds:bp]
        inc     bp
        mov     bl, cl
        mov     al, 10h
.col:   test    ah, al
        jz      .skip
        call    put_dot
.skip:  inc     bl
        shr     al, 1
        jnz     .col
        inc     bh
        dec     ch
        jnz     .row
        pop     bp
        pop     si
        pop     cx
        pop     bx
        pop     ax
        ret

; draw_sel: draw user mark at [sel], lit or dark by [phase]
draw_sel:
        mov     al, [sel]
        xor     ah, ah
        mov     si, ax
        mov     al, [user_mk]
        mov     dl, CH_ON
        cmp     byte [phase], 0
        jne     .d
        mov     dl, CH_OFF
.d:     jmp     draw_mark

erase_sel:
        cmp     byte [sel], 0FFh
        je      .r
        mov     byte [phase], 0
        jmp     draw_sel
.r:     ret

draw_guide:
        mov     si, guide
        mov     bh, GUIDE_ROW
.line:  mov     al, bh
        mov     ah, 80
        mul     ah
        add     ax, GUIDE_COL
        shl     ax, 1
        mov     di, ax
        mov     ah, AT_GUIDE
.ch:    lodsb
        test    al, al
        jz      .eol
        stosw
        jmp     .ch
.eol:   inc     bh
        cmp     byte [si], 0FFh
        jne     .line
        ret

; ============================================================
;  -DTESTSTAT : computer vs random player
; ============================================================
%ifdef TESTSTAT
stat_test:
        mov     word [games], 0
.game:  mov     di, board
        mov     cx, 9
        xor     al, al
.clr:   mov     [di], al
        inc     di
        loop    .clr
        mov     byte [empties], 9
        mov     al, [games]
        and     al, 1
        mov     [first], al
        mov     byte [comp_mk], MK_O
        mov     byte [user_mk], MK_X
        test    al, al
        jz      .comp
        mov     byte [comp_mk], MK_X
        mov     byte [user_mk], MK_O
        jmp     .user
.comp:  call    comp_choose
        mov     si, ax
        mov     bl, [comp_mk]
        mov     [board+si], bl
        call    check_win
        test    al, al
        jnz     .cwin
        dec     byte [empties]
        jz      .draw
.user:
%ifdef TESTSELF
        mov     al, [comp_mk]           ; other side also plays perfectly
        xchg    al, [user_mk]
        mov     [comp_mk], al
        call    comp_choose
        mov     si, ax
        mov     al, [comp_mk]
        xchg    al, [user_mk]
        mov     [comp_mk], al
        jmp     .fg
%endif
        mov     al, [empties]           ; random empty cell
        call    random
        mov     cl, al
        xor     si, si
.f:     cmp     byte [board+si], 0
        jne     .fn
        test    cl, cl
        jz      .fg
        dec     cl
.fn:    inc     si
        jmp     .f
.fg:    mov     bl, [user_mk]
        mov     [board+si], bl
        call    check_win
        test    al, al
        jnz     .uwin
        dec     byte [empties]
        jz      .draw
        jmp     .comp
.cwin:  inc     word [n_cwin]
        jmp     .end
.uwin:  inc     word [n_uwin]
        jmp     .end
.draw:  inc     word [n_draw]
.end:   inc     word [games]
        cmp     word [games], STAT_GAMES
        jb      .game
        ; show "C:nnnnn D:nnnnn U:nnnnn"
        xor     di, di
        mov     al, 'C'
        mov     ax, [n_cwin]
        mov     bl, 'C'
        call    .show
        mov     ax, [n_draw]
        mov     bl, 'D'
        call    .show
        mov     ax, [n_uwin]
        mov     bl, 'U'
        call    .show
        mov     ah, 0                   ; wait a key, then return
        int     16h
        int     20h
.show:  push    ax
        mov     al, bl
        mov     ah, 07h
        stosw
        mov     al, ':'
        stosw
        pop     ax
        mov     cx, 5
        mov     bx, 10
        add     di, 8
        push    di
.dg:    xor     dx, dx
        div     bx
        add     dl, '0'
        mov     dh, 07h
        mov     [es:di], dx
        sub     di, 2
        loop    .dg
        pop     di
        add     di, 4
        ret
games   dw 0
n_cwin  dw 0
n_uwin  dw 0
n_draw  dw 0
%endif

; ============================================================
;  Data
; ============================================================
; dot font, 8x16 (9th column stays dark: codes are outside C0h-DFh)
font:
        db 0,0,0,0, 1Ch,3Eh,7Fh,7Fh, 7Fh,3Eh,1Ch,0, 0,0,0,0     ; lit
        db 0,0,0,0, 0,0,0,0Ch, 0Ch,0,0,0, 0,0,0,0               ; dark

; marks, 5 dots wide (bit4 = left), 4 rows
pat_x   db 11011b, 01110b, 01110b, 11011b
pat_o   db 01010b, 10001b, 10001b, 01010b

lines   db 0,1,2, 3,4,5, 6,7,8
        db 0,3,6, 1,4,7, 2,5,8
        db 0,4,8, 2,4,6

guide   db '9 8 7    [Enter]',0
        db '6 5 4',0
        db '3 2 1    To quit [Esc]',0
        db 0FFh

save_sp   dw 0
save_curs dw 0
save_mode db 0
seed      dw 0
t0        dw 0
first     db 0
comp_mk   db 0
user_mk   db 0
empties   db 0
sel       db 0
comp_cell     db 0
phase     db 0
board     times 9 db 0
score_tab times 9 dw 0
