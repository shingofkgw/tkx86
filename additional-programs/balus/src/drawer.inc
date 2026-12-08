;=====================================================================
;  drawer.inc - BALUS: the TKx86 disk, the drawers and their pop-up
;
;  The TKx86 disk is found as Picture Viewer / Drawer to USB find it:
;  the drive whose LBA 1 starts with the same 256 bytes as 1000:0100.
;  (Done once at the start, before anything in TKx86 can be changed.)
;  Drawer d (0-99): LBA 512 + d * 256 .. +254 = data, +255 = label.
;  Label: name 12 | kind 1 (1 P, 2 T, 3 I, 4 B) | size 4 | note 120 | 0
;=====================================================================

hd_drv          db 0FFh         ; the TKx86 disk (0FFh = not found)
hd_ext          db 0
hd_op           db 0            ; 0 = read, 1 = write
hd_spt          dw 63
hd_heads        dw 16
hd_dap          db 16, 0
                dw 1
hd_dap_off      dw 0
hd_dap_seg      dw 0
hd_dap_lba      dw 0, 0, 0, 0
hd_bseg         dw WSEG         ; where a sector goes / comes from
hd_boff         dw W_SEC

; DL = drive: LBA functions? CHS geometry.
hd_init:
        mov     [hd_drv], dl
        mov     byte [hd_ext], 0
        mov     word [hd_spt], 63
        mov     word [hd_heads], 16
        mov     ah, 41h
        mov     bx, 55AAh
        int     13h
        jc      .c
        cmp     bx, 0AA55h
        jne     .c
        test    cl, 1
        jz      .c
        mov     byte [hd_ext], 1
.c:     push    es
        mov     ah, 08h
        mov     dl, [hd_drv]
        xor     di, di
        int     13h
        pop     es
        jc      .r
        mov     al, cl
        and     ax, 003Fh
        jz      .r
        mov     [hd_spt], ax
        mov     al, dh
        xor     ah, ah
        inc     ax
        mov     [hd_heads], ax
.r:     ret

; find the TKx86 disk among 80h-83h. CF = 1: not found
find_hdd:
        mov     dl, 80h
.l:     push    dx
        call    hd_init
        call    hd_sec_buf
        mov     ax, 1
        call    hd_read
        jc      .n
        push    ds
        push    es
        mov     ax, WSEG
        mov     ds, ax
        mov     ax, TKX_SEG
        mov     es, ax
        mov     si, W_SEC
        mov     di, 0100h
        mov     cx, 128
        cld
        repe    cmpsw
        pop     es
        pop     ds
        jne     .n
        pop     dx
        clc
        ret
.n:     pop     dx
        inc     dl
        cmp     dl, 84h
        jb      .l
        mov     byte [hd_drv], 0FFh
        stc
        ret

hd_sec_buf:                             ; the sector buffer of BALUS
        mov     word [hd_bseg], WSEG
        mov     word [hd_boff], W_SEC
        ret

hd_read:                                ; AX = LBA -> [hd_bseg]:[hd_boff]. CF = 1: failed
        mov     byte [hd_op], 0
        jmp     hd_rw
hd_write:
        mov     byte [hd_op], 1
hd_rw:                                  ; keeps the registers (3 tries)
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di
        push    es
        mov     di, 3
.try:   cmp     byte [hd_ext], 0
        je      .chs
        mov     [hd_dap_lba], ax
        mov     cx, [hd_bseg]
        mov     [hd_dap_seg], cx
        mov     cx, [hd_boff]
        mov     [hd_dap_off], cx
        push    ax
        mov     si, hd_dap
        mov     dl, [hd_drv]
        mov     ah, 42h
        add     ah, [hd_op]
        xor     al, al
        int     13h
        pop     ax
        jnc     .ok
        jmp     .again
