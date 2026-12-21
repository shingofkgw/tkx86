;  Wa-pro 印刷データの表示プログラム (TKx86 の P, 8086)
;  -------------------------------------------------------------
;  Wa-pro が「印刷」のとき、この後ろにデータを付けて引き出しに書き込む。
;  Run すると紙に印刷したように 1ページ = 1画面 で見せる。
;  ←→ (PgUp/PgDn) でページをめくる。Esc で TKx86 に戻る。
;
;  後ろのデータ (pdata):
;    "WAPRO-PRT" / ページ数 (word) / 字形の数 K (word) / 字形 K x 8 バイト /
;    字の並び (word): 00xx = 英数字など (第0組の常駐の字), 8000h+n = n番目の字形,
;                     000Dh = 改行, 000Ch = ページの終わり
;  作業場所: 6000:0000 字形→枠 (K語), 6000:2000 枠→字形 (401語), 6000:3000 画面

        cpu     8086
        org     0

WSEG    equ     6000h
W_MAP   equ     0000h
W_SLOT  equ     2000h
W_SCR   equ     3000h
POOL    equ     401
COLS    equ     40
A_P     equ     01h             ; 紙の地に インクの字
A_G     equ     02h             ; 紙の地に 薄い字 (案内)
GETA    equ     8Fh

start:
        cld
        push    cs
        pop     ds
        mov     ax, [pdata + 9]
        mov     [npg], ax
        mov     ax, [pdata + 11]
        mov     [nk], ax
        mov     cl, 3                   ; 字の並びの先頭 = 字形の後ろ
        shl     ax, cl
        add     ax, pdata + 13
        mov     [tok0], ax
        mov     si, ax                  ; 各ページの先頭をさがす
        xor     bx, bx
        mov     [pgs], si
.f:     inc     bx
        cmp     bx, [npg]
        jae     .fd
.f2:    lodsw
        cmp     ax, 000Ch
        jne     .f2
        mov     di, bx
        shl     di, 1
        mov     [pgs + di], si
        jmp     .f
.fd:    call    dac_save
        call    vid_init
        mov     si, paper_rgb
        call    dac_set8
        call    font_on                 ; 常駐: 英数字と〓
        mov     si, v_ascii
        call    load_ascii
        mov     si, v_geta
        mov     di, GETA * 32
        call    put16
        call    font_off
        mov     word [page], 0
.show:  call    draw
.key:   xor     ah, ah
        int     16h
        cmp     al, 1Bh
        je      .quit
        cmp     ah, 4Dh                 ; → 次
        je      .nx
        cmp     ah, 51h
        je      .nx
        cmp     ah, 4Bh                 ; ← 前
        je      .pv
        cmp     ah, 49h
        je      .pv
        jmp     .key
.nx:    mov     ax, [page]
        inc     ax
        cmp     ax, [npg]
        jae     .key
        mov     [page], ax
        jmp     .show
.pv:    cmp     word [page], 0
        je      .key
        dec     word [page]
        jmp     .show
.quit:  mov     ax, 0003h
        int     10h
        mov     si, dacsave
        call    dac_set16
        int     20h

; 1ページを描く (字の割り当てはページごとに白紙から)
draw:
        mov     ax, WSEG
        mov     es, ax
        xor     di, di                  ; 字形→枠 を白紙に
        mov     cx, [nk]
        xor     ax, ax
        rep     stosw
        mov     [nslot], ax
        mov     di, W_SCR               ; 紙
        mov     cx, COLS*25
        mov     ax, (A_P << 8) | ' '
        rep     stosw
        mov     bx, [page]
        shl     bx, 1
        mov     si, [pgs + bx]
        xor     dx, dx                  ; DH=行, DL=桁
.l:     lodsw
        cmp     ax, 000Ch
        je      .end
        cmp     ax, 000Dh
        jne     .c
        inc     dh
        xor     dl, dl
        cmp     dh, 20
        jae     .end
        jmp     .l
.c:     cmp     dl, 36
        jb      .ok
        inc     dh
        xor     dl, dl
        cmp     dh, 20
        jae     .end
