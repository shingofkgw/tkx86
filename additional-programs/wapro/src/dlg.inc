;=====================================================================
;  dlg.inc - TKx86 版 Wa-pro: 書院風ウィンドウ、保存・印刷・呼出・終了、
;            辞書の引き出しさがし、字形の番号 (8086)
;=====================================================================

DICOFS  equ     256             ; 辞書の引き出し: 256 バイト目に "WAPRO-DIC"
PMAX    equ     65024           ; P の大きさの上限
TSEG    equ     3000h           ; 保存・印刷・呼出の作業場所

A_WIN   equ     (7 << 4) | 0    ; ウィンドウ: 白地に黒い字
A_WDIM  equ     (7 << 4) | 2    ; 選べないもの
A_WREV  equ     (0 << 4) | 7    ; 反転
A_SHD   equ     (6 << 4) | 6    ; 影
CH_STRP equ     89h
CH_SEL  equ     8Ah

; ------------------------------------------------------------ 字形の番号
; Shift_JIS (AL=1バイト目, AH=2バイト目) →
;   CF=0: AX = 美咲フォントの字形の番号
;   CF=1: AL = 常駐の字 (英数字・空白・〓), AH = 0
sjis_glyph:
        push    dx
        cmp     al, 0E0h
        jb      .s1
        sub     al, 40h
.s1:    sub     al, 81h
        shl     al, 1
        cmp     ah, 9Fh
        jb      .odd
        add     al, 2
        sub     ah, 9Eh
        jmp     .kt
.odd:   inc     al
        cmp     ah, 80h
        jb      .o2
        dec     ah
.o2:    sub     ah, 3Fh
.kt:    cmp     al, 1                   ; 全角空白
        jne     .n1
        cmp     ah, 1
        jne     .n1
        mov     ax, ' '
        jmp     .res
.n1:    cmp     al, 3                   ; 全角の数字・英字は常駐の英数字で
        jne     .n3
        mov     dl, ah
        sub     dl, 16
        cmp     dl, 10
        jb      .dig
        mov     dl, ah
        sub     dl, 33
        cmp     dl, 26
        jb      .up
        mov     dl, ah
        sub     dl, 65
        cmp     dl, 26
        jb      .lo
        jmp     .n3
.dig:   add     dl, '0'
        jmp     .asc
.up:    add     dl, 'A'
        jmp     .asc
.lo:    add     dl, 'a'
.asc:   mov     al, dl
        xor     ah, ah
        jmp     .res
.n3:    cmp     al, 8
        jbe     .g1
        cmp     al, 16
        jb      .geta
        cmp     al, 47
        ja      .geta
        sub     al, 8
        jmp     .g2
.g1:    test    al, al
        jz      .geta
        dec     al
.g2:    mov     dl, ah                  ; 番号 = 組*94 + 点-1
        mov     ah, 94
        mul     ah
        dec     dl
        xor     dh, dh
        add     ax, dx
        pop     dx
        clc
        ret
.geta:  mov     ax, CH_GETA
.res:   pop     dx
        stc
        ret

; Shift_JIS → AL=字コード, AH=組 (画面用。初出なら空き枠を割り当てる)
sjis_cell:
        push    bx
        push    cx
        call    sjis_glyph
        jc      .r
        call    alloc
.r:     pop     cx
        pop     bx
        ret

; ------------------------------------------------------------ 辞書をさがす
; P の引き出しで、256バイト目に "WAPRO-DIC" があるものを 2000:0000 へ
dic_find:
        mov     byte [dicok], 0
        cmp     byte [nohdd], 0
        jne     .r
        mov     byte [drwi], 0
.l:     mov     al, [drwi]
        call    hd_dlba
        add     ax, 255
        call    hd_read
        jc      .n
        cmp     byte [secbuf + 12], 1
        jne     .n
        cmp     word [secbuf + 15], 0
        jne     .n
        mov     ax, [secbuf + 13]
        cmp     ax, DICOFS + 16
        jb      .n
        cmp     ax, PMAX
        ja      .n
        mov     [dicsize], ax
        mov     al, [drwi]
        call    hd_dlba
        call    hd_read
        jc      .n
        push    ds
        pop     es
        mov     si, secbuf + DICOFS
        mov     di, s_dicmark
        mov     cx, 9
        repe    cmpsb
        jne     .n
        mov     al, [drwi]                ; 見つかった: 全部読む
        call    hd_dlba
        mov     cx, [dicsize]
        mov     dx, [dicseg]
        call    read_sectors
        jc      .n
        mov     word [dicstart], DICOFS + 10
        mov     byte [dicok], 1
