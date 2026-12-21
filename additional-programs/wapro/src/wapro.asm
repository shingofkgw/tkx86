;  ============================================================
;  Wa-pro ver.1  -  TKx86 External program (P)
;
;  TKx86 で日本語を書くワープロ。テキストモード 40x25 のまま、
;  美咲フォント (8x8) を縦2倍にして、画面に出ている字だけをフォントRAMに入れる。
;  ローマ字入力と SKK 式の漢字変換 (第一水準 + SKK-JISYO.S)。
;
;  組み立て : nasm -f bin -i src/ src/prtview.asm -o src/prtview.bin
;             nasm -f bin -i src/ src/wapro.asm -o bin/tkx86p.bin
;
;  操作 : F1 保存  F2 呼出  F3 終了  F4 カナ  F5 前頁  F6 次頁  F7 印刷
;         [Shift]+字 で変換したい読みの始まり (送りがなの始まりでもう一度)
;         Space 変換 (3回目から一覧)  Enter 確定  半角/全角 英数
;
;  しくみ:
;   ・5000:0000 に読み込まれて動き、INT 20h で TKx86 に戻る (8086)
;   ・文書 6000:0000 / 辞書 2000:0000 / 保存・印刷の作業 3000:0000
;   ・40x25 (mode 01h) を8ドット幅にして 1字 = 16x16。512字モード (属性 bit3 で組を選ぶ)
;   ・英数字などは常駐。日本語は画面に出ている字だけを 401 の枠に割り当てる
;     (ページを替えたら白紙から。入力中は枠が足りなくなったときだけ白紙に)
;   ・保存 = T (先頭 "WAPRO1"、後ろは Shift_JIS の文章。改行 CR LF、ページの間 FF)
;   ・印刷 = P (表示プログラム prtview + 使った字の形 + 字の並び)。Wa-pro では読めない
;   ・辞書 = P の引き出し (256バイト目に "WAPRO-DIC")。起動時にキャビネットから探す
;  ============================================================

        cpu     8086
        org     0

COLS    equ     40
PROW    equ     3               ; パネルの最初の行
PCOL    equ     2               ; パネルの最初の桁
PW      equ     36
PH      equ     20
MAXPG   equ     30
MAXW    equ     760             ; 1ページの最大語数 (字 + 改行)
PGBYTES equ     1536
NGLYPH  equ     40*94
RMAX    equ     24              ; 読みの最大
WMAX    equ     40              ; 候補の最大

C_INK   equ     0
C_LCD   equ     1
C_DOT   equ     2
C_BANDB equ     3
C_BANDF equ     4

A_LCD   equ     (C_LCD << 4) | C_INK
A_DOT   equ     (C_LCD << 4) | C_DOT
A_BAND  equ     (C_BANDB << 4) | C_BANDF
A_REV   equ     (C_INK << 4) | C_LCD

CH_DOT  equ     80h
CH_RET  equ     81h
CH_TRI  equ     82h
CH_TICK equ     83h
CH_10   equ     84h
CH_FULL equ     87h
CH_EMPT equ     88h
CH_GETA equ     8Fh

SJ_N_H  equ     82F1h           ; ん
SJ_N_K  equ     8393h           ; ン
SJ_TU_H equ     82C1h           ; っ
SJ_TU_K equ     8362h           ; ッ
SJ_SPC  equ     8140h           ; 全角空白

start:
        cld
        mov     di, bss_start           ; 変数を0に
        mov     cx, bss_end - bss_start
        xor     al, al
        rep     stosb
        mov     word [docseg], 6000h
        mov     word [dicseg], 2000h
        mov     byte [npages], 1
        mov     byte [curdrw], 0FFh
        call    find_hdd                ; TKx86 のディスク
        jnc     .hd
        mov     byte [nohdd], 1
.hd:    call    dic_find
        call    dac_save
        call    vid_init
        call    res_load
        call    dac_set
        mov     byte [forcereset], 1
        cmp     byte [nohdd], 0
        je      main
        mov     word [msg], s_nohdd
main:
        call    render
        mov     word [msg], 0
        xor     ah, ah
        int     16h
        call    key
        jnc     main
quit:
        mov     ax, 0003h
        int     10h
        call    dac_restore
        int     20h

; ============================================================ キー
; AX = キー。CF=1 なら終了
key:
        cmp     byte [cmode], 2         ; ▼ 変換中
        jne     .k1
        call    key_conv
        jc      .done
.k1:    cmp     byte [cmode], 1         ; ▽ 読みを入力中
        jne     .k2
        call    key_read
        jc      .done
.k2:    jmp     key_norm
.done:  clc
        ret

; ---- ▼ 変換中のキー。CF=1 処理ずみ / CF=0 確定してふつうの処理へ
key_conv:
        cmp     al, ' '
        jne     .c1
        call    next_cand
        stc
        ret
.c1:    cmp     byte [listmode], 0      ; 一覧から数字で選ぶ
        je      .c2
        cmp     al, '1'
        jb      .c2
        cmp     al, '5'
        ja      .c2
        sub     al, '1'
        xor     ah, ah
        mov     bx, ax
        mov     al, [listpage]
        mov     cl, 5
        mul     cl
        add     ax, bx
        cmp     ax, [ccount]
        jae     .cr
        call    show_cand
        jmp     .conf
.c2:    cmp     ah, 1Ch                 ; Enter: 確定
        je      .conf
        cmp     ah, 0Eh                 ; Backspace / Esc: 読みに戻す
        je      .back
        cmp     al, 1Bh
        je      .back
        call    confirm                 ; ほかのキー: 確定して、そのキーを処理
        clc
        ret
.conf:  call    confirm
.cr:    stc
        ret
.back:  call    back_read
        stc
        ret

; ---- ▽ 読みを入力中のキー
key_read:
        cmp     al, ' '                 ; Space: 変換
        jne     .r1
        call    edit_flush
        call    start_conv
        stc
        ret
