; =====================================================================
;  DTU  -  TKx86 Drawer to USB ver.1 (an External program, P)
;
;  Writes the Data of one Drawer, as it is, into tkx86d.txt in the top
;  folder of the USB stick (FAT16 / FAT32), to take it to Windows / Linux.
;  An old tkx86d.txt is written over; if there is none, it is made.
;  Only the Data: no name, no Note, no kind. Nothing is written to the
;  TKx86 disk.
;
;  Loaded by TKx86 to 5000:0000. Ends with INT 20h. 8086 only.
;  The look is the same as the Picture Viewer:
;    the guide   a thin white frame, "[ Drawer to USB ver.1 ]" on top
;    the work    a thick yellow frame, "[ Title ]" in white. The chosen
;                row: a blue ">" and yellow text. Buttons: "[ ... ]".
;
;  Choose a Drawer   Cabinet No. 0-9 (<- ->), the 10 Drawers (with Data:
;                    white), [ Back to TKx86 ]
;  Write to USB      the Drawer, its size, the USB: [ Write to USB ] /
;                    [ Back to Drawers ]; after writing: the result,
;                    [ Back to Drawers ] / [ Back to TKx86 ]
;  Esc = one step back.
;
;  Build: nasm -f bin dtu.asm -o tkx86p.bin
;  Parts: usbfat.inc (the USB, FAT16 / FAT32), hdd.inc (the TKx86 disk)
; =====================================================================
        cpu     8086
        bits    16
        org     0

VR      equ     0B800h
A_W     equ     0Fh             ; white
A_Y     equ     0Eh             ; yellow
A_D     equ     08h             ; dark gray (cannot be chosen)
A_B     equ     09h             ; blue ">"
K_ENT   equ     0Dh
K_ESC   equ     1Bh

E_NOUSB  equ    2               ; the error numbers (texts: errs). 0 / 1: no error
E_READ   equ    3
E_WRITE  equ    4
E_FULL   equ    5
E_DFULL  equ    6
E_ISDIR  equ    7
E_CHECK  equ    8
E_DRAWER equ    9

MAXSIZE  equ    255 * 512       ; the Data of a Drawer: 130,560 bytes at most

%macro  LAYOUT 4
        mov     al, %1
        mov     ah, %2
        mov     bl, %3
        mov     bh, %4
        call    layout
%endmacro

start:
        cli                             ; the stack: 6000:FFFE (the BIOS uses it too)
        mov     ax, 6000h
        mov     ss, ax
        mov     sp, 0FFFEh
        sti
        cld
        mov     di, bss_start           ; .bss is not cleared: clear it
        mov     cx, bss_end - bss_start
        xor     al, al
        rep     stosb
        mov     byte [cab_seek], 1
        call    find_hdd
        jnc     pick_flow

; ---------------------------------------------------------------------
;  no TKx86 disk: only Back
; ---------------------------------------------------------------------
        LAYOUT  61, 3, 2, 6
        mov     si, t_pick
        call    ui_frame
        mov     si, g_none
        call    guide_set
        xor     al, al
        mov     si, s_nohdd
        mov     ah, A_Y
        call    guide_line
        mov     word [m_items], nh_items
        mov     byte [m_n], 1
        mov     byte [m_back], 0FFh
        mov     byte [m_sel], 0
        call    first_row
        call    list_run
quit:   int     20h

; ---------------------------------------------------------------------
;  Choose a Drawer
; ---------------------------------------------------------------------
pick_flow:
        LAYOUT  61, 3, 1, 16
        mov     si, t_pick
        call    cab_screen
        jc      quit                    ; [ Back to TKx86 ] / Esc
        mov     [dsel], al
        mov     [x_drw], al
        call    hd_dlba                 ; its label
        add     ax, 255
        call    hd_read
        jc      .bad
        mov     al, [secbuf + 12]
        cmp     al, 1
        jb      .bad
        cmp     al, 4
        ja      .bad
        mov     [x_kind], al
        mov     si, secbuf              ; the name
        mov     di, x_name
        mov     cx, 12
        rep     movsb
        mov     ax, [secbuf + 13]       ; the size: 0 .. MAXSIZE
        mov     dx, [secbuf + 15]
        cmp     dx, MAXSIZE >> 16
        ja      .bad
        jb      .sz
        cmp     ax, MAXSIZE & 0FFFFh
        ja      .bad