.r:     ret
.n:     inc     byte [drwi]
        cmp     byte [drwi], 100
        jb      .l
        ret

; AX = 最初の LBA, CX = バイト数, DX = 読み込み先のセグメント (0 から)
read_sectors:
        xor     di, di
.l:     call    hd_read
        jc      .r
        push    cx
        push    es
        mov     es, dx
        mov     si, secbuf
        mov     cx, 256
        rep     movsw
        pop     es
        pop     cx
        inc     ax
        sub     cx, 512
        ja      .l
        clc
.r:     ret

; AX = 最初の LBA, CX = バイト数, TSEG:0000 から書く
write_sectors:
        xor     si, si
.l:     push    cx
        push    si
        push    ds
        push    ds
        pop     es
        mov     di, secbuf
        mov     cx, TSEG
        mov     ds, cx
        mov     cx, 256
        rep     movsw
        pop     ds
        pop     si
        pop     cx
        add     si, 512
        call    hd_write
        jc      .r
        inc     ax
        sub     cx, 512
        ja      .l
        clc
.r:     ret

; ラベルを書く: AL = 種類, SI = 説明1行目, BX = 説明2行目 (0 = なし)
; 名前 = namebuf (12, 空白で埋めたもの), 大きさ = fsize
write_label:
        push    bx
        push    si
        push    ax
        push    ds
        pop     es
        mov     di, secbuf
        mov     cx, 256
        xor     ax, ax
        rep     stosw
        mov     si, namebuf
        mov     di, secbuf
        mov     cx, 12
        rep     movsb
        pop     ax
        mov     [secbuf + 12], al
        mov     ax, [fsize]
        mov     [secbuf + 13], ax
        mov     word [secbuf + 15], 0
        mov     di, secbuf + 17
        mov     cx, 120
        mov     al, ' '
        rep     stosb
        pop     si
        mov     di, secbuf + 17
        call    .cp
        pop     si
        test    si, si
        jz      .w
        mov     di, secbuf + 17 + 30
        call    .cp
.w:     mov     al, [dsel]
        call    hd_dlba
        add     ax, 255
        jmp     hd_write
.cp:    lodsb
        test    al, al
        jz      .e
        stosb
        jmp     .cp
.e:     ret

; dsel のラベルを読んで、空なら CF=0
check_empty:
        mov     al, [dsel]
        call    hd_dlba
        add     ax, 255
        call    hd_read
        jc      .no
        mov     al, [secbuf + 12]
        cmp     al, 1
        jb      .ok
        cmp     al, 4
        jbe     .no
.ok:    clc
        ret
.no:    stc
        ret

; dsel が Wa-pro の文書 (T で、先頭が WAPRO1) なら CF=0、fsize = 大きさ
check_wadoc:
        mov     al, [dsel]
        call    hd_dlba
        add     ax, 255
        call    hd_read
        jc      .no
        cmp     byte [secbuf + 12], 2
        jne     .no
        cmp     word [secbuf + 15], 0
        jne     .no
        mov     ax, [secbuf + 13]
        cmp     ax, 8
        jb      .no
        cmp     ax, PMAX
        ja      .no
        mov     [fsize], ax
        mov     si, secbuf              ; 名前をおぼえておく
        mov     di, lblname
        push    ds
        pop     es
        mov     cx, 12
        rep     movsb
        mov     al, [dsel]
        call    hd_dlba
        call    hd_read
        jc      .no
        mov     si, secbuf
        mov     di, s_wamark
        mov     cx, 6
        repe    cmpsb
        jne     .no
        clc
        ret
.no:    stc
        ret

; ------------------------------------------------------------ 保存
; CF=0: 保存した
do_save:
        cmp     byte [nohdd], 0
        jne     .nohdd
        cmp     byte [curdrw], 0FFh
        je      .new
        cmp     byte [noconf], 0
        jne     .ov
        mov     word [mn_title], t_save ; 呼び出した文書: 同じ引き出しに上書き
        mov     byte [mn_drw], 1
        mov     word [mn_l1], 0
        mov     word [mn_l2], m_over2
        mov     byte [mn_n], 2
        mov     word [mn_ch], m_over_y
        mov     word [mn_ch + 2], m_no
        call    menu_dialog
        jc      .no
        test    al, al
        jnz     .no