.r1:    cmp     ah, 1Ch                 ; Enter: 最初の候補で確定 (候補がなければ読みのまま)
        jne     .r2
        call    edit_flush
        call    start_conv
        cmp     word [msg], s_full      ; はみ出したとき以外はお知らせを出さない
        je      .e1
        mov     word [msg], 0
.e1:    call    confirm
        stc
        ret
.r2:    cmp     al, 1Bh                 ; Esc: 読みを消す
        jne     .r3
        mov     byte [pendlen], 0
        mov     cx, [cur]
        sub     cx, [rstart]
        mov     ax, [rstart]
        mov     [cur], ax
        call    del_words
        mov     byte [cmode], 0
        stc
        ret
.r3:    cmp     ah, 0Eh                 ; Backspace
        jne     .r4
        cmp     byte [pendlen], 0
        je      .b1
        dec     byte [pendlen]
        jmp     .b2
.b1:    mov     ax, [cur]
        cmp     ax, [rstart]
        jbe     .bx
        dec     word [cur]
        mov     cx, 1
        call    del_words
.b2:    cmp     byte [pendlen], 0
        jne     .br
        mov     ax, [cur]
        cmp     ax, [okstart]
        ja      .b3
        mov     byte [okuri], 0
.b3:    cmp     ax, [rstart]
        ja      .br
.bx:    mov     byte [cmode], 0
.br:    stc
        ret
.r4:    cmp     ah, 3Eh                 ; F4: 読みをカタカナにして確定
        jne     .r5
        call    edit_flush
        call    to_kata
        mov     byte [cmode], 0
        stc
        ret
.r5:    cmp     al, '-'                 ; 英字と「ー」は読みに入れる
        je      .let
        cmp     al, 'a'
        jb      .up
        cmp     al, 'z'
        jbe     .let
.up:    cmp     al, 'A'
        jb      .oth
        cmp     al, 'Z'
        ja      .oth
        add     al, 20h
        cmp     byte [okuri], 0         ; 2回目の Shift: 送りがなの始まり
        jne     .let
        cmp     byte [pendlen], 0
        jne     .let
        mov     dx, [cur]
        cmp     dx, [rstart]
        jbe     .let
        mov     byte [okuri], 1
        mov     [okstart], dx
        mov     bl, al
        cmp     bl, 'c'                 ; chi の送りは t
        jne     .ol
        mov     bl, 't'
.ol:    mov     [okletter], bl
.let:   call    edit_begin
        call    feed
        call    edit_end
        cmp     byte [okuri], 0         ; 送りがなが1字できたら変換
        je      .lr
        mov     ax, [cur]
        cmp     ax, [okstart]
        jbe     .lr
        call    start_conv
.lr:    stc
        ret
.oth:   call    edit_flush              ; ほかのキー: 読みのまま確定して、ふつうの処理へ
        mov     byte [cmode], 0
        clc
        ret

; ---- ふつうの入力
key_norm:
        cmp     ah, 3Dh                 ; F3 終了 (保存していなければ確認)
        jne     .f1
        call    edit_flush
        jmp     do_quit
.f1:    cmp     ah, 3Bh                 ; F1 保存
        jne     .f2
        call    edit_flush
        call    do_save
        jmp     .ret
.f2:    cmp     ah, 3Ch                 ; F2 呼出
        jne     .f7
        call    edit_flush
        call    do_load
        jmp     .ret
.f7:    cmp     ah, 41h                 ; F7 印刷
        jne     .es
        call    edit_flush
        call    do_print
        jmp     .ret
.es:    cmp     al, 1Bh                 ; Esc: 入力途中のローマ字を消す
        jne     .k1
        mov     byte [pendlen], 0
        jmp     .ret
.k1:    cmp     ah, 29h                 ; 半角/全角
        jne     .k2
        call    edit_flush
        xor     byte [eisu], 1
        jmp     .ret
.k2:    cmp     ah, 3Eh                 ; F4 カナ
        jne     .k3
        call    edit_flush
        xor     byte [kana], 1
        mov     byte [eisu], 0
        jmp     .ret
.k3:    cmp     ah, 3Fh                 ; F5 前頁
        jne     .k4
        call    edit_flush
        cmp     byte [page], 0
        je      .ret
        dec     byte [page]
        call    pg_len
        mov     [cur], ax
        mov     byte [forcereset], 1
        jmp     .ret
.k4:    cmp     ah, 40h                 ; F6 次頁
        jne     .k5
        call    edit_flush
        mov     al, [page]
        inc     al
        cmp     al, [npages]
        jb      .go
        cmp     al, MAXPG
        jb      .new
        mov     word [msg], s_nomore
        jmp     .ret
.new:   inc     byte [npages]
        mov     [page], al
        call    pg_len_ptr
        mov     word [bx], 0
        jmp     .top
.go:    mov     [page], al
.top:   mov     word [cur], 0
        mov     byte [forcereset], 1
        jmp     .ret
.k5:    cmp     ah, 0Eh                 ; Backspace
        jne     .k6
        cmp     byte [pendlen], 0
        je      .bs
        dec     byte [pendlen]
        jmp     .ret
.bs:    cmp     word [cur], 0
        je      .ret
        dec     word [cur]
        mov     cx, 1
        call    del_words
        jmp     .ret
.k6:    cmp     ah, 1Ch                 ; Enter 改行
        jne     .k7
        call    edit_begin
        call    flush
        mov     ax, 0Dh
        call    ins_word
        call    edit_end
        jmp     .ret
.k7:    cmp     ah, 4Bh                 ; ←
        jne     .k8
        call    edit_flush
        cmp     word [cur], 0
        je      .ret
        dec     word [cur]
        jmp     .ret
.k8:    cmp     ah, 4Dh                 ; →
        jne     .k9
        call    edit_flush
        call    pg_len
        cmp     [cur], ax
        jae     .ret
        inc     word [cur]
        jmp     .ret
.k9:    cmp     ah, 48h                 ; ↑
        jne     .k10
        mov     dl, -1
        jmp     .ud
.k10:   cmp     ah, 50h                 ; ↓
        jne     .k11
        mov     dl, 1
.ud:    push    dx
        call    edit_flush
        call    layout
        pop     dx
        call    updown
        jmp     .ret