.sz:    mov     [x_size], ax
        mov     [x_size + 2], dx
        jmp     write_flow
.bad:   mov     byte [cmsg], 2          ; "Cannot read this Drawer"
        jmp     pick_flow

; ---------------------------------------------------------------------
;  Write to USB
; ---------------------------------------------------------------------
write_flow:
        mov     byte [x_res], 0FFh      ; not written yet
        mov     byte [x_ust], 0FFh      ; the USB: being read
        call    w_draw
        call    u_find
        mov     al, E_NOUSB
        jc      .st
        call    u_look                  ; AL = 0 there, 1 not there, else an error
.st:    mov     [x_ust], al
.menu:  call    w_draw
        call    first_row
        add     al, 4
        mov     [m_row], al
        mov     byte [m_back], 0FFh
        mov     byte [m_sel], 0
        cmp     byte [x_res], 0FFh
        jne     .after
        cmp     byte [x_ust], 1
        ja      .onlyb
        mov     word [m_items], w_items ; [ Write to USB ] / [ Back to Drawers ]
        mov     byte [m_n], 2
        call    list_run
        jc      pick_flow
        cmp     al, 1
        je      pick_flow
        mov     byte [x_res], 0FEh      ; writing
        call    w_draw
        call    u_export
        mov     [x_res], al
        jmp     .menu
.onlyb: mov     word [m_items], b_items ; the USB cannot be used: only Back
        mov     byte [m_n], 1
        call    list_run
        jmp     pick_flow
.after: mov     word [m_items], a_items ; [ Back to Drawers ] / [ Back to TKx86 ]
        mov     byte [m_n], 2
        call    list_run
        jc      pick_flow
        cmp     al, 1
        je      quit
        jmp     pick_flow

; w_draw: the frames, the guide (or a message), the Drawer, the size, the USB
w_draw:
        LAYOUT  61, 3, 1, 11
        mov     si, t_write
        call    ui_frame
        ; the guide
        mov     al, [x_res]
        cmp     al, 0FFh
        je      .g1
        cmp     al, 0FEh
        jne     .g2
        mov     si, g_writing
        call    guide_set
        jmp     .work
.g2:    test    al, al
        jnz     .gerr
        mov     si, g_done              ; done
        call    guide_set
        xor     al, al
        mov     si, s_done
        mov     ah, A_Y
        call    guide_line
        jmp     .work
.g1:    mov     al, [x_ust]
        cmp     al, 0FFh
        je      .gr
        cmp     al, 1
        ja      .gerr
        mov     si, g_write
        call    guide_set
        jmp     .work
.gr:    mov     si, g_reading
        call    guide_set
        jmp     .work
.gerr:  xor     ah, ah                  ; AL = error: its lines, the first one yellow
        mov     bx, ax
        shl     bx, 1
        mov     si, [errs + bx]
        push    si
        mov     si, g_none
        call    guide_set
        pop     si
        xor     al, al
        mov     ah, A_Y
.gl:    cmp     byte [si], 0FFh
        je      .work
        call    guide_line
        mov     ah, A_W
        inc     al
        jmp     .gl
.work:  call    first_row               ; "Drawer   05  P  name"
        call    row_ofs
        mov     si, s_drawer
        mov     ah, A_W
        call    put_at
        mov     al, [x_drw]
        call    put2
        mov     ax, (A_W << 8) | ' '
        call    put_ch
        call    put_ch
        mov     bl, [x_kind]
        xor     bh, bh
        mov     al, [s_kinds + bx - 1]
        call    put_ch
        mov     al, ' '
        call    put_ch
        call    put_ch
        mov     si, x_name
        mov     cx, 12