.ov:    mov     al, [curdrw]
        mov     [dsel], al
        call    check_wadoc
        jc      .cant
        push    ds
        pop     es
        mov     si, docname
        mov     di, namebuf
        mov     cx, 12
        rep     movsb
        jmp     .write
.new:   xor     al, al
        call    cab_dialog
        jc      .no
        mov     [dsel], al
        call    check_empty
        jc      .cant
.write: call    ser_doc
        mov     al, [dsel]
        call    hd_dlba
        mov     cx, [fsize]
        call    write_sectors
        jc      .err
        mov     al, 2
        mov     si, n_text
        xor     bx, bx
        call    write_label
        jc      .err
        mov     al, [dsel]
        mov     [curdrw], al
        push    ds
        pop     es
        mov     si, namebuf
        mov     di, docname
        mov     cx, 12
        rep     movsb
        mov     byte [dirty], 0
        mov     word [msg], s_saved
        clc
        ret
.nohdd: mov     word [msg], s_nohdd
        stc
        ret
.cant:  mov     word [msg], s_cant
        stc
        ret
.err:   mov     word [msg], s_wrerr
.no:    stc
        ret

; ------------------------------------------------------------ 印刷
do_print:
        cmp     byte [nohdd], 0
        jne     do_save.nohdd
        mov     al, 1
        call    cab_dialog
        jc      .r
        mov     [dsel], al
        call    check_empty
        jc      do_save.cant
        call    build_print
        mov     byte [forcereset], 1    ; (字の割り当ての表を作業に使った)
        jnc     .w
        mov     word [msg], s_big
        ret
.w:     mov     al, [dsel]
        call    hd_dlba
        mov     cx, [fsize]
        call    write_sectors
        jc      do_save.err
        mov     al, 1
        mov     si, n_prt1
        mov     bx, n_prt2
        call    write_label
        jc      do_save.err
        mov     word [msg], s_printed
.r:     ret

; ------------------------------------------------------------ 呼出
do_load:
        cmp     byte [nohdd], 0
        jne     do_save.nohdd
        cmp     byte [dirty], 0
        je      .go
        mov     word [mn_title], t_load
        mov     byte [mn_drw], 0
        mov     word [mn_l1], m_chg
        mov     word [mn_l2], 0
        mov     byte [mn_n], 2
        mov     word [mn_ch], m_l_yes
        mov     word [mn_ch + 2], m_no
        call    menu_dialog
        jc      .r
        test    al, al
        jnz     .r
.go:    mov     al, 2
        call    cab_dialog
        jc      .r
        mov     [dsel], al
        call    check_wadoc
        jc      do_save.cant
        mov     al, [dsel]
        call    hd_dlba
        mov     cx, [fsize]
        mov     dx, TSEG
        call    read_sectors
        jnc     .p
        mov     word [msg], s_rderr
        ret
.p:     call    parse_doc
        mov     al, [dsel]
        mov     [curdrw], al
        push    ds
        pop     es
        mov     si, lblname
        mov     di, docname
        mov     cx, 12
        rep     movsb
        xor     ax, ax
        mov     [dirty], al
        mov     [page], al
        mov     [cmode], al
        mov     [pendlen], al
        mov     [cur], ax
        mov     byte [forcereset], 1
        mov     word [msg], s_loaded
.r:     ret

; ------------------------------------------------------------ 終了
; CF=1: 終わる
do_quit:
        cmp     byte [dirty], 0
        je      .yes
        mov     word [mn_title], t_quit
        mov     byte [mn_drw], 0
        mov     word [mn_l1], m_chg
        mov     word [mn_l2], 0
        mov     byte [mn_n], 3
        mov     word [mn_ch], m_q_save
        cmp     byte [curdrw], 0FFh     ; 呼び出した文書なら「上書き保存して終わる」
        je      .q
        mov     word [mn_ch], m_q_over
.q:
        mov     word [mn_ch + 2], m_q_nosave
        mov     word [mn_ch + 4], m_no
        call    menu_dialog
        jc      .no
        cmp     al, 1
        je      .yes
        ja      .no
        mov     byte [noconf], 1        ; 上書きの確認はもう済んでいる
        call    do_save
        mov     byte [noconf], 0
        jc      .no