.k11:   cmp     al, 20h                 ; 打てる字
        jb      .ret
        cmp     al, 7Eh
        ja      .ret
        call    edit_begin
        cmp     byte [eisu], 0
        je      .jp
        xor     ah, ah                  ; 英数: そのまま
        call    ins_word
        jmp     .end
.jp:    cmp     al, ' '                 ; 日本語: 空白は全角
        jne     .rm
        call    flush
        mov     ax, SJ_SPC
        call    ins_word
        jmp     .end
.rm:    cmp     al, 'A'                 ; 大文字 (Shift): ▽ 変換したい読みの始まり
        jb      .fd
        cmp     al, 'Z'
        ja      .fd
        add     al, 20h
        push    ax
        call    flush
        pop     ax
        mov     dx, [cur]
        mov     [rstart], dx
        mov     byte [okuri], 0
        mov     byte [cmode], 1
.fd:    call    feed
.end:   call    edit_end
.ret:   clc
        ret

; ============================================================ SKK 式の変換
confirm:
        mov     byte [cmode], 0
        mov     byte [listmode], 0
        ret

; 読みを辞書で引いて、最初の候補を出す
start_conv:
        cmp     byte [dicok], 0
        jne     .d
        mov     word [msg], s_nodic
        ret
.d:     mov     ax, [cur]
        cmp     byte [okuri], 0
        je      .r
        mov     ax, [okstart]
.r:     sub     ax, [rstart]
        jz      .none
        cmp     ax, RMAX
        ja      .none
        mov     [rlen], ax
        mov     cx, ax                  ; 読みを rbuf へ
        mov     si, [rstart]
        mov     di, rbuf
        call    copy_out
        mov     word [oklen], 0
        cmp     byte [okuri], 0
        je      .k
        mov     cx, [cur]               ; 送りがなを okbuf へ
        mov     si, [okstart]
        sub     cx, si
        cmp     cx, 4
        jbe     .o
        mov     cx, 4
.o:     mov     [oklen], cx
        mov     di, okbuf
        call    copy_out
.k:     mov     di, keybuf              ; 見出し = 読み (+ 送りの子音) + 空白
        mov     si, rbuf
        mov     cx, [rlen]
.kl:    lodsw
        test    ah, ah
        jz      .k1
        mov     [di], ah
        inc     di
.k1:    mov     [di], al
        inc     di
        loop    .kl
        cmp     byte [okuri], 0
        je      .ks
        mov     al, [okletter]
        mov     [di], al
        inc     di
.ks:    mov     byte [di], ' '
        inc     di
        sub     di, keybuf
        mov     [keylen], di
        call    lookup
        jc      .none
        mov     ax, [cur]
        sub     ax, [rstart]
        mov     [dlen], ax
        mov     byte [spaces], 1
        mov     byte [listmode], 0
        xor     ax, ax
        call    show_cand
        jc      .r0
        mov     byte [cmode], 2
.r0:    ret
.none:  mov     word [msg], s_nocand
        mov     byte [okuri], 0
        ret

; 文書の SI 番目から CX 語を DS:DI へ
copy_out:
        jcxz    .r
        push    ds
        pop     es
        call    pg_base
        shl     si, 1
        add     si, bx
        push    ds
        mov     ds, [docseg]
        rep     movsw
        pop     ds
.r:     ret

; Space: 2回目は次の候補、3回目から一覧 (5個ずつ)
next_cand:
        cmp     byte [listmode], 0
        jne     .lp
        inc     byte [spaces]
        cmp     byte [spaces], 3
        jae     .tl
        mov     ax, [candidx]
        inc     ax
        cmp     ax, [ccount]
        jae     .tl
        jmp     show_cand
.tl:    mov     byte [listmode], 1
        mov     byte [listpage], 0
        ret
.lp:    inc     byte [listpage]
        mov     ax, [ccount]
        add     ax, 4
        mov     bl, 5
        div     bl
        cmp     [listpage], al
        jb      .r
        mov     byte [listpage], 0
.r:     ret

; Backspace / Esc: 候補をやめて読みに戻す
back_read:
        push    ds
        pop     es
        mov     si, rbuf
        mov     di, wordbuf
        mov     cx, [rlen]
        mov     [wlen], cx
        rep     movsw
        mov     byte [pendlen], 0
        call    replace
        mov     byte [cmode], 1
        mov     byte [okuri], 0
        mov     byte [listmode], 0
        ret

; AX 番目の候補 (+ 送りがな) を行の中に出す。CF=1 ならはみ出した
show_cand:
        push    ax
        call    cand_ptr                ; ES:SI
        mov     di, wordbuf
        xor     cx, cx
.l:     mov     al, [es:si]
        cmp     al, '/'
        je      .ok
        inc     si
        xor     ah, ah
        cmp     al, 80h
        jb      .w
        mov     ah, al
        mov     al, [es:si]
        inc     si
.w:     cmp     cx, WMAX - 4
        jae     .l
        mov     [di], ax
        add     di, 2
        inc     cx
        jmp     .l
.ok:    push    ds
        pop     es
        mov     si, okbuf
        mov     dx, [oklen]
        add     cx, dx
        mov     [wlen], cx
        mov     cx, dx
        rep     movsw
        call    replace
        pop     ax
        jc      .r
        mov     [candidx], ax
.r:     ret

; 候補 AX の先頭 → ES:SI
cand_ptr:
        mov     es, [dicseg]
        mov     si, [candp]
        inc     si
        mov     cx, ax
        jcxz    .r
.l:     mov     al, [es:si]
        inc     si
        cmp     al, '/'
        jne     .l
        loop    .l
.r:     ret

; いま行に出ている dlen 語 (rstart から) を wordbuf の wlen 語に入れ替える。
; はみ出したら元に戻して CF=1
replace:
        push    ds
        pop     es
        mov     cx, [dlen]
        mov     si, [rstart]
        mov     di, oldbuf
        call    copy_out
        mov     ax, [rstart]
        mov     [cur], ax
        mov     cx, [dlen]
        call    del_words
        mov     byte [insfail], 0
        mov     si, wordbuf
        mov     cx, [wlen]
        call    ins_list
        call    layout
        cmp     byte [ovf], 0
        jne     .bad
        cmp     byte [insfail], 0
        jne     .bad
        mov     ax, [wlen]
        mov     [dlen], ax
        clc
        ret