.nm:    lodsb
        cmp     al, ' '
        jae     .nc
        mov     al, ' '
.nc:    call    put_ch
        loop    .nm
        mov     al, [m_row]             ; "Size     12345 bytes"
        inc     al
        call    row_ofs
        mov     si, s_size
        mov     ah, A_W
        call    put_at
        mov     ax, [x_size]
        mov     dx, [x_size + 2]
        call    put_num
        mov     si, s_bytes
        mov     ah, A_W
        call    put_at
        mov     al, [m_row]             ; "USB      tkx86d.txt ..."
        add     al, 2
        call    row_ofs
        mov     si, s_usb
        mov     ah, A_W
        call    put_at
        mov     si, s_ureading
        mov     al, [x_ust]
        cmp     al, 0FFh
        je      .u
        mov     si, s_uover
        cmp     al, 0
        je      .u
        mov     si, s_unew
        cmp     al, 1
        je      .u
        mov     si, s_ucannot
        mov     ah, A_Y
        call    put_at
        ret
.u:     mov     ah, A_W
        mov     bl, [x_res]
        cmp     bl, 0FEh
        jb      .ures
        call    put_at
        ret
.ures:  mov     si, s_uwritten          ; after writing
        test    bl, bl
        jz      .uw
        mov     si, s_unot
        mov     ah, A_Y
.uw:    call    put_at
        ret

put2:                                   ; AL = 0-99 -> 2 digits at DI, white
        aam
        add     ax, '00'
        push    ax
        mov     al, ah
        mov     ah, A_W
        call    put_ch
        pop     ax
        mov     ah, A_W
        jmp     put_ch

put_num:                                ; DX:AX -> decimal at DI, white
        push    di
        mov     di, nbuf + 10
        mov     byte [di], 0
        mov     bx, 10
.d:     mov     cx, ax                  ; DX:AX / 10
        mov     ax, dx
        xor     dx, dx
        div     bx
        xchg    ax, cx
        div     bx
        add     dl, '0'
        dec     di
        mov     [di], dl
        mov     dx, cx
        mov     cx, ax
        or      cx, dx
        jnz     .d
        mov     si, di
        pop     di
        mov     ah, A_W
        jmp     put_at

; ---------------------------------------------------------------------
;  cab_screen : SI = title. [cmsg] = a message in the guide instead
;  (1 this Drawer is empty, 2 cannot read it). The work frame:
;  "Cabinet No. 0 (<- ->)", the 10 Drawers (with Data: white; an empty
;  one: its number only, as TKx86), [ Back to TKx86 ].
;  CF = 0: AL = Drawer.  CF = 1: Back / Esc
; ---------------------------------------------------------------------
cab_screen:
        mov     [cab_title], si
.list:  mov     si, [cab_title]
        call    ui_frame
        mov     al, [Lot]               ; "Cabinet No. 0 (<- ->)"
        inc     al
        mov     dl, [Lgl]
        add     dl, 5
        call    rc_di
        mov     si, s_cabno
        mov     ah, A_W
        call    put_at
        mov     al, [cab_no]
        add     al, '0'
        mov     ah, A_Y
        call    put_ch
        mov     si, s_cabar
        mov     ah, A_W
        call    put_at
        mov     si, s_cabarr
        mov     ah, A_B
        call    put_at
        mov     si, s_cabarc
        mov     ah, A_W
        call    put_at
        call    cab_read
        cmp     byte [cab_seek], 0      ; the first time: ">" on a Drawer with Data
        je      .draw
        mov     byte [cab_seek], 0
        xor     bx, bx
.sk:    cmp     byte [cab_use + bx], 0
        jne     .sf
        inc     bx
        cmp     bx, 10
        jb      .sk
        jmp     .draw
.sf:    mov     [cab_sel], bl
.draw:  call    cab_draw
        mov     byte [cmsg], 0
