;=====================================================================
;  vga.inc - Wa-pro と印刷データの表示プログラムで共通の画面まわり (8086)
;  40x25 テキスト / 8ドット幅 / 512字モード / フォントRAM (面2) への書き込み
;=====================================================================

; 40x25 にして、カーソルを消し、点滅オフ、パレット 0-15 → DAC 0-15、
; 8ドット幅 (字間のすき間なし)、文字セット A=第1組 / B=第0組
vid_init:
        mov     ax, 0001h
        int     10h
        mov     ah, 01h
        mov     cx, 2000h
        int     10h
        mov     ax, 1003h
        xor     bl, bl
        int     10h
        mov     ax, 1002h
        push    ds
        pop     es
        mov     dx, palregs
        int     10h
        mov     dx, 3C4h
        mov     ax, 0100h
        out     dx, ax
        mov     dx, 3CCh
        in      al, dx
        and     al, 0F3h
        mov     dx, 3C2h
        out     dx, al
        mov     dx, 3C4h
        mov     al, 01h
        out     dx, al
        inc     dx
        in      al, dx
        or      al, 01h
        out     dx, al
        dec     dx
        mov     ax, 0300h
        out     dx, ax
        mov     ax, 0403h
        out     dx, ax
        mov     dx, 3DAh
        in      al, dx
        mov     dx, 3C0h
        mov     al, 33h
        out     dx, al
        xor     al, al
        out     dx, al
        ret

palregs: db     0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15, 0

font_on:                                ; 面2 を A000 に出す (ES = A000)
        mov     dx, 3C4h
        mov     ax, 0402h
        out     dx, ax
        mov     ax, 0704h
        out     dx, ax
        mov     dx, 3CEh
        mov     ax, 0204h
        out     dx, ax
        mov     ax, 0005h
        out     dx, ax
        mov     ax, 0406h
        out     dx, ax
        mov     ax, 0A000h
        mov     es, ax
        ret

font_off:
        mov     dx, 3C4h
        mov     ax, 0302h
        out     dx, ax
        mov     ax, 0304h
        out     dx, ax
        mov     dx, 3CEh
        mov     ax, 0004h
        out     dx, ax
        mov     ax, 1005h
        out     dx, ax
        mov     ax, 0E06h
        out     dx, ax
        ret

screen_off:
        mov     ah, 20h
        jmp     short scr_
screen_on:
        xor     ah, ah
scr_:   mov     dx, 3C4h
        mov     al, 01h
        out     dx, al
        inc     dx
        in      al, dx
        and     al, 0DFh
        or      al, ah
        out     dx, al
        ret

; 8バイトの字形 DS:SI を 縦2倍にして ES:DI へ (16バイト)
put16:
        mov     cx, 8
.l:     lodsb
        stosb
        stosb
        loop    .l
        ret

; 英数字 21h-7Eh (DS:SI, 94字 x 8) を第0組へ。20h は空白 (ES = A000 のとき)
load_ascii:
        mov     di, 21h * 32
        mov     bx, 7Eh - 21h + 1
.a:     call    put16
        add     di, 16
        dec     bx
        jnz     .a
        mov     di, 20h * 32
        mov     cx, 16
        xor     al, al
        rep     stosb
        ret

; 枠番号 BX (0-400) → AL = 字コード, AH = 組 (0 / 08h)
;   第0組 00-1F, 7F, 90-FF / 第1組 00-FF
pool_slot:
        mov     ax, bx
        cmp     bx, 32
        jb      .b0
        mov     al, 7Fh
        je      .b0
        cmp     bx, 145
        jae     .b1
        mov     ax, bx                  ; (7Fh で上書きしたので取り直す)
        add     al, 90h - 33
.b0:    xor     ah, ah
        ret
.b1:    sub     ax, 145
        mov     ah, 08h
        ret

; DS:SI の DAC 8色 (24バイト) を DAC 0-7 と 8-15 に
dac_set8:
        mov     dx, 3C8h
        xor     al, al
        out     dx, al
        inc     dx
        mov     bx, si
        mov     cx, 8*3
.l:     lodsb
        out     dx, al
        loop    .l
        mov     si, bx
        mov     cx, 8*3
.m:     lodsb
        out     dx, al
        loop    .m
        ret