.bad:   mov     cx, [cur]
        sub     cx, [rstart]
        mov     ax, [rstart]
        mov     [cur], ax
        call    del_words
        mov     si, oldbuf
        mov     cx, [dlen]
        call    ins_list
        mov     word [msg], s_full
        stc
        ret

ins_list:                               ; DS:SI の CX 語を挿入
        jcxz    .r
.l:     lodsw
        push    cx
        push    si
        call    ins_word
        pop     si
        pop     cx
        loop    .l
.r:     ret

; 読み (rstart からカーソルまで) のひらがなをカタカナに
to_kata:
        call    pg_base
        mov     es, [docseg]
        mov     si, [rstart]
.l:     cmp     si, [cur]
        jae     .r
        mov     di, si
        shl     di, 1
        add     di, bx
        mov     ax, [es:di]
        cmp     ah, 82h
        jne     .n
        cmp     al, 9Fh
        jb      .n
        cmp     al, 0F1h
        ja      .n
        sub     al, 9Eh - 3Fh           ; 4区 → 5区
        cmp     al, 7Fh
        jb      .s
        inc     al
.s:     mov     ah, 83h
        mov     [es:di], ax
.n:     inc     si
        jmp     .l
.r:     ret

; keybuf (keylen バイト) を辞書で探す。見つかれば candp = 候補の並びの先頭 ('/')
lookup:
        mov     es, [dicseg]
        mov     di, [dicstart]
.line:  mov     ax, [dicsize]
        sub     ax, di
        cmp     ax, [keylen]
        jbe     .nf
        push    di
        mov     si, keybuf
        mov     cx, [keylen]
        repe    cmpsb
        je      .found
        pop     di
        mov     cx, [dicsize]
        sub     cx, di
        mov     al, 0Ah
        repne   scasb
        jne     .nf
        jmp     .line
.found: pop     ax
        mov     [candp], di
        mov     cx, [dicsize]           ; 候補の数 = '/' の数 - 1
        sub     cx, di
        xor     dx, dx
.c:     mov     al, [es:di]
        inc     di
        cmp     al, 0Ah
        je      .cd
        cmp     al, '/'
        jne     .cn
        inc     dx
.cn:    loop    .c
.cd:    dec     dx
        jz      .nf
        mov     [ccount], dx
        clc
        ret
.nf:    stc
        ret

; ↑↓: DL = -1 / +1。同じ桁か、その行でそれより左の一番近い位置へ
updown:
        mov     ax, [curpos]
        add     ah, dl
        js      .no
        mov     cx, ax                  ; CH=目標の行, CL=目標の桁
        call    pg_len
        mov     si, ax                  ; 最後の番号
        mov     di, -1
        xor     bx, bx
.l:     mov     ax, [pos + bx]
        cmp     ah, ch
        jne     .n
        cmp     al, cl
        ja      .n
        mov     di, bx
.n:     add     bx, 2
        shr     bx, 1
        cmp     bx, si
        ja      .e
        shl     bx, 1
        jmp     .l
.e:     cmp     di, -1
        je      .no
        shr     di, 1
        mov     [cur], di
.no:    ret

; ============================================================ 編集
edit_flush:                             ; 入力途中のローマ字を確定してから
        call    edit_begin
        call    flush
        jmp     edit_end

edit_begin:
        push    ax
        mov     ax, [cur]
        mov     [oldcur], ax
        call    pg_len
        mov     [oldlen], ax
        mov     byte [insfail], 0
        pop     ax
        ret

edit_end:                               ; はみ出したら今の操作をなかったことに
        call    layout
        cmp     byte [ovf], 0
        jne     .undo
        cmp     byte [insfail], 0
        je      .ok
.undo:  call    pg_len
        mov     cx, ax
        sub     cx, [oldlen]
        mov     ax, [oldcur]
        mov     [cur], ax
        call    del_words
        mov     byte [pendlen], 0
        mov     word [msg], s_full
.ok:    ret

; 入力途中のローマ字を確定: n だけなら「ん」、ほかはそのまま英字で
flush:
        cmp     byte [pendlen], 0
        je      .r
        cmp     byte [pendlen], 1
        jne     .lit
        cmp     byte [pend], 'n'
        jne     .lit
        mov     ax, SJ_N_H
        mov     dx, SJ_N_K
        call    out_kana
        jmp     .z
.lit:   xor     bx, bx
.l:     mov     al, [pend + bx]
        xor     ah, ah
        push    bx
        call    ins_word
        pop     bx
        inc     bx
        cmp     bl, [pendlen]
        jb      .l
.z:     mov     byte [pendlen], 0
.r:     ret

; ローマ字を1字くわえる (AL)
feed:
        mov     bl, [pendlen]
        xor     bh, bh
        cmp     bl, 4
        jb      .add
        push    ax
        call    flush
        pop     ax
        xor     bx, bx
.add:   mov     [pend + bx], al
        inc     byte [pendlen]
.loop:  cmp     byte [pendlen], 0
        je      .r
        call    rlookup
        cmp     al, 1                   ; 続きを待つ
        je      .r
        cmp     al, 2
        jne     .nm
        call    out_entry               ; 表のとおりに
        mov     byte [pendlen], 0
.r:     ret
.nm:    mov     al, [pend]
        cmp     byte [pendlen], 2
        jb      .lit
        mov     ah, [pend + 1]
        cmp     al, 'n'                 ; n + 子音 → ん
        jne     .dbl
        mov     ax, SJ_N_H
        mov     dx, SJ_N_K
        jmp     .kana
.dbl:   cmp     al, ah                  ; 同じ子音2つ → っ
        jne     .tch
        cmp     al, 'a'
        jb      .lit
        cmp     al, 'z'
        ja      .lit
        push    di
        push    ds
        pop     es
        mov     di, s_vowel
        mov     cx, 5
        repne   scasb
        pop     di
        je      .lit
        jmp     .tu