.key:   call    getkey
        cmp     al, K_ESC
        je      .back
        cmp     al, K_ENT
        je      .ent
        cmp     ah, 4Dh
        jne     .k1
        cmp     byte [cab_no], 9
        jae     .key
        inc     byte [cab_no]
        jmp     .list
.k1:    cmp     ah, 4Bh
        jne     .k2
        cmp     byte [cab_no], 0
        je      .key
        dec     byte [cab_no]
        jmp     .list
.k2:    cmp     ah, 50h
        jne     .k3
        cmp     byte [cab_sel], 10
        jae     .key
        inc     byte [cab_sel]
        jmp     .draw
.k3:    cmp     ah, 48h
        jne     .key
        cmp     byte [cab_sel], 0
        je      .key
        dec     byte [cab_sel]
        jmp     .draw
.ent:   mov     bl, [cab_sel]
        xor     bh, bh
        cmp     bx, 10
        jae     .back
        cmp     byte [cab_use + bx], 0
        jne     .ok
        mov     byte [cmsg], 1          ; empty: say why
        jmp     .draw
.ok:    mov     al, [cab_no]
        mov     ah, 10
        mul     ah
        add     al, [cab_sel]
        clc
        ret
.back:  stc
        ret

cab_read:                               ; cab_kind, cab_name, cab_use of the 10 Drawers
        xor     bx, bx
.l:     mov     al, [cab_no]
        mov     ah, 10
        mul     ah
        add     al, bl
        call    hd_dlba
        add     ax, 255
        call    hd_read
        jnc     .r
        mov     byte [secbuf + 12], 0FFh  ; unreadable
.r:     mov     cl, [secbuf + 12]
        cmp     cl, 1
        jb      .em
        cmp     cl, 4
        jbe     .k
        cmp     cl, 0FFh
        je      .k
.em:    xor     cl, cl                  ; empty
.k:     mov     [cab_kind + bx], cl
        mov     di, bx                  ; the name (12)
        shl     di, 1
        shl     di, 1
        mov     ax, di
        shl     di, 1
        add     di, ax
        add     di, cab_name
        mov     si, secbuf
        mov     cx, 12
        rep     movsb
        mov     byte [cab_use + bx], 0
        mov     cl, [cab_kind + bx]
        cmp     cl, 1                   ; Data (P T I B): can be chosen
        jb      .n
        cmp     cl, 4
        ja      .n
        mov     byte [cab_use + bx], 1
.n:     inc     bx
        cmp     bx, 10
        jb      .l
        ret

cab_draw:
        mov     bl, [cmsg]              ; the guide, or a message (yellow)
        xor     bh, bh
        test    bx, bx
        jnz     .msg
        mov     si, g_pick
        call    guide_set
        jmp     .rows
.msg:   mov     si, g_none
        call    guide_set
        shl     bx, 1
        mov     si, [cmsgs + bx]
        xor     al, al
        mov     ah, A_Y
        call    guide_line
.rows:  xor     bx, bx
.r:     mov     al, bl
        add     al, [Lot]
        add     al, 3
        call    row_clear
        call    row_mk                  ; DI = the ">" cell
        mov     dh, A_D
        cmp     byte [cab_use + bx], 0
        je      .c
        mov     dh, A_W
.c:     mov     ax, (A_B << 8) | '>'
        cmp     bl, [cab_sel]
        jne     .nm
        cmp     dh, A_W
        jne     .mk
        mov     dh, A_Y                 ; chosen and can be chosen: yellow
        jmp     .mk
.nm:    mov     al, ' '
.mk:    call    put_ch
        add     di, 2
        mov     ah, dh
        mov     al, [cab_no]
        add     al, '0'
        call    put_ch
        mov     al, bl
        add     al, '0'
        call    put_ch
        mov     cl, [cab_kind + bx]
        test    cl, cl
        jz      .nx                     ; empty: the number only
        mov     al, ' '
        call    put_ch
        call    put_ch
        mov     al, '?'
        cmp     cl, 4
        ja      .kc
        push    bx
        mov     bl, cl
        xor     bh, bh
        mov     al, [s_kinds + bx - 1]
        pop     bx
.kc:    call    put_ch
        mov     al, ' '
        call    put_ch
        mov     si, bx
        shl     si, 1
        shl     si, 1
        mov     cx, si
        shl     si, 1
        add     si, cx
        add     si, cab_name
        mov     cx, 12
.nmc:   lodsb
        cmp     al, ' '
        jae     .nc
        mov     al, ' '
.nc:    call    put_ch
        loop    .nmc
.nx:    inc     bx
        cmp     bx, 10
        jb      .r
        mov     al, [Lot]               ; the button, after one blank row
        add     al, 13
        call    row_clear
        inc     al
        call    row_clear
        call    row_mk
        mov     ax, (A_W << 8) | ' '
        mov     dh, A_W
        cmp     byte [cab_sel], 10
        jne     .bm
        mov     ax, (A_B << 8) | '>'
        mov     dh, A_Y
.bm:    call    put_ch
        add     di, 2
        mov     si, s_btk
        mov     ah, dh
        jmp     put_at

; =====================================================================
;  list_run : [m_items] (word table), [m_n] items from row [m_row], a
;  blank row before item [m_back] (0FFh: none), start at [m_sel].
;  CF = 0: AL = chosen, CF = 1: Esc
; =====================================================================
list_run:
.draw:  xor     bx, bx
.it:    call    m_rowof
        call    row_clear
        call    row_mk
        mov     dh, A_W
        mov     ax, (A_W << 8) | ' '
        cmp     bl, [m_sel]
        jne     .m
        mov     ax, (A_B << 8) | '>'
        mov     dh, A_Y
.m:     call    put_ch
        add     di, 2
        push    bx
        shl     bx, 1
        add     bx, [m_items]
        mov     si, [bx]
        pop     bx
        mov     ah, dh
        call    put_at
        inc     bx
        cmp     bl, [m_n]
        jb      .it
.key:   call    getkey
        cmp     al, K_ESC
        je      .esc
        cmp     al, K_ENT
        je      .ok
        cmp     ah, 48h
        jne     .d
        cmp     byte [m_sel], 0
        je      .key
        dec     byte [m_sel]
        jmp     .draw
.d:     cmp     ah, 50h
        jne     .key
        mov     al, [m_sel]
        inc     al
        cmp     al, [m_n]
        jae     .key
        mov     [m_sel], al
        jmp     .draw
.ok:    mov     al, [m_sel]
        clc
        ret
.esc:   stc
        ret

m_rowof:                                ; BX = item -> AL = its row
        mov     al, bl
        add     al, [m_row]
        cmp     bl, [m_back]
        jb      .r
        inc     al
.r:     ret

; =====================================================================
;  screen helpers (as the Picture Viewer, 8086)
; =====================================================================
; layout: AL = frame width, AH = guide lines, BL = guide top row,
; BH = rows of the work frame
layout:
        mov     cl, 80
        sub     cl, al
        shr     cl, 1
        mov     [Lgl], cl
        add     cl, al
        dec     cl
        mov     [Lgr], cl
        mov     [Lgt], bl
        mov     cl, bl
        add     cl, ah
        add     cl, 3
        mov     [Lgb], cl
        add     cl, 2
        mov     [Lot], cl
        add     cl, bh
        dec     cl
        mov     [Lob], cl
        ret

first_row:                              ; AL = m_row = the first row inside the work frame (+1 blank)
        mov     al, [Lot]
        add     al, 2
        mov     [m_row], al
        ret

rc_di:                                  ; AL = row, DL = column -> DI. Keeps AX, DX
        push    ax
        push    dx
        mov     ah, 80
        mul     ah
        xor     dh, dh
        add     ax, dx
        shl     ax, 1
        mov     di, ax
        pop     dx
        pop     ax
        ret