.ok:    test    ah, ah
        jz      .asc
        and     ah, 7Fh                 ; n番目の字形 → 枠
        mov     bx, ax
        shl     bx, 1
        mov     ax, [es:bx]
        test    ax, ax
        jnz     .have
        mov     ax, [nslot]
        cmp     ax, POOL
        jae     .full
        mov     cx, bx                  ; 枠 → 字形 を覚える
        mov     bx, ax
        shl     bx, 1
        shr     cx, 1
        mov     [es:W_SLOT + bx], cx
        shl     cx, 1
        mov     bx, cx
        inc     ax
        mov     [nslot], ax
        mov     [es:bx], ax
.have:  dec     ax
        mov     bx, ax
        call    pool_slot
        or      ah, A_P
        jmp     .put
.full:  mov     ax, (A_P << 8) | GETA
        jmp     .put
.asc:   mov     ah, A_P
.put:   push    ax
        mov     al, dh                  ; 画面の行 2-21, 桁 2-37
        add     al, 2
        mov     ah, COLS
        mul     ah
        add     al, dl
        adc     ah, 0
        add     ax, 2
        shl     ax, 1
        add     ax, W_SCR
        mov     di, ax
        pop     ax
        stosw
        inc     dl
        jmp     .l
.end:   ; 23行目: - 1 -   / 25行目: 案内
        mov     ax, [page]
        inc     ax
        mov     di, W_SCR + (22*COLS + 17)*2
        mov     word [es:di], (A_G << 8) | '-'
        add     di, 4
        call    putn
        add     di, 2
        mov     word [es:di], (A_G << 8) | '-'
        mov     si, s_guide
        mov     di, W_SCR + (24*COLS + 1)*2
        mov     ah, A_G
.g:     lodsb
        test    al, al
        jz      .up
        stosw
        jmp     .g
.up:    call    screen_off              ; 字形を送って画面に出す
        call    font_on
        xor     bx, bx
.u:     cmp     bx, [nslot]
        jae     .ud
        push    bx
        mov     ax, WSEG
        push    es
        mov     es, ax
        shl     bx, 1
        mov     si, [es:W_SLOT + bx]
        pop     es
        mov     cl, 3
        shl     si, cl
        add     si, pdata + 13
        pop     bx
        push    bx
        call    pool_slot
        mov     dl, ah
        xor     ah, ah
        mov     cl, 5
        shl     ax, cl
        test    dl, dl
        jz      .b0
        add     ax, 4000h
.b0:    mov     di, ax
        call    put16
        pop     bx
        inc     bx
        jmp     .u
.ud:    call    font_off
        push    ds
        mov     ax, 0B800h
        mov     es, ax
        mov     ax, WSEG
        mov     ds, ax
        mov     si, W_SCR
        xor     di, di
        mov     cx, COLS*25
        rep     movsw
        pop     ds
        jmp     screen_on

; AX を10進で ES:DI へ (薄い字)
putn:
        mov     bx, numbuf + 5
        mov     cx, 10
.l:     xor     dx, dx
        div     cx
        add     dl, '0'
        dec     bx
        mov     [bx], dl
        test    ax, ax
        jnz     .l
.p:     mov     al, [bx]
        cmp     bx, numbuf + 5
        jae     .r
        mov     ah, A_G
        stosw
        inc     bx
        jmp     .p
.r:     ret

dac_save:
        mov     dx, 3C7h
        xor     al, al
        out     dx, al
        mov     dx, 3C9h
        mov     di, dacsave
        push    ds
        pop     es
        mov     cx, 16*3
.l:     in      al, dx
        stosb
        loop    .l
        ret

dac_set16:
        mov     dx, 3C8h
        xor     al, al
        out     dx, al
        inc     dx
        mov     cx, 16*3
.l:     lodsb
        out     dx, al
        loop    .l
        ret

%include "vga.inc"
%include "vdata.inc"

; 紙とインク (spacwr と同じ) + 薄い字
paper_rgb:
        db      2Fh, 2Ch, 22h           ; 0 紙    #BFB08A
        db      0Eh, 0Ah, 06h           ; 1 インク #3A2A1A
        db      22h, 1Fh, 16h           ; 2 薄い字
        db      0, 0, 0,  0, 0, 0,  0, 0, 0,  0, 0, 0,  0, 0, 0
s_guide: db     '<- ->: Page   Esc: End', 0

page    dw      0
npg     dw      0
nk      dw      0
tok0    dw      0
nslot   dw      0
numbuf  db      0, 0, 0, 0, 0, 0
pgs     times 30 dw 0
dacsave times 48 db 0

        align   2
pdata:                                  ; ここから後ろに Wa-pro がデータを付ける