.tch:   cmp     ax, 'tc' ; AL='t', AH='c' (tch → っち)
        jne     .lit
.tu:    mov     ax, SJ_TU_H
        mov     dx, SJ_TU_K
.kana:  call    out_kana
        jmp     .drop
.lit:   xor     ah, ah                  ; どれにも合わない字はそのまま
        call    ins_word
.drop:  mov     si, pend + 1            ; 先頭の1字を捨てて、もう一度
        mov     di, pend
        mov     cx, 3
        push    ds
        pop     es
        rep     movsb
        dec     byte [pendlen]
        jmp     .loop

; pend を表で探す: AL=0 なし, 1 途中まで合う, 2 ぴったり (SI = その項目)
rlookup:
        mov     si, roma
        mov     dx, NROMA
        xor     al, al
.e:     xor     bx, bx
.c:     cmp     bl, [pendlen]
        je      .ok                     ; pend は全部合った
        mov     ah, [si + bx]
        cmp     ah, [pend + bx]
        jne     .nx
        inc     bx
        jmp     .c
.ok:    cmp     bx, 4
        je      .ex
        cmp     byte [si + bx], 0
        je      .ex
        mov     al, 1                   ; 表の方が長い
        jmp     .nx
.ex:    mov     al, 2
        ret
.nx:    add     si, 16
        dec     dx
        jnz     .e
        ret

; 表の項目 (SI) のかなを入れる (ひら/カナ)
out_entry:
        add     si, 4
        cmp     byte [kana], 0
        je      .l0
        cmp     byte [cmode], 0         ; 変換の読みはひらがな
        jne     .l0
        add     si, 6
.l0:    mov     cx, 3
.l:     lodsw
        test    al, al
        jz      .r
        xchg    al, ah                  ; 1バイト目を上に
        push    cx
        push    si
        call    ins_word
        pop     si
        pop     cx
        loop    .l
.r:     ret

out_kana:                               ; AX=ひら, DX=カナ
        cmp     byte [kana], 0
        je      ins_word
        cmp     byte [cmode], 0
        jne     ins_word
        mov     ax, dx
        ; そのまま ins_word へ

; AX を カーソルの位置に挿入 (上 = Shift_JIS の1バイト目 / 0, 下 = 2バイト目 / ASCII)
ins_word:
        push    ax
        call    pg_len
        cmp     ax, MAXW
        jb      .ok
        pop     ax
        mov     byte [insfail], 1
        ret
.ok:    mov     byte [dirty], 1
        mov     cx, ax
        sub     cx, [cur]               ; 動かす数
        call    pg_base                 ; BX = ページの先頭
        mov     di, ax
        shl     di, 1
        add     di, bx                  ; DI = 末尾の次
        mov     si, di
        sub     si, 2
        push    ds
        mov     es, [docseg]
        mov     ds, [docseg]
        std
        rep     movsw
        cld
        pop     ds
        pop     ax
        mov     di, [cur]
        shl     di, 1
        add     di, bx
        mov     [es:di], ax
        inc     word [cur]
        call    pg_len_ptr
        inc     word [bx]
        ret

; カーソルの位置から CX 語を消す
del_words:
        jcxz    .r
        mov     byte [dirty], 1
        push    cx
        call    pg_base
        mov     di, [cur]
        shl     di, 1
        add     di, bx
        mov     si, cx
        shl     si, 1
        add     si, di
        call    pg_len
        sub     ax, [cur]
        sub     ax, cx
        mov     cx, ax
        push    ds
        mov     es, [docseg]
        mov     ds, [docseg]
        rep     movsw
        pop     ds
        pop     cx
        call    pg_len_ptr
        sub     [bx], cx
.r:     ret

pg_len_ptr:                             ; BX = &pglen[page]
        mov     bl, [page]
        xor     bh, bh
        shl     bx, 1
        add     bx, pglen
        ret
pg_len:                                 ; AX = pglen[page]
        push    bx
        call    pg_len_ptr
        mov     ax, [bx]
        pop     bx
        ret
pg_base:                                ; BX = page * PGBYTES
        push    ax
        push    dx
        mov     al, [page]
        xor     ah, ah
        mov     bx, PGBYTES
        mul     bx
        mov     bx, ax
        pop     dx
        pop     ax
        ret

; ============================================================ 並べ方
; 各語の位置 pos[i] (上=行, 下=桁)、入力途中のローマ字の位置 ppos[]、
; カーソル curpos、末尾 endpos、はみ出し ovf を求める
layout:
        call    pg_base
        mov     si, bx
        call    pg_len
        mov     [plen], ax
        mov     es, [docseg]
        xor     dx, dx                  ; DH=行, DL=桁
        xor     bx, bx                  ; 番号 x2
.l:     mov     ax, bx
        shr     ax, 1
        cmp     ax, [cur]
        jne     .nc
        xor     cx, cx                  ; カーソルの前に入力途中のローマ字
.p:     cmp     cl, [pendlen]
        jae     .pe
        call    .wrap
        push    bx
        mov     bx, cx
        shl     bx, 1
        mov     [ppos + bx], dx
        pop     bx
        inc     dl
        inc     cx
        jmp     .p
.pe:    mov     [curpos], dx
.nc:    mov     ax, bx
        shr     ax, 1
        cmp     ax, [plen]
        je      .end
        mov     ax, [es:si + bx]
        cmp     ax, 0Dh
        je      .cr
        call    .wrap
.cr:    mov     [pos + bx], dx
        shr     bx, 1
        cmp     bx, [cur]               ; カーソルは次の字の上
        jne     .nc2
        mov     [curpos], dx
.nc2:   shl     bx, 1
        cmp     ax, 0Dh
        jne     .ch
        inc     dh
        xor     dl, dl
        jmp     .nx
.ch:    inc     dl
.nx:    add     bx, 2
        jmp     .l