; ui_frame: SI = the title of the work frame. Text mode, the TKx86 thick
; frame font and blue, the guide frame + its name, the work frame + title
ui_frame:
        push    si
        mov     ax, 0003h
        int     10h
        mov     ax, 1003h               ; blink off
        xor     bx, bx
        int     10h
        mov     ah, 01h                 ; no cursor
        mov     cx, 2000h
        int     10h
        mov     si, font_tbl
.fl:    lodsw                           ; AL = first char, AH = count (0 = end)
        test    ah, ah
        jz      .fd
        mov     dl, al
        xor     dh, dh
        mov     cl, ah
        xor     ch, ch
        lodsw
        mov     bp, ax
        push    si
        mov     bx, 1000h
        mov     ax, 1100h
        int     10h
        pop     si
        jmp     .fl
.fd:    mov     si, pal_tkx
        call    pal_load
        mov     al, [Lgt]               ; the guide: thin, white
        mov     dl, [Lgl]
        call    rc_di
        mov     dh, [Lgb]
        sub     dh, [Lgt]
        inc     dh
        call    box_w
        mov     bx, thin_set
        mov     ah, A_W
        call    draw_box
        mov     al, [Lgt]
        mov     dl, [Lgl]
        add     dl, 2
        call    rc_di
        mov     si, s_plate
        mov     ah, A_W
        call    put_at
        mov     al, [Lot]               ; the work frame: thick, yellow
        mov     dl, [Lgl]
        call    rc_di
        mov     dh, [Lob]
        sub     dh, [Lot]
        inc     dh
        call    box_w
        mov     bx, thick_set
        mov     ah, A_Y
        call    draw_box
        mov     al, [Lot]               ; "[ Title ]"
        mov     dl, [Lgl]
        add     dl, 2
        call    rc_di
        pop     si
        mov     ax, (A_W << 8) | '['
        call    put_ch
        mov     al, ' '
        call    put_ch
        call    put_at
        mov     ax, (A_W << 8) | ' '
        call    put_ch
        mov     al, ']'
        jmp     put_ch

box_w:                                  ; DL = the frame width
        mov     dl, [Lgr]
        sub     dl, [Lgl]
        inc     dl
        ret

; DI = top left, DH = rows, DL = cols, BX = 6 chars (tl, -, tr, |, bl, br), AH = colour
draw_box:
        push    di
        mov     al, [bx]
        call    put_ch
        mov     cl, dl
        xor     ch, ch
        sub     cx, 2
        mov     al, [bx + 1]
        call    fill_at
        mov     al, [bx + 2]
        call    put_ch
        pop     di
        mov     cl, dh
        xor     ch, ch
        sub     cx, 2
.s:     add     di, 160
        mov     al, [bx + 3]
        push    di
        call    put_ch
        mov     si, dx
        and     si, 00FFh
        sub     si, 2
        shl     si, 1
        add     di, si
        call    put_ch
        pop     di
        loop    .s
        add     di, 160
        mov     al, [bx + 4]
        call    put_ch
        mov     cl, dl
        xor     ch, ch
        sub     cx, 2
        mov     al, [bx + 1]
        call    fill_at
        mov     al, [bx + 5]
        jmp     put_ch

guide_set:                              ; SI = lines (0 each), 0FFh at the end -> the guide, white
        push    si
        mov     al, [Lgt]
        inc     al
.c:     cmp     al, [Lgb]
        jae     .w
        call    g_clear
        inc     al
        jmp     .c
.w:     pop     si
        xor     al, al
.l:     cmp     byte [si], 0FFh
        je      .r
        mov     ah, A_W
        call    guide_line
        inc     al
        jmp     .l
.r:     ret

guide_line:                             ; AL = line 0-, SI = text (SI ends after its 0), AH = colour. Keeps AX
        push    ax
        push    ax
        add     al, [Lgt]
        add     al, 2
        call    g_clear
        mov     dl, [Lgl]
        add     dl, 4
        call    rc_di
        pop     ax
        call    put_at
        pop     ax
        ret