.chs:   push    ax
        xor     dx, dx
        div     word [hd_spt]
        inc     dx
        mov     cl, dl
        xor     dx, dx
        div     word [hd_heads]
        cmp     ax, 1024
        jae     .big
        mov     ch, al
        mov     bl, ah
        ror     bl, 1
        ror     bl, 1
        and     bl, 0C0h
        or      cl, bl
        mov     dh, dl
        mov     dl, [hd_drv]
        mov     es, [hd_bseg]
        mov     bx, [hd_boff]
        mov     ah, 02h
        add     ah, [hd_op]
        mov     al, 1
        int     13h
        pop     ax
        jnc     .ok
        jmp     .again
.big:   pop     ax
        jmp     .fail
.again: dec     di
        jz      .fail
        push    ax
        xor     ah, ah
        mov     dl, [hd_drv]
        int     13h
        pop     ax
        jmp     .try
.fail:  stc
        jmp     .out
.ok:    clc
.out:   pop     es
        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

; AL = drawer 0-99 -> AX = the LBA of its first sector
hd_dlba:
        xor     ah, ah
        add     ax, 2
        xchg    al, ah
        ret

; read the label of drawer AL -> W_SEC; lb_kind / lb_size / lb_name. CF = 1: failed
read_label:
        push    ax
        call    hd_dlba
        add     ax, 255
        call    hd_sec_buf
        call    hd_read
        pop     ax
        jc      .r
        push    ds
        push    es
        mov     bx, WSEG
        mov     ds, bx
        push    cs
        pop     es
        mov     si, W_SEC
        mov     di, lb_name
        mov     cx, 12
        cld
        rep     movsb
        lodsb
        mov     [es:lb_kind], al
        lodsw
        mov     [es:lb_size], ax
        lodsw
        mov     [es:lb_size + 2], ax
        pop     es
        pop     ds
        mov     byte [lb_name + 12], 0
        clc
.r:     ret

lb_name         times 13 db 0
lb_kind         db 0
lb_size         dw 0, 0

; ---- the pop-up of the drawers ---------------------------------------------------
; [ Load: Cabinet No. 0 (← →) ] / [ Save: Cabinet No. 0 (← →) ], a blank line above and
; below the 10 drawers. Load: P and I programs can be chosen. Save: an empty drawer
; (a name typed at the blinking cursor, as TKx86 does it) or a P / I one (asks Y/N).
; AL = 0 choose a program (Load), 1 choose where to save (Save)
; Out: CF = 0: AL = the drawer (and for Save: dp_name = the name typed, if empty)
;      CF = 1: Esc
DP_TOP          equ 5
DP_LEFT         equ 22
DP_RIGHT        equ 57
DP_ROW0         equ DP_TOP + 2          ; drawer x0 (a blank line under the title)
DP_BOTTOM       equ DP_ROW0 + 11        ; (and one above the bottom line)
DP_BLINK        equ 9                   ; ticks a phase (about 0.5 s), as TKx86

drawer_popup:
        mov     [dp_mode], al
        mov     byte [dp_name], 0
        mov     byte [dp_nlen], 0
.cab:   call    dp_read_cab
.draw:  call    dp_draw
.key:   call    dp_get_key
        cmp     al, 1Bh
        je      .esc
        cmp     ah, 48h
        je      .up
        cmp     ah, 50h
        je      .down
        cmp     ah, 4Bh
        je      .left
        cmp     ah, 4Dh
        je      .right
        cmp     al, 0Dh
        je      .enter
        cmp     byte [dp_mode], 1       ; Save on an empty drawer: the name
        jne     .key
        call    dp_cur_empty
        jne     .key
        cmp     al, 8
        je      .bs
        cmp     al, ' '
        jb      .key
        cmp     al, 7Eh
        ja      .key
        mov     bl, [dp_nlen]
        cmp     bl, 12
        jae     .key
        xor     bh, bh
        mov     [dp_name + bx], al
        mov     byte [dp_name + bx + 1], 0
        inc     byte [dp_nlen]
        jmp     .draw
.bs:    mov     bl, [dp_nlen]
        or      bl, bl
        jz      .key
        dec     bl
        mov     [dp_nlen], bl
        xor     bh, bh
        mov     byte [dp_name + bx], 0
        jmp     .draw
.up:    cmp     byte [dp_sel], 0
        je      .key
        dec     byte [dp_sel]
        jmp     .draw