.end:   mov     [pos + bx], dx
        mov     [endpos], dx
        mov     byte [ovf], 0
        cmp     dh, PH
        jb      .r
        mov     byte [ovf], 1
.r:     ret
.wrap:  cmp     dl, PW
        jb      .w
        inc     dh
        xor     dl, dl
.w:     ret

%include "vga.inc"
%include "hdd.inc"
%include "dlg.inc"

res_load:
        call    font_on
        mov     si, res_ascii
        call    load_ascii
        mov     si, res_custom
        mov     di, 80h * 32
        mov     bx, 16
.c:     call    put16
        add     di, 16
        dec     bx
        jnz     .c
        call    font_off
        ret

; ============================================================ 色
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

dac_restore:
        mov     si, dacsave
        jmp     short dac_load16

dac_set:
        mov     si, base_rgb
dac_load16:                             ; 8色を DAC 0-7 と 8-15 に
        mov     dx, 3C8h
        xor     al, al
        out     dx, al
        inc     dx
        mov     bx, si
        mov     cx, 8*3
.l:     lodsb
        out     dx, al
        loop    .l
        cmp     bx, dacsave
        je      .all
        mov     si, bx
.all:   mov     cx, 8*3
.m:     lodsb
        out     dx, al
        loop    .m
        ret

; ============================================================ 描画
reset_alloc:
        push    ds
        pop     es
        mov     di, slotof
        mov     cx, NGLYPH
        xor     ax, ax
        rep     stosw
        mov     [nslot], ax
        mov     [uploaded], ax
        ret

render:
        mov     byte [didreset], 0
        cmp     byte [forcereset], 0
        je      .again
        mov     byte [forcereset], 0
        call    reset_alloc
        mov     byte [didreset], 1
.again:
        inc     word [stamp]
        jnz     .st
        push    ds
        pop     es
        mov     di, seen
        mov     cx, POOL
        xor     ax, ax
        rep     stosw
        inc     word [stamp]
.st:    mov     word [distinct], 0
        mov     byte [needreset], 0
        call    build
        cmp     byte [needreset], 0
        je      .up
        cmp     byte [didreset], 0
        jne     .up
        call    reset_alloc             ; 枠が足りない: 白紙にして入れ直す
        mov     byte [didreset], 1
        jmp     .again
.up:    cmp     byte [didreset], 0
        je      .u0
        call    screen_off
.u0:    call    font_on
        mov     bx, [uploaded]
.u:     cmp     bx, [nslot]
        jae     .ud
        mov     di, bx
        shl     di, 1
        mov     si, [slotg + di]
        mov     cl, 3
        shl     si, cl
        add     si, font
        mov     al, [pool_code + bx]
        xor     ah, ah
        mov     cl, 5
        shl     ax, cl
        test    byte [pool_blk + bx], 08h
        jz      .b0
        add     ax, 4000h
.b0:    mov     di, ax
        call    put16
        inc     bx
        jmp     .u
.ud:    mov     [uploaded], bx
        call    font_off
        mov     ax, 0B800h
        mov     es, ax
        xor     di, di
        mov     si, scrbuf
        mov     cx, COLS*25
        rep     movsw
        cmp     byte [didreset], 0
        je      .r
        call    screen_on
.r:     ret

build:
        push    ds
        pop     es
        mov     di, scrbuf
        mov     cx, COLS*25
        mov     ax, (A_LCD << 8) | ' '
        rep     stosw
        mov     di, scrbuf
        mov     cx, COLS
        mov     ax, (A_BAND << 8) | ' '
        rep     stosw
        mov     di, scrbuf + 24*COLS*2
        mov     cx, COLS
        rep     stosw
        mov     di, scrbuf + (PROW*COLS + PCOL)*2
        mov     bx, PH
.p:     mov     cx, PW
        mov     ax, (A_DOT << 8) | CH_DOT
        rep     stosw
        add     di, (COLS - PW)*2
        dec     bx
        jnz     .p
        ; 画面の飾りの字を先に (あふれても読めるように)
        mov     di, (0*COLS + 1)*2
        mov     bl, A_BAND
        mov     si, s_title
        call    puts
        mov     di, (0*COLS + 27)*2
        mov     si, s_jishu
        call    puts
        mov     di, (24*COLS + 3)*2
        mov     si, s_fkeys
        call    puts
        call    status
        call    draw_win                ; (ウィンドウの字も先に割り当てる)
        ; 本文 (▽▼ のときは読み・候補を反転)
        xor     ax, ax
        mov     [hl_s], ax
        mov     [hl_e], ax
        cmp     byte [cmode], 0
        je      .h0
        mov     ax, [rstart]
        shl     ax, 1
        mov     [hl_s], ax
        mov     ax, [cur]
        cmp     byte [cmode], 1
        je      .h1
        mov     ax, [rstart]
        add     ax, [dlen]
.h1:    shl     ax, 1
        mov     [hl_e], ax
.h0:    call    layout
        call    pg_base
        mov     si, bx
        mov     es, [docseg]
        xor     bx, bx
.t:     mov     ax, bx
        shr     ax, 1
        cmp     ax, [plen]
        jae     .td
        mov     dx, [pos + bx]
        mov     ax, [es:si + bx]
        cmp     ax, 0Dh
        jne     .tc
        mov     ax, (A_DOT << 8) | CH_RET
        jmp     .tp
.tc:    test    ah, ah
        jz      .ta
        xchg    al, ah
        call    sjis_cell
        jmp     .tq
.ta:    xor     ah, ah
.tq:    or      ah, A_LCD
        cmp     bx, [hl_s]
        jb      .tp
        cmp     bx, [hl_e]
        jae     .tp
        and     ah, 08h
        or      ah, A_REV
.tp:    call    cell
        add     bx, 2
        jmp     .t
.td:    xor     bx, bx                  ; 入力途中のローマ字
.pp:    cmp     bl, [pendlen]
        jae     .pd
        mov     al, [pend + bx]
        mov     ah, A_LCD
        cmp     byte [cmode], 1
        jne     .pa
        mov     ah, A_REV