g_clear:                                ; AL = screen row: the inside of the guide frame. Keeps AX
        push    ax
        mov     dl, [Lgl]
        inc     dl
        call    rc_di
        mov     cl, [Lgr]
        sub     cl, [Lgl]
        xor     ch, ch
        dec     cx
        mov     ax, (A_W << 8) | ' '
        call    fill_at
        pop     ax
        ret

row_clear:                              ; AL = row: its cells inside the work frame. Keeps AX BX
        push    ax
        push    dx
        mov     dl, [Lgl]
        inc     dl
        call    rc_di
        mov     cl, [Lgr]
        sub     cl, [Lgl]
        xor     ch, ch
        dec     cx
        mov     ax, (A_W << 8) | ' '
        call    fill_at
        pop     dx
        pop     ax
        ret

row_mk:                                 ; AL = row -> DI = its ">" cell. Keeps AX, DX
        push    dx
        mov     dl, [Lgl]
        add     dl, 3
        call    rc_di
        pop     dx
        ret

row_ofs:                                ; AL = row -> DI = its text cell. Keeps AX, DX
        push    dx
        mov     dl, [Lgl]
        add     dl, 5
        call    rc_di
        pop     dx
        ret

put_at:                                 ; SI = string (0), AH = colour -> screen at DI
        push    es
        push    bx
        mov     bx, VR
        mov     es, bx
.l:     lodsb
        test    al, al
        jz      .e
        stosw
        jmp     .l
.e:     pop     bx
        pop     es
        ret

put_ch:                                 ; AX = colour / char -> screen at DI
        push    es
        push    bx
        mov     bx, VR
        mov     es, bx
        stosw
        pop     bx
        pop     es
        ret

fill_at:                                ; CX cells of AX at DI
        push    es
        push    bx
        mov     bx, VR
        mov     es, bx
        rep     stosw
        pop     bx
        pop     es
        ret

pal_load:                               ; SI = (register, R, G, B) .., 0FFh at the end (by the BIOS)
        lodsb
        cmp     al, 0FFh
        je      .r
        mov     bl, al
        xor     bh, bh
        lodsb
        mov     dh, al
        lodsb
        mov     ch, al
        lodsb
        mov     cl, al
        mov     ax, 1010h
        int     10h
        jmp     pal_load
.r:     ret

getkey:                                 ; AH = scan code, AL = ASCII
        xor     ah, ah
        int     16h
        ret

; ---------------------------------------------------------------------
%include "usbfat.inc"
%include "hdd.inc"

; =====================================================================
;  frames, fonts, colours (the same as TKx86 s39)
; =====================================================================
thin_set  db 0DAh, 0C4h, 0BFh, 0B3h, 0C0h, 0D9h
thick_set db 0C9h, 0CDh, 0BBh, 0BAh, 0C8h, 0BCh
pal_tkx   db 39h, 8, 34, 63             ; light blue a bit lighter (09h)
          db 0FFh
font_tbl  db 0BAh, 3
          dw thick_ba
          db 0C8h, 2
          dw thick_c8
          db 0CDh, 1
          dw thick_cd
          db 0, 0
thick_ba: times 16 db 3Ch               ; vertical: 4 dots wide (cols 2-5)
thick_bb: times 6 db 0                  ; top right
          times 3 db 0FCh
          times 7 db 3Ch
thick_bc: times 6 db 3Ch                ; bottom right
          times 3 db 0FCh
          times 7 db 0
thick_c8: times 6 db 3Ch                ; bottom left
          times 3 db 3Fh
          times 7 db 0
thick_c9: times 6 db 0                  ; top left
          times 3 db 3Fh
          times 7 db 3Ch
thick_cd: times 6 db 0                  ; horizontal: 3 dots high (rows 6-8)
          times 3 db 0FFh
          times 7 db 0

; =====================================================================
;  texts  (the guide: one thing a line, 55 characters at most)
; =====================================================================
s_plate   db "[ Drawer to USB ver.1 ]", 0
t_pick    db "Choose a Drawer", 0
t_write   db "Write to USB", 0
g_pick    db "Choose a Drawer with Data and push [Enter]", 0
          db "Its Data is written to tkx86d.txt on the USB", 0
          db "* Use a USB with no files that you need to keep", 0
          db 0FFh
g_none    db 0FFh
s_nohdd   db "TKx86 disk not found", 0
nh_items  dw s_btk
cmsgs     dw 0, s_cempty, s_cbad
s_cempty  db "This Drawer is empty", 0
s_cbad    db "Cannot read this Drawer", 0
s_cabno   db "Cabinet No. ", 0
s_cabar   db " (", 0
s_cabarr  db 1Bh, " ", 1Ah, 0
s_cabarc  db ")", 0
s_kinds   db "PTIB"
s_btk     db "[ Back to TKx86 ]", 0
s_bdr     db "[ Back to Drawers ]", 0
s_wr      db "[ Write to USB ]", 0
w_items   dw s_wr, s_bdr
b_items   dw s_bdr
a_items   dw s_bdr, s_btk

g_reading db "Reading USB...", 0
          db 0FFh
g_write   db "The Data of this Drawer goes into tkx86d.txt as it is", 0
          db "(in the top folder of the USB)", 0
          db "Other files on the USB are not changed", 0
          db 0FFh
g_writing db "Writing to USB...", 0
          db 0FFh
s_done    db "Done", 0
g_done    db 0, "On Windows / Linux you can rename tkx86d.txt", 0
          db "(e.g. tkx86p.bin for a P program)", 0
          db 0FFh
s_drawer  db "Drawer   ", 0
s_size    db "Size     ", 0
s_bytes   db " bytes", 0
s_usb     db "USB      ", 0
s_ureading db "...", 0
s_uover   db "tkx86d.txt (an old one is written over)", 0
s_unew    db "tkx86d.txt (made new)", 0
s_ucannot db "cannot be used", 0
s_uwritten db "tkx86d.txt written and checked", 0
s_unot    db "not written", 0

errs      dw 0, 0, e_nousb, e_read, e_write, e_full, e_dfull, e_isdir, e_check, e_drawer
e_nousb   db "No USB found", 0
          db "- Is the USB FAT16 / FAT32 ?  (exFAT cannot be used)", 0
          db "- Was the USB in before turning on the PC ?", 0
          db 0FFh
e_read    db "USB read error", 0
          db 0FFh
e_write   db "USB write error", 0
          db "tkx86d.txt may be broken: please write it again", 0
          db 0FFh
e_full    db "Not enough free space on the USB", 0
          db "Nothing was written", 0
          db 0FFh
e_dfull   db "The top folder of the USB is full", 0
          db "Delete some files there, or use another USB", 0
          db 0FFh
e_isdir   db "tkx86d.txt on the USB is a folder", 0
          db "Rename or delete it on Windows / Linux", 0
          db 0FFh
e_check   db "USB check error (what was read back was not the same)", 0
          db "tkx86d.txt may be broken: please write it again", 0
          db 0FFh
e_drawer  db "Cannot read this Drawer", 0
          db "tkx86d.txt may be broken: please write it again", 0
          db 0FFh

        section .bss
bss_start:
Lgl       resb 1
Lgr       resb 1
Lgt       resb 1
Lgb       resb 1
Lot       resb 1
Lob       resb 1
cab_no    resb 1
cab_sel   resb 1                        ; 0-9, 10 = the button
cab_seek  resb 1
cab_title resw 1
cmsg      resb 1
cab_kind  resb 10
cab_use   resb 10
cab_name  resb 120
dsel      resb 1
m_items   resw 1
m_n       resb 1
m_back    resb 1
m_row     resb 1
m_sel     resb 1
x_drw     resb 1                        ; the Drawer to write
x_kind    resb 1
x_name    resb 12
x_size    resw 2
x_ust     resb 1                        ; the USB: 0 tkx86d.txt there, 1 not, 0FFh reading, else error
x_res     resb 1                        ; 0FFh not written, 0FEh writing, 0 done, else error
nbuf      resb 12
bss_end:
