;=====================================================================
;  vga80.inc - 80x25, 8-dot characters, 512-character mode (from Wa-pro's vga.inc)
;  set 0 (attribute bit 3 = 0): the letters of the BIOS + our marks
;  set 1 (attribute bit 3 = 1): 256 patterns of 2x4 dots
;=====================================================================
vid_init:
        mov     ax, 0003h
        int     10h
        mov     ah, 01h                 ; no cursor
        mov     cx, 2000h
        int     10h
        mov     ax, 1003h               ; no blinking
        xor     bl, bl
        int     10h
        mov     ax, 1002h               ; colors 0-15 = DAC 0-15
        mov     dx, palregs
        int     10h
        mov     dx, 3C4h                ; 8 dots wide (640 across)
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
        mov     dx, 3DAh
        in      al, dx
        mov     dx, 3C0h
        mov     al, 33h
        out     dx, al
        xor     al, al
        out     dx, al
        ; ---- the font memory
        push    es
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
        mov     di, 4000h               ; set 1: every pattern of 8 dots (4x4 each, no gaps)
        xor     bx, bx
.p:     mov     dl, bl
        mov     cx, 4
.r:     xor     al, al
        shr     dl, 1
        jnc     .a
        or      al, 0F0h
.a:     shr     dl, 1
        jnc     .b
        or      al, 0Fh
.b:     stosb
        stosb
        stosb
        stosb
        loop    .r
        add     di, 16
        inc     bl
        jnz     .p
        mov     si, marks
.m:     lodsb
        or      al, al
        jz      .me
        xor     ah, ah
        shl     ax, 5
        mov     di, ax
        mov     cx, 8
        rep     movsw
        jmp     .m
.me:    mov     si, icons               ; the signs of the sights: 80h-A1h
        mov     di, 80h*32
        mov     bx, 34
.ic:    mov     cx, 8
        rep     movsw
        add     di, 16
        dec     bx
        jnz     .ic
        pop     es
        mov     dx, 3C4h
        mov     ax, 0302h
        out     dx, ax
        mov     ax, 0304h
        out     dx, ax
        mov     ax, 0403h               ; bit 3 = 1: set 1, 0: set 0
        out     dx, ax
        mov     dx, 3CEh
        mov     ax, 0004h
        out     dx, ax
        mov     ax, 1005h
        out     dx, ax
        mov     ax, 0E06h
        out     dx, ax
        mov     si, colors
        call    dac_set
        jmp     dac_more

; SI -> 8 colors for DAC 0-7 (dac_set), then for 8-15 (dac_more)
dac_set:
        mov     dx, 3C8h
        xor     al, al
        out     dx, al
dac_more:
        mov     dx, 3C9h
        mov     cx, 8*3
.l:     lodsb
        out     dx, al
        loop    .l
        ret
dac_black:
        mov     dx, 3C8h
        xor     al, al
        out     dx, al
        inc     dx
        mov     cx, 16*3
.l:     out     dx, al
        loop    .l
        ret

dac_save:
        mov     dx, 3C7h
        xor     al, al
        out     dx, al
        mov     dx, 3C9h
        mov     di, dacbuf
        mov     cx, 16*3
.l:     in      al, dx
        stosb
        loop    .l
        ret
dac_restore:
        mov     dx, 3C8h
        xor     al, al
        out     dx, al
        inc     dx
        mov     si, dacbuf
        mov     cx, 16*3
.l:     lodsb
        out     dx, al
        loop    .l
        ret

palregs db      0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15, 0
; letters: black, dim orange, green, river names, orange, gray, bright orange, white
colors  db      0,0,0,  25,14,3, 16,56,26, 32,44,63, 48,27,5, 42,42,42, 63,38,6, 63,63,63
; map: the bar, sea, subway, small street, railway, border, main road, rivers
        db      12,6,1, 5,11,27, 15,50,22, 32,22,8,  59,17,15, 30,30,32, 60,53,20, 14,30,60
marks   db      CH_BIG
        db      0,0,0,0,3Ch,7Eh,0FFh,0FFh,0FFh,0FFh,7Eh,3Ch,0,0,0,0
        db      CH_DOT
        db      0,0,0,0,0,0,3Ch,3Ch,3Ch,3Ch,0,0,0,0,0,0
        db      CH_CRS
        db      0,0,0,0,10h,10h,10h,10h,0FEh,10h,10h,10h,10h,0,0,0
        db      0