.pa:    push    bx
        shl     bx, 1
        mov     dx, [ppos + bx]
        pop     bx
        call    cell
        inc     bx
        jmp     .pp
.pd:    call    ruler
        mov     di, scrbuf + 23*COLS*2  ; 状態表示 (数字を入れて書き直す)
        push    ds
        pop     es
        mov     cx, COLS
        mov     ax, (A_LCD << 8) | ' '
        rep     stosw
        call    status
        cmp     byte [cmode], 0         ; カーソル (反転)。変換中・ウィンドウ中は出さない
        jne     .nc
        cmp     byte [win], 0
        jne     .nc
        mov     dx, [curpos]
        call    cellofs
        jc      .nc
        mov     al, [scrbuf + di + 1]
        and     al, 08h
        or      al, A_REV
        mov     [scrbuf + di + 1], al
.nc:    call    meter
        jmp     draw_win

; DX (行, 桁) → DI = scrbuf 内の位置。パネルの外 (行が20以上) なら CF=1
cellofs:
        cmp     dh, PH
        jb      .ok
        stc
        ret
.ok:    push    ax
        mov     al, dh
        add     al, PROW
        mov     ah, COLS
        mul     ah
        add     al, dl
        adc     ah, 0
        add     ax, PCOL
        shl     ax, 1
        mov     di, ax
        pop     ax
        clc
        ret

cell:                                   ; AX = 字と属性, DX = 位置
        call    cellofs
        jc      .r
        mov     [scrbuf + di], ax
.r:     ret

puts:
.l:     lodsb
        test    al, al
        jz      .e
        cmp     al, 80h
        jb      .a
        mov     ah, al
        lodsb
        xchg    al, ah
        call    sjis_cell
        jmp     .w
.a:     xor     ah, ah
.w:     or      ah, bl
        mov     [scrbuf + di], ax
        add     di, 2
        jmp     .l
.e:     ret

; 字形の番号 AX → AL=字コード, AH=組
alloc:
        push    bx
        mov     bx, ax
        shl     bx, 1
        mov     cx, [slotof + bx]
        test    cx, cx
        jnz     .have
        mov     cx, [nslot]
        cmp     cx, POOL
        jae     .full
        push    bx
        mov     bx, cx
        shl     bx, 1
        mov     [slotg + bx], ax
        pop     bx
        inc     cx
        mov     [nslot], cx
        mov     [slotof + bx], cx
.have:  dec     cx
        mov     bx, cx
        shl     bx, 1
        mov     ax, [stamp]             ; いま画面に出ている種類を数える
        cmp     [seen + bx], ax
        je      .s
        mov     [seen + bx], ax
        inc     word [distinct]
.s:     shr     bx, 1
        mov     al, [pool_code + bx]
        mov     ah, [pool_blk + bx]
        pop     bx
        ret
.full:  mov     byte [needreset], 1
        mov     ax, CH_GETA
        pop     bx
        ret

ruler:
        mov     di, (2*COLS + PCOL)*2
        mov     cx, 1
.l:     mov     ax, cx
        mov     bl, 10
        div     bl
        test    ah, ah
        jnz     .f
        add     al, CH_10 - 1
        jmp     .w
.f:     cmp     ah, 5
        mov     al, CH_TRI
        je      .w
        mov     al, CH_TICK
.w:     mov     ah, A_LCD
        mov     [scrbuf + di], ax
        add     di, 2
        inc     cx
        cmp     cx, PW
        jbe     .l
        ret

; 24行目: 《入力》 1／30頁 残10行 残約360字 ひら  (または お知らせ)
status:
        cmp     byte [listmode], 0
        jne     cand_list
        mov     di, (23*COLS + 0)*2     ; 左: 案内 (お知らせがあればそれ)
        mov     bl, A_LCD
        mov     si, [msg]
        test    si, si
        jnz     .g
        mov     si, s_guide
.g:     call    puts
        mov     di, (23*COLS + 21)*2    ; 右: ひら 1頁 残19行 残約714字
        mov     si, s_eisu
        cmp     byte [eisu], 0
        jne     .m
        mov     si, s_hira
        cmp     byte [kana], 0
        je      .m
        mov     si, s_kata
.m:     call    puts
        add     di, 2
        mov     al, [page]
        xor     ah, ah
        inc     ax
        call    putn
        mov     si, s_pg
        call    puts
        mov     dx, [endpos]            ; 残り = そのページの末尾から
        xor     ax, ax
        xor     cx, cx
        cmp     dh, PH
        jae     .z
        mov     al, PH - 1
        sub     al, dh
        mov     cl, PW
        sub     cl, dl
        jns     .c
        xor     cl, cl
.c:     push    ax
        mov     ah, PW
        mul     ah
        add     cx, ax
        pop     ax
.z:     push    cx
        call    putn
        mov     si, s_gyo
        call    puts
        pop     ax
        call    putn
        mov     si, s_ji
        call    puts
        mov     cx, (23*COLS + 40)*2    ; 右寄せ: 右端までずらす
        sub     cx, di
        jbe     .r
        mov     si, di
.mv:    sub     si, 2
        cmp     si, (23*COLS + 21)*2
        jb      .r
        mov     bx, si
        add     bx, cx
        mov     ax, [scrbuf + si]
        mov     word [scrbuf + si], (A_LCD << 8) | ' '
        mov     [scrbuf + bx], ax
        jmp     .mv
.r:     ret

; 24行目の候補一覧: 1:会社 2:回社 … (1/2)
cand_list:
        mov     di, (23*COLS + 0)*2
        mov     al, [listpage]
        mov     cl, 5
        mul     cl
        mov     [lbase], ax
        xor     cx, cx
.j:     mov     ax, [lbase]
        add     ax, cx
        cmp     ax, [ccount]
        jae     .pg
        push    cx
        push    ax
        mov     al, cl
        add     al, '1'
        mov     ah, A_LCD
        call    lput
        mov     ax, (A_LCD << 8) | ':'
        call    lput
        pop     ax
        call    cand_ptr