.yes:   stc
        ret
.no:    clc
        ret

; ------------------------------------------------------------ 文書 ⇔ T
; 文書 → TSEG: "WAPRO1" CR LF, ページの文章 (Shift_JIS, 改行は CR LF), ページの間に FF
ser_doc:
        mov     ax, TSEG
        mov     es, ax
        xor     di, di
        mov     si, s_wamark
        mov     cx, 6
        rep     movsb
        mov     ax, 0A0Dh
        stosw
        xor     bx, bx                  ; ページ
.p:     cmp     bl, [npages]
        jae     .e
        test    bx, bx
        jz      .p1
        mov     al, 0Ch
        stosb
.p1:    push    bx
        shl     bx, 1
        mov     cx, [pglen + bx]
        shr     bx, 1
        mov     ax, PGBYTES
        mul     bx
        mov     si, ax
        push    ds
        mov     ds, [cs:docseg]
        jcxz    .pe
.w:     lodsw
        cmp     ax, 0Dh
        jne     .w1
        mov     ax, 0A0Dh
        stosw
        jmp     .wn
.w1:    test    ah, ah
        jz      .w2
        xchg    al, ah
        stosw
        jmp     .wn
.w2:    stosb
.wn:    loop    .w
.pe:    pop     ds
        pop     bx
        inc     bx
        jmp     .p
.e:     mov     [fsize], di
        ret

; TSEG (fsize バイト) → 文書
parse_doc:
        xor     ax, ax
        mov     [page], al
        mov     di, pglen
        mov     cx, MAXPG
        push    ds
        pop     es
        rep     stosw
        mov     byte [npages], 1
        mov     si, 8                   ; "WAPRO1" CR LF の後ろ
.l:     cmp     si, [fsize]
        jae     .e
        push    ds
        mov     ax, TSEG
        mov     ds, ax
        lodsb
        pop     ds
        cmp     al, 0Ah
        je      .l                      ; LF は読み飛ばす (CR で改行)
        cmp     al, 0Ch
        jne     .c
        mov     al, [npages]            ; 次のページ
        cmp     al, MAXPG
        jae     .l
        inc     byte [npages]
        mov     [page], al
        jmp     .l
.c:     xor     ah, ah
        cmp     al, 0Dh
        je      .put
        cmp     al, 81h
        jb      .a
        cmp     al, 0A0h
        jb      .two
        cmp     al, 0E0h
        jb      .l
.two:   mov     ah, al
        push    ds
        mov     dx, TSEG
        mov     ds, dx
        lodsb
        pop     ds
        jmp     .put
.a:     cmp     al, 20h
        jb      .l
.put:   push    si
        push    ax
        call    pg_len
        cmp     ax, MAXW
        pop     ax
        jae     .skip
        mov     [cur], ax               ; (末尾に足す)
        call    pg_len
        xchg    ax, [cur]
        call    ins_word
.skip:  pop     si
        jmp     .l
.e:     mov     byte [page], 0
        mov     word [cur], 0
        ret

; ------------------------------------------------------------ 印刷データを作る
; TSEG: 表示プログラム + "WAPRO-PRT" ページ数 K 字形 x K 字の並び。CF=1: 大きすぎる
build_print:
        mov     ax, TSEG                ; 表示プログラム
        mov     es, ax
        xor     di, di
        mov     si, prtview
        mov     cx, PRTVIEW_LEN
        rep     movsb
        mov     si, s_prtmark
        mov     cx, 9
        rep     movsb
        mov     al, [npages]
        xor     ah, ah
        stosw
        mov     [kpos], di
        stosw
        push    ds                      ; 使った字形にしるし (slotof を作業に使う)
        pop     es
        mov     di, slotof
        mov     cx, NGLYPH
        xor     ax, ax
        rep     stosw
        mov     byte [bpass], 0
        call    walk_doc
        mov     ax, TSEG                ; 番号の順に字形を書き出す
        mov     es, ax
        mov     di, [kpos]
        add     di, 2
        xor     bx, bx
        xor     dx, dx                  ; K
.g:     cmp     word [slotof + bx], 0
        je      .gn
        inc     dx
        mov     [slotof + bx], dx
        mov     si, bx
        shl     si, 1
        shl     si, 1
        add     si, font
        mov     cx, 4
        rep     movsw
.gn:    add     bx, 2
        cmp     bx, NGLYPH * 2
        jb      .g
        mov     bx, [kpos]
        mov     [es:bx], dx
        mov     [opos], di
        mov     byte [bpass], 1         ; 字の並び
        call    walk_doc
        cmp     byte [bbig], 0
        jne     .big
        mov     ax, [opos]
        mov     [fsize], ax
        clc
        ret
.big:   stc
        ret

; 文書の全部の字を見る。bpass 0: 字形にしるし / 1: 字の並びを書く
walk_doc:
        mov     byte [bbig], 0
        xor     bx, bx
.p:     cmp     bl, [npages]
        jae     .e
        push    bx
        shl     bx, 1
        mov     cx, [pglen + bx]
        shr     bx, 1
        mov     ax, PGBYTES
        mul     bx
        mov     si, ax
        jcxz    .pe
.w:     push    cx
        push    ds
        mov     ds, [cs:docseg]
        lodsw
        pop     ds
        cmp     ax, 0Dh
        je      .tok
        test    ah, ah
        jz      .tok
        xchg    al, ah
        call    sjis_glyph
        jc      .tok
        mov     bx, ax
        shl     bx, 1
        cmp     byte [bpass], 0
        jne     .id
        mov     word [slotof + bx], 1
        jmp     .nx
.id:    mov     ax, [slotof + bx]
        dec     ax
        or      ax, 8000h
.tok:   cmp     byte [bpass], 0
        je      .nx
        call    .out
.nx:    pop     cx
        loop    .w
.pe:    cmp     byte [bpass], 0
        je      .pn
        mov     ax, 000Ch
        call    .out
.pn:    pop     bx
        inc     bx
        jmp     .p
.e:     ret
.out:   mov     di, [opos]
        cmp     di, PMAX - 2
        jb      .o
        mov     byte [bbig], 1
        ret
.o:     push    es
        mov     dx, TSEG
        mov     es, dx
        stosw
        pop     es
        mov     [opos], di
        ret

; ------------------------------------------------------------ ウィンドウ
; AL = 0 保存 / 1 印刷 / 2 呼出。CF=1: やめた。AL = 引き出し (0-99)
cab_dialog:
        mov     [cab_mode], al
        mov     byte [win], 1
        mov     byte [cab_stage], 0
        mov     word [cab_msg], 0
.rd:    call    cab_read
        mov     bl, [cab_sel]           ; 選べない引き出しなら、最初に選べるものへ
        xor     bh, bh
        cmp     byte [cab_use + bx], 0
        jne     .lp
        xor     bx, bx
.fs:    cmp     byte [cab_use + bx], 0
        jne     .fo
        inc     bx
        cmp     bx, 10
        jb      .fs
        jmp     .lp
.fo:    mov     [cab_sel], bl
.lp:    call    render
        mov     word [cab_msg], 0
        xor     ah, ah
        int     16h
        cmp     byte [cab_stage], 0
        jne     .name
        cmp     al, 1Bh
        je      .cancel
        cmp     ah, 4Dh                 ; → 次のキャビネット
        jne     .k1
        cmp     byte [cab_no], 9
        jae     .lp
        inc     byte [cab_no]
        jmp     .rd
.k1:    cmp     ah, 4Bh
        jne     .k2
        cmp     byte [cab_no], 0
        je      .lp
        dec     byte [cab_no]
        jmp     .rd
.k2:    cmp     ah, 50h
        jne     .k3
        cmp     byte [cab_sel], 9
        jae     .lp
        inc     byte [cab_sel]
        jmp     .lp
.k3:    cmp     ah, 48h
        jne     .k4
        cmp     byte [cab_sel], 0
        je      .lp
        dec     byte [cab_sel]
        jmp     .lp
.k4:    cmp     al, 0Dh
        jne     .lp
        mov     bl, [cab_sel]
        xor     bh, bh
        cmp     byte [cab_use + bx], 0
        jne     .ok
        mov     word [cab_msg], s_cant
        jmp     .lp
.ok:    cmp     byte [cab_mode], 2
        je      .done
        mov     byte [cab_stage], 1     ; 名前を入れる
        mov     byte [namelen], 0
        jmp     .lp
.name:  cmp     al, 1Bh
        jne     .n1
        mov     byte [cab_stage], 0
        jmp     .lp
.n1:    cmp     al, 0Dh
        jne     .n2
        cmp     byte [namelen], 0
        je      .lp
        mov     bl, [namelen]           ; 残りは空白
        xor     bh, bh
.pad:   cmp     bx, 12
        jae     .done
        mov     byte [namebuf + bx], ' '
        inc     bx
        jmp     .pad
.n2:    cmp     al, 08h
        jne     .n3
        cmp     byte [namelen], 0
        je      .lp
        dec     byte [namelen]
        jmp     .lp
.n3:    cmp     byte [namelen], 12
        jae     .lp
        cmp     al, '0'
        jb      .lp
        cmp     al, '9'
        jbe     .ch
        cmp     al, 'A'
        jb      .lp
        cmp     al, 'Z'
        jbe     .ch
        cmp     al, 'a'
        jb      .lp
        cmp     al, 'z'
        ja      .lp
.ch:    mov     bl, [namelen]
        xor     bh, bh
        mov     [namebuf + bx], al
        inc     byte [namelen]
        jmp     .lp
.done:  mov     byte [win], 0
        mov     al, [cab_no]
        mov     ah, 10
        mul     ah
        add     al, [cab_sel]
        clc
        ret
.cancel: mov    byte [win], 0
        stc
        ret

; 今のキャビネットの10個の引き出しのラベルを読む
cab_read:
        mov     byte [ci], 0
.l:     mov     al, [cab_no]
        mov     ah, 10
        mul     ah
        add     al, [ci]
        mov     [drwi], al
        call    hd_dlba
        add     ax, 255
        call    hd_read
        mov     cl, 0FFh
        jc      .k
        mov     cl, [secbuf + 12]
        cmp     cl, 1
        jb      .em
        cmp     cl, 4
        jbe     .k
.em:    xor     cl, cl
.k:     mov     bl, [ci]
        xor     bh, bh
        mov     [cab_kind + bx], cl
        mov     byte [cab_wa + bx], 0
        mov     al, bl                  ; 名前
        mov     ah, 12
        mul     ah
        mov     di, ax
        add     di, cab_name
        push    ds
        pop     es
        mov     si, secbuf
        mov     cx, 12
        rep     movsb
        cmp     byte [cab_kind + bx], 2 ; T なら Wa-pro の文書か見る
        jne     .u
        mov     al, [drwi]
        call    hd_dlba
        call    hd_read
        jc      .u
        mov     si, secbuf
        mov     di, s_wamark
        mov     cx, 6
        repe    cmpsb
        jne     .u
        mov     byte [cab_wa + bx], 1
.u:     xor     al, al                  ; 選べるか
        cmp     byte [cab_mode], 2
        je      .ld
        cmp     byte [cab_kind + bx], 0
        jne     .s
        inc     al
        jmp     .s
.ld:    mov     al, [cab_wa + bx]
.s:     mov     [cab_use + bx], al
        inc     byte [ci]
        cmp     byte [ci], 10
        jb      .l
        ret

; 選ぶもの (mn_*) のウィンドウ。CF=1: やめた。AL = 選んだ番号
menu_dialog:
        mov     byte [win], 2
        mov     byte [mn_sel], 0
.lp:    call    render
        xor     ah, ah
        int     16h
        cmp     al, 1Bh
        je      .c
        cmp     al, 0Dh
        je      .ok
        cmp     ah, 50h
        jne     .u
        mov     al, [mn_sel]
        inc     al
        cmp     al, [mn_n]
        jae     .lp
        mov     [mn_sel], al
        jmp     .lp
.u:     cmp     ah, 48h
        jne     .lp
        cmp     byte [mn_sel], 0
        je      .lp
        dec     byte [mn_sel]
        jmp     .lp
.ok:    mov     byte [win], 0
        mov     al, [mn_sel]
        clc
        ret
.c:     mov     byte [win], 0
        stc
        ret

; ------------------------------------------------------------ ウィンドウを描く
; DH = 行, DL = 桁 → DI = scrbuf の中の位置
rcofs:
        push    ax
        mov     al, dh
        mov     ah, COLS
        mul     ah
        add     al, dl
        adc     ah, 0
        shl     ax, 1
        mov     di, ax
        pop     ax
        ret

; 枠: DH=上, DL=左, CH=高さ, CL=幅, SI=題 (4字ぶん)
frame:
        mov     [fr_t], dh
        mov     [fr_l], dl
        mov     [fr_h], ch
        mov     [fr_w], cl
        push    si
        xor     bx, bx                  ; BH = 行
.r:     push    dx
        add     dh, bh
        call    rcofs
        pop     dx
        mov     cl, [fr_w]
        xor     ch, ch
        mov     ax, (A_WIN << 8) | ' '
        test    bh, bh
        jnz     .f
        mov     al, CH_STRP             ; いちばん上は横じま
.f:     mov     [scrbuf + di], ax
        add     di, 2
        loop    .f
        test    bh, bh                  ; 右の影 (DI = 右端の次)
        jz      .ns
        mov     word [scrbuf + di], (A_SHD << 8) | ' '
.ns:    inc     bh
        cmp     bh, [fr_h]
        jb      .r
        add     dh, bh                  ; 下の影
        inc     dl
        call    rcofs
        mov     cl, [fr_w]
        xor     ch, ch
.b:     mov     word [scrbuf + di], (A_SHD << 8) | ' '
        add     di, 2
        loop    .b
        pop     si                      ; 題 (真ん中)
        mov     dh, [fr_t]
        mov     dl, [fr_w]
        sub     dl, 4
        shr     dl, 1
        add     dl, [fr_l]
        call    rcofs
        mov     bl, A_WIN
        jmp     puts

; 文字列 SI を DH 行 DL 桁に属性 BL で
wputs:
        call    rcofs
        jmp     puts

draw_win:
        cmp     byte [win], 1
        je      draw_cab
        cmp     byte [win], 2
        je      draw_menu
        ret

draw_cab:
        mov     bl, [cab_mode]
        xor     bh, bh
        shl     bx, 1
        mov     si, [cab_titles + bx]
        push    bx
        mov     dx, (3 << 8) | 3
        mov     cx, (18 << 8) | 34
        call    frame
        pop     bx
        mov     si, [cab_guides + bx]   ; ◎案内
        cmp     byte [cab_stage], 0
        je      .g
        mov     si, g_name
.g:     mov     dx, (5 << 8) | 5
        mov     bl, A_WIN
        call    wputs
        mov     dx, (7 << 8) | 5        ; キャビネット 0  ←→で切り替え
        mov     si, s_cab
        call    wputs
        add     di, 2
        mov     al, [cab_no]
        add     al, '0'
        mov     ah, A_WIN
        mov     [scrbuf + di], ax
        add     di, 6
        mov     si, s_lr
        call    puts
        xor     cx, cx                  ; 10個の引き出し
.d:     push    cx
        mov     bx, cx
        mov     ah, A_WIN
        cmp     byte [cab_use + bx], 0
        jne     .a
        mov     ah, A_WDIM
.a:     cmp     cl, [cab_sel]
        jne     .a2
        cmp     byte [cab_stage], 0
        jne     .a2
        mov     ah, A_WREV
.a2:    mov     [rowattr], ah
        mov     dh, cl
        add     dh, 8
        mov     dl, 4
        call    rcofs
        mov     cx, 31                  ; 行の地
        mov     al, ' '
.bg:    mov     [scrbuf + di], ax
        add     di, 2
        loop    .bg
        pop     cx
        push    cx
        mov     dl, 4
        call    rcofs
        cmp     cl, [cab_sel]           ; ▶
        jne     .nm
        mov     al, CH_SEL
        mov     [scrbuf + di], ax
.nm:    add     di, 2
        mov     al, [cab_no]            ; 番号 2桁
        add     al, '0'
        mov     [scrbuf + di], ax
        mov     al, cl
        add     al, '0'
        mov     [scrbuf + di + 2], ax
        add     di, 6
        mov     bx, cx
        mov     bl, [cab_kind + bx]
        test    bl, bl
        jnz     .nn
        mov     si, s_empty
        mov     bl, ah
        call    puts
        jmp     .dn
.nn:    mov     al, cl                  ; 名前 12字
        mov     ah, 12
        mul     ah
        mov     si, ax
        add     si, cab_name
        mov     ah, [rowattr]
        mov     cx, 12
.c:     lodsb
        cmp     al, 20h
        jb      .q
        cmp     al, 7Eh
        jbe     .cw
.q:     mov     al, '.'
.cw:    mov     [scrbuf + di], ax
        add     di, 2
        loop    .c
        add     di, 2
        pop     cx
        push    cx
        mov     bx, cx
        mov     al, [cab_kind + bx]     ; 種類 P T I B
        dec     al
        cmp     al, 4
        jb      .kl
        mov     al, 4
.kl:    xor     ah, ah
        mov     si, ax
        mov     al, [s_kinds + si]
        mov     ah, [rowattr]
        mov     [scrbuf + di], ax
        add     di, 4
        cmp     byte [cab_wa + bx], 0
        je      .dn
        mov     si, s_wadoc
        mov     bl, [rowattr]
        call    puts
.dn:    pop     cx
        inc     cx
        cmp     cx, 10
        jb      .d
        cmp     byte [cab_stage], 0     ; 名前の欄
        je      .msg
        mov     dx, (18 << 8) | 5
        mov     si, s_name
        mov     bl, A_WIN
        call    wputs
        add     di, 2
        xor     bx, bx
.nf:    mov     ax, (A_WREV << 8) | ' '
        cmp     bl, [namelen]
        jae     .nf2
        mov     al, [namebuf + bx]
        jmp     .nf3
.nf2:   jne     .nf3
        mov     ax, (A_WIN << 8) | '_'
.nf3:   mov     [scrbuf + di], ax
        add     di, 2
        inc     bx
        cmp     bx, 12
        jb      .nf
.msg:   mov     si, [cab_msg]
        test    si, si
        jnz     .m
        mov     si, s_keys
.m:     mov     dx, (19 << 8) | 5
        mov     bl, A_WIN
        jmp     wputs

draw_menu:
        mov     si, [mn_title]
        mov     dx, (6 << 8) | 5
        mov     cx, (11 << 8) | 30
        call    frame
        mov     dx, (8 << 8) | 7
        mov     bl, A_WIN
        cmp     byte [mn_drw], 0
        je      .l1
        mov     si, m_drw               ; 引き出し23 NAME
        call    wputs
        mov     al, [curdrw]
        aam
        add     ax, 3030h
        xchg    al, ah
        mov     [numbuf], ax
        mov     ah, A_WIN
        mov     [scrbuf + di], ax
        mov     al, [numbuf + 1]
        mov     [scrbuf + di + 2], ax
        add     di, 6
        mov     si, docname
        mov     cx, 12
.dn:    lodsb
        mov     [scrbuf + di], ax
        add     di, 2
        loop    .dn
        jmp     .l2
.l1:    mov     si, [mn_l1]
        call    wputs
.l2:    mov     si, [mn_l2]
        test    si, si
        jz      .l3
        mov     dx, (9 << 8) | 7
        mov     bl, A_WIN
        call    wputs
.l3:    xor     cx, cx                  ; 選ぶもの
.c:     cmp     cl, [mn_n]
        jae     .k
        push    cx
        mov     dh, cl
        add     dh, 11
        mov     dl, 6
        call    rcofs
        mov     ah, A_WIN
        cmp     cl, [mn_sel]
        jne     .c1
        mov     ah, A_WREV
.c1:    mov     bl, ah
        push    cx
        mov     cx, 26
        mov     al, ' '
.cb:    mov     [scrbuf + di], ax
        add     di, 2
        loop    .cb
        pop     cx
        mov     dl, 7
        call    rcofs
        cmp     cl, [mn_sel]
        jne     .c2
        mov     word [scrbuf + di], (A_WREV << 8) | CH_SEL
.c2:    add     di, 2
        mov     si, cx
        shl     si, 1
        mov     si, [mn_ch + si]
        call    puts
        pop     cx
        inc     cx
        jmp     .c
.k:     mov     dx, (15 << 8) | 7
        mov     si, s_keys
        mov     bl, A_WIN
        jmp     wputs

cab_titles: dw  t_save, t_print, t_load
cab_guides: dw  g_save, g_print, g_load
s_kinds:    db  'PTIB?'
s_wamark:   db  'WAPRO1'
s_prtmark:  db  'WAPRO-PRT'
s_dicmark:  db  'WAPRO-DIC'
n_text:     db  'Wa-pro Text Data', 0
n_prt1:     db  'Wa-pro Print on Screen', 0
n_prt2:     db  'To see, Run this Data', 0

prtview:    incbin "prtview.bin"
PRTVIEW_LEN equ $ - prtview