.down:  cmp     byte [dp_sel], 9
        jae     .key
        inc     byte [dp_sel]
        jmp     .draw
.left:  cmp     byte [dp_cab], 0
        je      .key
        dec     byte [dp_cab]
        jmp     .cab
.right: cmp     byte [dp_cab], 9
        jae     .key
        inc     byte [dp_cab]
        jmp     .cab
.enter: call    dp_cur_kind
        cmp     byte [dp_mode], 0
        jne     .es
        call    dp_is_prog              ; Load: a P or I drawer only
        jne     .key
        jmp     .ok
.es:    or      al, al                  ; Save: an empty one (with a name) ..
        jnz     .full
        cmp     byte [dp_nlen], 0
        je      .key
        jmp     .ok
.full:  call    dp_is_prog              ; .. or a P / I drawer (F9 asks Y/N first)
        jne     .key
.ok:    call    dp_cur_no
        clc
        ret
.esc:   stc
        ret

dp_is_prog:                             ; AL = a kind: ZF = 1 if P or I
        cmp     al, 1
        je      .r
        cmp     al, 3
.r:     ret

; a key, the cursor blinking meanwhile (Save, on an empty drawer)
dp_get_key:
        call    tick_now
        mov     [dp_tick], dx
        mov     byte [dp_lit], 1
        call    dp_cursor
.w:     mov     ah, 1
        int     16h
        jnz     .k
        call    tick_now
        mov     ax, dx
        sub     ax, [dp_tick]
        cmp     ax, DP_BLINK
        jb      .w
        mov     [dp_tick], dx
        xor     byte [dp_lit], 1
        call    dp_cursor
        jmp     .w
.k:     xor     ah, ah
        int     16h
        ret

dp_cursor:                              ; the cursor cell: lit = blue on gray, else white
        mov     di, [dp_cur_di]
        or      di, di
        jz      .r
        push    es
        mov     ax, VSEG
        mov     es, ax
        mov     al, A_TEXT
        cmp     byte [dp_lit], 0
        je      .w
        mov     al, A_SEL
.w:     mov     [es:di + 1], al
        pop     es
.r:     ret

dp_tick         dw 0
dp_lit          db 0
dp_cur_di       dw 0            ; where the cursor is (0: none)
dp_mode         db 0
dp_cab          db 0
dp_sel          db 0
dp_nlen         db 0
dp_name         times 13 db 0
dp_kinds        times 10 db 0
dp_names        times 10 * 13 db 0

dp_cur_no:                              ; AL = the drawer under the ">"
        mov     al, [dp_cab]
        mov     ah, 10
        mul     ah
        add     al, [dp_sel]
        ret
dp_cur_kind:                            ; AL = its kind (0 = empty)
        mov     bl, [dp_sel]
        xor     bh, bh
        mov     al, [dp_kinds + bx]
        ret
dp_cur_empty:                           ; ZF = 1 if it is empty
        push    ax
        call    dp_cur_kind
        or      al, al
        pop     ax
        ret

dp_read_cab:                            ; the 10 labels of this cabinet
        xor     cx, cx
.l:     mov     al, [dp_cab]
        mov     ah, 10
        mul     ah
        add     al, cl
        push    cx
        call    read_label
        pop     cx
        mov     bx, cx
        mov     al, 0FFh                ; (cannot read: shown as ??)
        jc      .k
        mov     al, [lb_kind]
        cmp     al, 4
        jbe     .k
        xor     al, al
.k:     mov     [dp_kinds + bx], al
        mov     ax, 13
        mul     cl
        mov     di, ax
        add     di, dp_names
        mov     si, lb_name
        push    cx
        mov     cx, 13
        push    es
        push    cs
        pop     es
        cld
        rep     movsb
        pop     es
        pop     cx
        inc     cx
        cmp     cx, 10
        jb      .l
        ret

dp_draw:
        push    es
        mov     ax, VSEG
        mov     es, ax
        mov     word [dp_cur_di], 0
        mov     dx, (DP_BOTTOM << 8) | DP_TOP
        mov     bx, (DP_RIGHT << 8) | DP_LEFT
        push    bx
        push    dx
        inc     dl
        dec     dh
        inc     bl
        dec     bh
        call    clear_box
        pop     dx
        pop     bx
        mov     al, 1
        call    frame
        mov     ax, ((DP_LEFT + 2) << 8) | DP_TOP   ; [ Load: Cabinet No. 0 (← →) ]
        call    at_rc
        mov     si, s_dp_load
        cmp     byte [dp_mode], 0
        je      .t
        mov     si, s_dp_save
.t:     mov     ah, A_FRAME
        call    put_s
        mov     si, s_dp_cab
        call    put_s
        mov     al, [dp_cab]
        add     al, '0'
        mov     ah, A_YEL
        stosw
        mov     ax, (A_FRAME << 8) | ' '
        stosw
        mov     si, s_dp_arrows
        mov     ah, A_BLUE
        call    put_s
        mov     si, s_dp_end
        mov     ah, A_FRAME
        call    put_s
        xor     cx, cx                  ; the 10 drawers
.l:     mov     al, cl
        add     al, DP_ROW0
        mov     ah, DP_LEFT + 2
        call    at_rc
        mov     bx, cx
        mov     dl, [dp_kinds + bx]
        mov     dh, A_TEXT              ; the colour of the row
        mov     al, dl
        call    dp_is_prog              ; P / I: can be chosen (Load and Save)
        je      .cc
        cmp     byte [dp_mode], 0
        je      .gy
        or      dl, dl                  ; Save: an empty one too
        jz      .cc
.gy:    mov     dh, A_GRAY
.cc:    cmp     cl, [dp_sel]
        jne     .ns
        mov     ax, (A_BLUE << 8) | '>'
        stosw
        cmp     dh, A_GRAY
        je      .sp
        mov     dh, A_YEL
        jmp     .sp
.ns:    mov     ax, (A_TEXT << 8) | ' '
        stosw
.sp:    mov     ax, (A_TEXT << 8) | ' '
        stosw
        mov     al, [dp_cab]            ; the number
        add     al, '0'
        mov     ah, dh
        stosw
        mov     al, cl
        add     al, '0'
        stosw
        mov     al, ' '
        stosw
        stosw
        mov     bx, cx
        mov     al, [dp_kinds + bx]
        call    dp_new_here             ; Save, an empty drawer under ">": its kind first
        jne     .kc
        mov     al, [prog_kind]
.kc:    mov     bx, kind_chars
        cmp     al, 4
        jbe     .kx
        xor     al, al
.kx:    xlatb
        stosw
        mov     al, ' '
        stosw
        stosw
        mov     ax, 13
        mul     cl
        mov     si, ax
        add     si, dp_names
        mov     bx, cx
        mov     al, [dp_kinds + bx]
        or      al, al
        jz      .empty
        cmp     al, 0FFh
        je      .empty
        mov     ah, dh
        push    cx
        mov     cx, 12
        call    put_sn
        pop     cx
        jmp     .nx
.empty: call    dp_new_here             ; the name being typed, then the cursor
        jne     .nx
        mov     si, dp_name
        mov     ah, A_YEL
        call    put_s
        mov     [dp_cur_di], di
        mov     ax, (A_SEL << 8) | ' '
        stosw
.nx:    inc     cx
        cmp     cx, 10
        jae     .done
        jmp     .l
.done:  pop     es
        ret

dp_new_here:                            ; ZF = 1: Save, row CL is the empty one under ">"
        push    ax
        cmp     byte [dp_mode], 1
        jne     .r
        cmp     cl, [dp_sel]
        jne     .r
        push    bx
        mov     bl, cl
        xor     bh, bh
        cmp     byte [dp_kinds + bx], 0
        pop     bx
.r:     pop     ax
        ret

kind_chars      db " PTIB"
s_dp_load       db "[ Load: ", 0
s_dp_save       db "[ Save: ", 0
s_dp_cab        db "Cabinet No. ", 0
s_dp_arrows     db "(", 1Bh, " ", 1Ah, ")", 0
s_dp_end        db " ]", 0