.c:     mov     al, [es:si]
        cmp     al, '/'
        je      .ce
        inc     si
        xor     ah, ah
        cmp     al, 80h
        jb      .a
        mov     ah, [es:si]
        inc     si
        call    sjis_cell
.a:     or      ah, A_LCD
        call    lput
        jmp     .c
.ce:    mov     ax, (A_LCD << 8) | ' '
        call    lput
        pop     cx
        inc     cx
        cmp     cx, 5
        jb      .j
.pg:    cmp     di, (23*COLS + 33)*2     ; 入りきらなければ (1/2) は省く
        ja      .r
        mov     ax, (A_LCD << 8) | '('
        call    lput
        mov     bl, A_LCD
        mov     al, [listpage]
        xor     ah, ah
        inc     ax
        call    putn
        mov     ax, (A_LCD << 8) | '/'
        call    lput
        mov     ax, [ccount]
        add     ax, 4
        mov     bl, 5
        div     bl
        xor     ah, ah
        mov     bl, A_LCD
        call    putn
        mov     ax, (A_LCD << 8) | ')'
        jmp     lput
.r:     ret

lput:                                   ; 24行目からはみ出さないように置く
        cmp     di, (23*COLS + 40)*2
        jae     .r
        mov     [scrbuf + di], ax
.r:     add     di, 2
        ret

putn:
        push    si
        mov     si, numbuf + 5
        mov     byte [si], 0
        mov     cx, 10
.l:     xor     dx, dx
        div     cx
        add     dl, '0'
        dec     si
        mov     [si], dl
        test    ax, ax
        jnz     .l
        call    puts
        pop     si
        ret

; 字種メーター: いま画面に出ている日本語の種類 ÷ 枠
meter:
        mov     ax, [distinct]
        mov     bx, 5
        mul     bx
        add     ax, POOL / 2
        adc     dx, 0
        mov     bx, POOL
        div     bx
        cmp     word [distinct], 0
        je      .b
        test    ax, ax
        jnz     .b
        inc     ax
.b:     mov     cx, 5
        mov     di, scrbuf + (0*COLS + 29)*2
.l:     mov     dl, CH_EMPT
        cmp     ax, 0
        je      .e
        mov     dl, CH_FULL
        dec     ax
.e:     mov     [di], dl
        mov     byte [di + 1], A_BAND
        add     di, 2
        loop    .l
        mov     ax, [distinct]
        mov     bx, 100
        mul     bx
        mov     bx, POOL
        div     bx
        cmp     word [distinct], 0
        je      .p
        test    ax, ax
        jnz     .p
        inc     ax
.p:     mov     di, (0*COLS + 35)*2
        cmp     ax, 100
        jae     .d3
        add     di, 2
        cmp     ax, 10
        jae     .d3
        add     di, 2
.d3:    mov     bl, A_BAND
        call    putn
        mov     word [scrbuf + di], (A_BAND << 8) | '%'
        ret

; ============================================================ データ
s_vowel: db     'aiueo'

; 色 (6ビット): 字, 液晶, 点, 帯の地, 帯の字, 予備3つ
base_rgb:
        db      07h, 09h, 0Ch           ; 0 字      #1E2430
        db      29h, 2Ch, 2Eh           ; 1 液晶    #A4B2BA
        db      1Fh, 23h, 25h           ; 2 点      #7E8C96
        db      1Fh, 20h, 22h           ; 3 帯の地  灰色
        db      04h, 05h, 06h           ; 4 帯の字  黒
        db      0Eh, 12h, 1Ah           ; 5 予備
        db      12h, 15h, 17h           ; 6 予備(影)
        db      3Ah, 3Bh, 3Bh           ; 7 予備(白)

%include "data.inc"

font:   incbin  "font.bin"

        section .bss
bss_start:
docseg  resw    1
page    resb    1
npages  resb    1
pglen   resw    MAXPG
cur     resw    1
oldcur  resw    1
oldlen  resw    1
plen    resw    1
kana    resb    1
eisu    resb    1
insfail resb    1
ovf     resb    1
msg     resw    1
pend    resb    4
pendlen resb    1
curpos  resw    1
endpos  resw    1
ppos    resw    4
forcereset resb 1
didreset resb   1
needreset resb  1
nslot   resw    1
uploaded resw   1
stamp   resw    1
distinct resw   1
numbuf  resb    6
dacsave resb    48
pos     resw    MAXW + 1
slotof  resw    NGLYPH
slotg   resw    POOL
seen    resw    POOL
scrbuf  resw    COLS*25
cmode   resb    1               ; 0 ふつう / 1 ▽読み / 2 ▼変換
okuri   resb    1
okletter resb   1
listmode resb   1
listpage resb   1
spaces  resb    1
dicok   resb    1
dicseg  resw    1
dicsize resw    1
rstart  resw    1
okstart resw    1
rlen    resw    1
oklen   resw    1
dlen    resw    1
wlen    resw    1
keylen  resw    1
candp   resw    1
ccount  resw    1
candidx resw    1
hl_s    resw    1
lbase   resw    1
hl_e    resw    1
rbuf    resw    RMAX
okbuf   resw    4
wordbuf resw    WMAX
oldbuf  resw    WMAX
keybuf  resb    RMAX*2 + 4
win     resb    1
cab_mode resb   1
cab_no  resb    1
cab_sel resb    1
cab_stage resb  1
cab_kind resb   10
cab_wa  resb    10
cab_use resb    10
cab_name resb   120
cab_msg resw    1
namebuf resb    12
namelen resb    1
docname resb    12
lblname resb    12
curdrw  resb    1
dsel    resb    1
dirty   resb    1
nohdd   resb    1
drwi    resb    1
ci      resb    1
rowattr resb    1
fr_t    resb    1
fr_l    resb    1
fr_h    resb    1
fr_w    resb    1
mn_title resw   1
mn_l1   resw    1
mn_l2   resw    1
mn_ch   resw    3
mn_n    resb    1
mn_sel  resb    1
mn_drw  resb    1
fsize   resw    1
dicstart resw   1
kpos    resw    1
opos    resw    1
bpass   resb    1
noconf  resb    1
bbig    resb    1
bss_end:
