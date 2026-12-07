; =====================================================================
;  TKPIC  -  TKx86 Picture Viewer ver.1 (an External program, P)
;
;  Loaded by TKx86 to 5000:0000 (CS = DS = ES = SS, stack at the top).
;  Ends with INT 20h: TKx86 puts its own screen and colors back.
;
;  Every screen: two frames in the middle, the same width (made for what
;  that screen holds, see "layout"):
;    the guide   a thin white frame, "[ Picture Viewer ver.1 ]" on its top
;                line, white text (a message: yellow)
;    the work    a thick yellow frame (the TKx86 thick font), "[ Title ]"
;                in white. The chosen row: a blue ">" and yellow text.
;                The chosen value: blue on gray. Buttons: "[ ... ]".
;
;  Start menu   Load picture from USB / See picture from Drawer / Back to TKx86
;  Load from USB  tkx86pic.jpg / .bmp / .gif (with size; a moving GIF: frames)
;               / Back to Start Menu. The USB is read once (it cannot change).
;  Settings     Size, Tone, Colors, Style, Rotation, [ Show Picture ],
;               [ Back to Load from USB ], [ Back to Start Menu ]
;  Picture      [Enter] Save to Drawer, [Esc] back to Settings
;  Save to Drawer  an empty drawer + [Enter] (as many as wanted), then
;               [ Back to Picture ] / [ Back to Start Menu ]
;  See from Drawer  a drawer with a picture (white) -> the picture -> any key
;  Esc = one step back everywhere.
;
;  Saving: only into an empty drawer (never over other Data). Name is
;  always "Picture" (changed in TKx86 with F1). Kind T. The text:
;     TKPIC 80x50 1/12 10       (size, frame / frames, time in 1/100 s)
;     RRGGBB x 16, then a line of hex digits for each dot row; frame after frame
;
;  Build: nasm -f bin tkpic.asm -o tkx86p.bin      (needs a 386+)
;  Parts: engine.inc (+ jpeg.inc), gif.inc, usbrd.inc, hdd.inc
; =====================================================================
        cpu     386
        bits    16
        org     0

VR      equ     0B800h
A_W     equ     0Fh             ; white
A_Y     equ     0Eh             ; yellow
A_D     equ     08h             ; dark gray (cannot be chosen / not yet)
A_L     equ     07h             ; light gray
A_B     equ     09h             ; blue ">" (TKx86 light blue, pal_tkx)
A_SEL   equ     71h             ; blue on gray (the chosen value)
K_ENT   equ     0Dh
K_ESC   equ     1Bh

; layout: width of both frames, guide lines, guide top row, work rows
%macro  LAYOUT 4
        mov     al, %1
        mov     ah, %2
        mov     bl, %3
        mov     bh, %4
        call    layout
%endmacro

start:
        cli                             ; the stack goes to 6000:FFFE (GSEG C000-FFFF is free):
        mov     ax, 6000h               ; this program's memory (5000) is full almost to the top,
        mov     ss, ax                  ; and the BIOS uses the stack too. TKx86 puts SS back
        mov     sp, 0FFFEh              ; itself after INT 20h.
        sti
        cld
        xor     ax, ax                  ; .bss is not cleared
        mov     [sz], al
        mov     [tone], al
        mov     [palmode], al
        mov     [dotmode], al
        mov     [rot], al
        mov     [filepal], al
        mov     [cab_no], al
        mov     [cab_sel], al
        mov     [msel], al
        mov     [fsel], al
        mov     [nohdd], al
        mov     [dsel], al
        mov     [cab_seek], al
        mov     [usb_st], al
        mov     [cur_ok], al
        mov     [ttl_x], ax
        call    find_hdd
        jnc     main_menu
        mov     byte [nohdd], 1

; ---------------------------------------------------------------------
;  Start menu
; ---------------------------------------------------------------------
main_menu:
        LAYOUT  55, 3, 2, 8
        mov     si, t_menu
        call    ui_frame
        mov     si, g_menu
        call    guide_set
        mov     word [m_dis], 0
        cmp     byte [nohdd], 0
        je      .m
        mov     al, 2                   ; no TKx86 disk: only Back
        mov     si, s_nohdd
        mov     ah, A_Y
        call    guide_line
        mov     word [m_dis], mm_dis
        mov     byte [msel], 2
.m:     mov     word [m_items], mm_items
        mov     byte [m_n], 3
        mov     byte [m_back], 2
        call    first_row
        mov     al, [msel]
        mov     [m_sel], al
        call    list_run
        jc      quit
        mov     [msel], al
        cmp     al, 0
        je      usb_flow
        cmp     al, 1
        jne     quit
        jmp     open_flow

quit:   int     20h

; ---------------------------------------------------------------------
;  Load from USB: read once, then the list (files with their size)
; ---------------------------------------------------------------------
usb_flow:
        LAYOUT  73, 5, 2, 9
        mov     si, t_load
        call    ui_frame
        mov     si, g_usb
        call    guide_set
        cmp     byte [usb_st], 0
        jne     .shown
        call    first_row               ; (the first time) "Reading USB..."
        call    row_ofs
        mov     si, s_rdusb
        mov     ah, A_W
        call    put_at
        mov     byte [usb_st], 2
        mov     byte [cur_ok], 0
        call    usb_find
        mov     si, e_nodev
        jc      .err
        call    usb_open
        mov     si, e_rerr
        cmp     al, 2
        je      .err
        mov     si, e_none
        cmp     al, 1
        je      .err
        xor     bx, bx                  ; BX = 2 * items in the list
        cmp     byte [ul_jf], 0
        je      .b
        xor     al, al
        call    file_item
.b:     cmp     byte [ul_bf], 0
        je      .gf
        mov     al, 1
        call    file_item
.gf:    cmp     byte [ul_gf], 0
        je      .l
        mov     al, 2
        call    file_item
.l:     mov     word [fitems + bx], s_bmenu
        shr     bx, 1
        mov     byte [fdis + bx], 0     ; Back can always be chosen
        mov     [nfiles], bl
        mov     byte [usb_st], 1
        jmp     .shown
.err:   mov     [usb_err], si
.shown: mov     bh, 9                   ; the work frame fits the list
        cmp     byte [usb_st], 1
        jne     .lay
        mov     bh, [nfiles]
        add     bh, 6
.lay:   mov     al, 73
        mov     ah, 5
        mov     bl, 2
        call    layout
        mov     si, t_load
        call    ui_frame
        mov     si, g_usb
        call    guide_set
        cmp     byte [usb_st], 1
        je      .list
        mov     si, [usb_err]           ; the message (yellow) + the checks
        call    first_row
        mov     [erow], al
        call    row_ofs
        mov     ah, A_Y
        call    put_at
        add     byte [erow], 2
.el:    cmp     byte [si], 0FFh
        je      .eb
        mov     al, [erow]
        call    row_ofs
        mov     ah, A_W
        call    put_at
        inc     byte [erow]
        jmp     .el
.eb:    mov     word [fitems], s_bmenu
        mov     word [m_items], fitems
        mov     word [m_dis], 0
        mov     byte [m_n], 1
        mov     byte [m_back], 0FFh
        mov     al, [Lob]
        sub     al, 2
        mov     [m_row], al
        mov     byte [m_sel], 0
        call    list_run
        jmp     main_menu
.list:  mov     al, [nfiles]
        mov     [m_back], al
        inc     al
        mov     [m_n], al
        mov     word [m_items], fitems
        mov     word [m_dis], fdis
        call    first_row
        mov     al, [fsel]
        cmp     al, [m_n]
        jb      .s
        xor     al, al
.s:     mov     [m_sel], al
        call    list_run
        jc      .menu
        mov     [fsel], al
        cmp     al, [m_back]
        je      .menu
        movzx   bx, al
        mov     al, [fwhich + bx]       ; 0 JPG, 1 BMP, 2 GIF
        cmp     byte [cur_ok], 0        ; the same file as before: as it was
        je      .new
        cmp     al, [cur_file]
        jne     .new
        jmp     settings
.new:   mov     [cur_file], al
        call    usb_sel
        call    pic_open
        jc      .menu
        mov     byte [cur_ok], 1
        xor     ax, ax                  ; a new picture: the settings from the start
        mov     [sz], al
        mov     [tone], al
        mov     [palmode], al
        mov     [dotmode], al
        mov     [rot], al
        mov     [ssel], al
        mov     [sreach], al
        mov     byte [need_conv], 1
        jmp     settings
.menu:  jmp     main_menu


; AL = 0 JPG / 1 BMP / 2 GIF, BX = 2 * items so far: pic_open, its text and
; whether it can be chosen -> fitems, fdis, fwhich. BX += 2
file_item:
        push    bx
        mov     [fwhich_t], al
        call    usb_sel
        call    pic_open
        pop     bx
        pushf
        mov     di, bx                  ; DI = the text of this item (48 bytes each)
        imul    di, 24
        add     di, ftxt
        mov     [fitems + bx], di
        mov     si, [fnamep]
        call    scpy
        mov     ax, '  '
        stosw
        stosw
        popf
        jc      .bad
        mov     ax, [jw]                ; "TKX86PIC.JPG    1600 x 1200"
        push    di                      ; (the width right-aligned in 5 cells)
        mov     di, nbuf
        call    utoa
        mov     byte [di], 0
        mov     cx, di
        sub     cx, nbuf
        pop     di
        mov     ax, 5
        sub     ax, cx
        jbe     .nw0
        mov     cx, ax
        mov     al, ' '
        rep     stosb
.nw0:   mov     si, nbuf
        call    scpy
.nw:    mov     si, s_x
        call    scpy
        mov     ax, [jh]
        call    utoa
        cmp     byte [ftype], 2         ; a moving GIF: "   24 frames"
        jne     .nf
        cmp     word [gnfr], 1
        jbe     .nf
        mov     ax, '  '
        stosw
        stosb
        mov     ax, [gnfr]
        call    utoa
        mov     si, s_frames
        call    scpy
.nf:    mov     byte [di], 0
        shr     bx, 1
        mov     byte [fdis + bx], 0
        jmp     .w
.bad:   mov     al, [perr]              ; "TKX86PIC.BMP    this kind of BMP: no"
        mov     si, s_fbad
        cmp     al, 2
        je      .bs
        cmp     al, 3
        je      .bs
        mov     si, s_fbig
        cmp     al, 4
        je      .bs
        mov     si, s_funk
        cmp     al, 5
        je      .bs
        mov     si, s_fcant
.bs:    call    scpy
        mov     byte [di], 0
        shr     bx, 1
        mov     byte [fdis + bx], 1
.w:     mov     al, [fwhich_t]
        mov     [fwhich + bx], al
        inc     bx
        shl     bx, 1
        ret


; ---------------------------------------------------------------------
;  Settings, step by step. Rows: 0 Size, 1 Tone, 2 Colors, 3 Style,
;  4 Rotation, 5 [ Show Picture ], 6 [ Back to Load from USB ],
;  7 [ Back to Start Menu ]. [sreach] = the last row reached (the rows
;  after it are dark).
; ---------------------------------------------------------------------
settings:
        LAYOUT  63, 3, 2, 14
        mov     ax, [fnamep]            ; "[ Settings  tkx86pic.jpg ]"
        mov     [ttl_x], ax
        mov     si, t_set
        call    ui_frame
        mov     word [ttl_x], 0
.draw:  call    set_draw
.key:   call    getkey
        cmp     al, K_ESC
        je      .load
        cmp     ah, 48h                 ; up
        jne     .k1
        cmp     byte [ssel], 0
        je      .key
        dec     byte [ssel]
        jmp     .draw
.k1:    cmp     al, K_ENT
        je      .ent
        cmp     ah, 50h                 ; down
        jne     .k2
        cmp     byte [ssel], 7
        jae     .key
        jmp     .next
.ent:   cmp     byte [ssel], 5
        je      show_pic
        cmp     byte [ssel], 6
        je      .load
        cmp     byte [ssel], 7
        je      .menu
.next:  inc     byte [ssel]
        mov     al, [ssel]
        cmp     al, [sreach]
        jbe     .draw
        mov     [sreach], al
        jmp     .draw
.load:  jmp     usb_flow
.menu:  jmp     main_menu
.k2:    mov     dl, 1
        cmp     ah, 4Dh                 ; right
        je      .ch
        mov     dl, -1
        cmp     ah, 4Bh                 ; left
        jne     .key
.ch:    movzx   bx, byte [ssel]
        cmp     bx, 5
        jae     .key
        call    item_get                ; AL = the value shown (0 = left), AH = how many
        add     al, dl
        cmp     al, ah
        jae     .key                    ; (stops at both ends; -1 = 0FFh)
        call    item_put
        jmp     .draw


; BX = row 0-4 -> AL = the value as shown (0 = the left one), AH = values
item_get:
        mov     ah, 3
        mov     al, 2
        sub     al, [sz]                ; Size: Small Medium Large (sz: 0 L, 1 M, 2 S)
        cmp     bx, 0
        je      .r
        mov     al, [tone]
        cmp     bx, 1
        je      .r
        mov     ah, 2
        mov     al, [palmode]
        cmp     bx, 2
        je      .r
        mov     al, [dotmode]
        cmp     bx, 3
        je      .r
        mov     ah, 4
        mov     al, [rot]
.r:     ret

; BX = row 0-4, AL = the new value as shown
item_put:
        cmp     bx, 0
        jne     .1
        mov     ah, 2
        sub     ah, al
        mov     [sz], ah
        mov     byte [need_conv], 1
        ret
.1:     cmp     bx, 1
        jne     .2
        mov     [tone], al              ; (a picture: no new convert, only the colors)
        jmp     .g
.2:     cmp     bx, 2
        jne     .3
        mov     [palmode], al
.g:     cmp     byte [ftype], 2         ; GIF: the frames are made again
        jne     .r
        mov     byte [need_conv], 1
.r:     ret
.3:     cmp     bx, 3
        jne     .4
        mov     [dotmode], al
        mov     byte [need_conv], 1
        ret
.4:     mov     [rot], al
        mov     byte [need_conv], 1
        ret


; the guide of the row, the 5 rows (values from the column V), the buttons
set_draw:
        movzx   bx, byte [ssel]
        shl     bx, 1
        mov     si, [set_guide + bx]
        cmp     bx, 2 * 2               ; Colors: its own words for Gray / Green
        jne     .g
        cmp     byte [tone], 0
        je      .g
        mov     si, g_colm
.g:     call    guide_set
        xor     bx, bx
.it:    mov     al, bl
        call    set_row                 ; AL = screen row
        call    mark_row                ; DI = the text column, DH = label colour
        push    bx
        shl     bx, 1
        mov     si, [it_names + bx]
        pop     bx
        mov     ah, dh
        call    put_at
        mov     al, bl                  ; the values
        call    set_row
        mov     dl, [Lgl]
        add     dl, 16
        call    rc_di
        push    bx
        call    item_get                ; AL = the chosen one, AH = how many
        mov     [vchosen], al
        mov     [vcount], ah
        shl     bx, 1
        mov     si, [it_vals + bx]
        cmp     bx, 2 * 2
        jne     .v
        cmp     byte [tone], 0
        je      .v
        mov     si, vals_colm
.v:     pop     bx
        xor     cx, cx                  ; CX = value number
.vl:    push    si
        mov     si, [si]
        mov     ah, A_SEL               ; the chosen one: blue on gray
        cmp     cl, [vchosen]
        jne     .vn
        cmp     bl, [sreach]
        jbe     .vc
        mov     ah, A_D
        jmp     .vc
.vn:    mov     ah, A_W                 ; the others: white on this row,
        cmp     bl, [ssel]              ; light gray above, dark gray after
        je      .vc
        mov     ah, A_L
        cmp     bl, [sreach]
        jbe     .vc
        mov     ah, A_D
.vc:    mov     al, ' '
        call    put_ch
        call    put_at
        mov     al, ' '
        call    put_ch
        mov     ax, (A_W << 8) | ' '
        call    put_ch
        pop     si
        add     si, 2
        inc     cx
        cmp     cl, [vcount]
        jb      .vl
        inc     bx
        cmp     bx, 5
        jb      .it
.bt:    mov     al, bl                  ; the 3 buttons (BX = 5, 6, 7)
        call    set_row
        call    mark_row
        push    bx
        shl     bx, 1
        mov     si, [it_names + bx]
        pop     bx
        mov     ah, dh
        call    put_at
        inc     bx
        cmp     bx, 8
        jb      .bt
        ret

set_row:                                ; AL = settings row 0-7 -> AL = screen row
        push    bx
        movzx   bx, al
        mov     al, [set_rows + bx]
        add     al, [Lot]
        pop     bx
        ret

; AL = screen row, BL = settings row -> the row cleared, ">" if it is the
; one, DI = the text column, DH = the label colour (yellow / white / dark)
mark_row:
        call    row_clear
        call    row_mk
        mov     dh, A_Y
        mov     ax, (A_B << 8) | '>'
        cmp     bl, [ssel]
        je      .m
        mov     al, ' '
        mov     dh, A_W
        cmp     bl, [sreach]
        jbe     .m
        mov     dh, A_D
.m:     call    put_ch
        add     di, 2
        ret

; ---------------------------------------------------------------------
;  the picture (convert first when needed): [Enter] Save to Drawer,
;  [Esc] back to Settings
; ---------------------------------------------------------------------
show_pic:
        cmp     byte [need_conv], 0
        je      .show
        mov     al, [sz]
        mov     bl, al
        mov     al, 'L'
        cmp     bl, 0
        je      .b
        mov     al, 'M'
        cmp     bl, 1
        je      .b
        mov     al, 'S'
.b:     call    set_box
        mov     si, g_conv
        call    guide_set
        call    convert
        jnc     .cok
        mov     si, g_cant
        call    guide_set
        call    getkey
        jmp     settings
.cok:   mov     byte [need_conv], 0
.show:  call    video_setup
        mov     byte [pany], 0          ; only Enter / Esc
        cmp     byte [ftype], 2
        jne     .still
        mov     ax, [gpalp]             ; GIF: the frames are ready (FSEG)
        mov     [curpalp], ax
        mov     ax, [gpaln]
        mov     [curnp], ax
        call    set_dac
        call    play
        jmp     .k
.still: call    show_tone
        mov     ax, [npts]              ; one frame (for saving)
        inc     ax
        shr     ax, 1
        mov     [frsz], ax
        xor     ax, ax
        call    pack_frame
        mov     word [nfr], 1
        mov     word [fdel], 0
.wk:    call    getkey
        cmp     al, K_ENT
        je      .k
        cmp     al, K_ESC
        jne     .wk
.k:     cmp     al, K_ESC
        jne     save_new
        jmp     settings

; ---------------------------------------------------------------------
;  Save to Drawer: an empty drawer + [Enter], as many times as wanted.
;  [ Back to Picture ] (Esc too), [ Back to Start Menu ] (after a save)
; ---------------------------------------------------------------------
save_new:
        xor     ax, ax                  ; from the picture: nothing saved yet
        mov     [saved], al
        mov     di, svbits
        mov     cx, 13
        rep     stosb
        mov     [cmsg], al
        call    cab_start
        mov     byte [cab_seek], 1
save_flow:
.again: mov     byte [cab_mode], 0
        LAYOUT  61, 2, 1, 17
        mov     si, t_save
        mov     word [cab_guide], g_save
        call    cab_screen
        jnc     .go
        cmp     ah, 1
        je      .menu
        jmp     show_pic.show           ; Back to Picture / Esc
.menu:  jmp     main_menu
.go:    mov     [dsel], al
        call    hd_dlba
        add     ax, 255                 ; empty still? (read the label again)
        call    hd_read
        mov     byte [cmsg], 3
        jc      .again
        mov     al, [secbuf + 12]
        cmp     al, 1
        jb      .e
        cmp     al, 4
        ja      .e
        mov     byte [cmsg], 1          ; not empty any more
        jmp     .again
.e:     call    emit_text               ; the data sectors first
        mov     byte [cmsg], 3          ; (a write error)
        cmp     byte [ewerr], 0
        jne     .again
        call    build_label             ; then the label
        mov     al, [dsel]
        call    hd_dlba
        add     ax, 255
        call    hd_write
        jc      .again
        mov     byte [cmsg], 2          ; "Saved"
        mov     byte [saved], 1
        movzx   bx, byte [dsel]         ; this drawer: yellow
        mov     ax, bx
        shr     bx, 3
        and     al, 7
        mov     cl, al
        mov     al, 1
        shl     al, cl
        or      [svbits + bx], al
        mov     byte [cab_sel], 10      ; ">" on [ Back to Picture ]
        jmp     .again


; ---------------------------------------------------------------------
;  emit_text : the frames in FSEG -> text -> the data sectors of drawer
;  [dsel], one sector at a time. [etot] = bytes, [ewerr] = 1: write error
;     TKPIC 80x50 1/12 10       (size, frame / frames, time in 1/100 s;
;     RRGGBB x 16                no time for a single picture)
;     a line of hex digits (color numbers) for each dot row
; ---------------------------------------------------------------------
emit_text:
        xor     ax, ax
        mov     [epos], ax
        mov     [esec], ax
        mov     [ewerr], al
        mov     [etot], ax
        mov     [etot + 2], ax
        mov     word [pk], 0
.f:     mov     si, s_tkpic
        call    emit_str
        mov     ax, [tw]
        call    emit_num
        mov     al, 'x'
        call    emit
        mov     ax, [th]
        call    emit_num
        mov     al, ' '
        call    emit
        mov     ax, [pk]
        inc     ax
        call    emit_num
        mov     al, '/'
        call    emit
        mov     ax, [nfr]
        call    emit_num
        cmp     word [nfr], 1
        je      .nt
        mov     al, ' '
        call    emit
        mov     bx, [pk]
        shl     bx, 1
        mov     ax, [fdel + bx]
        call    emit_num
.nt:    call    emit_crlf
        mov     si, [curpalp]           ; 16 colors as RRGGBB
        xor     bx, bx
.p:     cmp     bx, [curnp]
        jb      .pc
        mov     cx, 6
.z:     mov     al, '0'
        call    emit
        loop    .z
        jmp     .pn
.pc:    mov     cx, 3
.pb:    lodsb
        call    emit_hex2
        loop    .pb
.pn:    inc     bx
        cmp     bx, 16
        jae     .pe
        mov     al, ' '
        call    emit
        jmp     .p
.pe:    call    emit_crlf
        mov     ax, [pk]                ; the dots
        call    unpack_frame
        xor     si, si
        mov     word [py], 0
.y:     mov     cx, [tw]
.x:     mov     al, [imap + si]
        call    emit_hex1
        inc     si
        loop    .x
        call    emit_crlf
        inc     word [py]
        mov     ax, [py]
        cmp     ax, [th]
        jb      .y
        inc     word [pk]
        mov     ax, [pk]
        cmp     ax, [nfr]
        jb      .f
        mov     cx, [epos]              ; the last sector: zeros after the text
        jcxz    .r
.l:     xor     al, al
        mov     bx, [epos]
        mov     [secbuf + bx], al
        inc     word [epos]
        cmp     word [epos], 512
        jb      .l
        call    eflush
.r:     ret

emit:                                   ; AL -> the sector buffer (written when full). Keeps all but flags
        push    bx
        mov     bx, [epos]
        mov     [secbuf + bx], al
        inc     bx
        mov     [epos], bx
        add     word [etot], 1
        adc     word [etot + 2], 0
        cmp     bx, 512
        jb      .r
        call    eflush
.r:     pop     bx
        ret

eflush:                                 ; secbuf -> data sector [esec] of drawer [dsel]
        pusha
        mov     al, [dsel]
        call    hd_dlba
        add     ax, [esec]
        call    hd_write
        jnc     .ok
        mov     byte [ewerr], 1
.ok:    inc     word [esec]
        mov     word [epos], 0
        popa
        ret

emit_str:                               ; SI = string (0)
        lodsb
        test    al, al
        jz      .r
        call    emit
        jmp     emit_str
.r:     ret

emit_num:                               ; AX = number, decimal
        push    si
        push    di
        mov     di, nbuf
        call    utoa
        mov     byte [di], 0
        mov     si, nbuf
        call    emit_str
        pop     di
        pop     si
        ret

emit_hex2:                              ; AL -> 2 hex digits
        push    ax
        shr     al, 4
        call    emit_hex1
        pop     ax
emit_hex1:                              ; AL (0-15) -> 1 hex digit
        and     al, 0Fh
        add     al, '0'
        cmp     al, '9'
        jbe     .s
        add     al, 7
.s:     jmp     emit

emit_crlf:
        mov     al, 0Dh
        call    emit
        mov     al, 0Ah
        jmp     emit

; the label in secbuf: "Picture", T, size, the note (4 lines x 30):
;   TKx86 Picture Viewer (or "Picture Viewer  12 frames") /
;   tkx86pic.gif 480x270 / Size L  Rotation 0  Soft / Color, Matched to picture
build_label:
        mov     di, secbuf
        mov     cx, 256
        xor     ax, ax
        rep     stosw
        mov     di, secbuf
        mov     si, s_pname
        mov     cx, 12
        rep     movsb
        mov     byte [secbuf + 12], 2   ; T
        mov     eax, [etot]
        mov     [secbuf + 13], eax
        mov     di, secbuf + 17         ; note: spaces first
        mov     cx, 120
        mov     al, ' '
        rep     stosb
        mov     di, secbuf + 17         ; line 1
        mov     si, s_note1
        cmp     word [nfr], 1
        je      .l1
        mov     si, s_note1a
        call    scpy
        mov     ax, [nfr]
        call    utoa
        mov     si, s_frames
.l1:    call    scpy
        mov     di, secbuf + 17 + 30    ; line 2: the file and its size
        mov     si, [fnamep]
        call    scpy
        mov     al, ' '
        stosb
        mov     ax, [jw]
        call    utoa
        mov     al, 'x'
        stosb
        mov     ax, [jh]
        call    utoa
        mov     di, secbuf + 17 + 60    ; line 3: "Size L  Rotation 90  Soft"
        mov     si, s_nsize
        call    scpy
        movzx   bx, byte [sz]
        mov     al, [s_lms + bx]
        stosb
        mov     si, s_nturn
        call    scpy
        movzx   bx, byte [rot]
        shl     bx, 1
        mov     si, [vals_rotn + bx]
        call    scpy
        mov     ax, '  '
        stosw
        movzx   bx, byte [dotmode]
        shl     bx, 1
        mov     si, [vals_style + bx]
        call    scpy
        mov     di, secbuf + 17 + 90    ; line 4: "Gray, Standard 16 steps"
        movzx   bx, byte [tone]
        shl     bx, 1
        mov     si, [vals_tone + bx]
        call    scpy
        mov     ax, ', '
        stosw
        movzx   bx, byte [palmode]
        shl     bx, 1
        mov     si, [vals_colc + bx]
        cmp     byte [tone], 0
        je      .c
        mov     si, [vals_colm + bx]
.c:     jmp     scpy


; ---------------------------------------------------------------------
;  See from Drawer: the drawers with a picture of this program (white)
;  -> the picture -> any key -> back to the list
; ---------------------------------------------------------------------
open_flow:
        mov     byte [cmsg], 0
        call    cab_start
        mov     byte [cab_seek], 1
.again: mov     byte [cab_mode], 1
        LAYOUT  66, 1, 1, 16
        mov     si, t_open
        mov     word [cab_guide], g_open
        call    cab_screen
        jnc     .go
        jmp     main_menu
.go:    mov     [dsel], al
        mov     byte [cmsg], 4          ; (cannot read, unless all goes well)
        call    hd_dlba
        add     ax, 255
        call    hd_read
        jc      .again
        mov     eax, [secbuf + 13]
        cmp     eax, 255 * 512
        ja      .again
        mov     [tsz], eax
        call    parse_text
        jc      .again
        mov     byte [cmsg], 0
        call    video_setup
        mov     word [curpalp], ldpal
        mov     word [curnp], 16
        call    set_dac
        mov     byte [pany], 1          ; any key: back
        call    play
        jmp     .again


; ---------------------------------------------------------------------
;  parse_text : the text of drawer [dsel] ([tsz] bytes), read sector by
;  sector -> tw, th, ldpal, the frames in FSEG, fdel, nfr.
;  CF = 1: not a picture of this program
; ---------------------------------------------------------------------
parse_text:
        xor     eax, eax
        mov     [iread], eax
        mov     word [isec], 0
        mov     word [ipos], 512
        mov     word [pk], 0
        call    tnext
.f:     mov     si, s_tkpic             ; "TKPIC "
.m:     lodsb
        test    al, al
        jz      .hd
        cmp     al, [tch]
        jne     .bad
        call    tnext
        jmp     .m
.hd:    call    tnum                    ; width
        jc      .bad
        cmp     word [pk], 0
        jne     .w2
        cmp     ax, 1
        jb      .bad
        cmp     ax, 80
        ja      .bad
        mov     [tw], ax
.w2:    cmp     ax, [tw]
        jne     .bad
        mov     al, 'x'
        call    texpect
        jc      .bad
        call    tnum                    ; height
        jc      .bad
        cmp     word [pk], 0
        jne     .h2
        cmp     ax, 1
        jb      .bad
        cmp     ax, 50
        ja      .bad
        mov     [th], ax
.h2:    cmp     ax, [th]
        jne     .bad
        mov     al, ' '
        call    texpect
        jc      .bad
        call    tnum                    ; this frame
        jc      .bad
        dec     ax
        cmp     ax, [pk]
        jne     .bad
        mov     al, '/'
        call    texpect
        jc      .bad
        call    tnum                    ; frames
        jc      .bad
        cmp     word [pk], 0
        jne     .n2
        cmp     ax, 1
        jb      .bad
        cmp     ax, MAXFR
        ja      .bad
        mov     [nfr], ax
        mov     ax, [tw]                ; the size of a frame
        mul     word [th]
        mov     [npts], ax
        inc     ax
        shr     ax, 1
        mov     [frsz], ax
        mov     ax, [nfr]
.n2:    cmp     ax, [nfr]
        jne     .bad
        xor     ax, ax                  ; its time (none: 0)
        cmp     byte [tch], ' '
        jne     .dl
        call    tnext
        call    tnum
        jc      .bad
.dl:    mov     bx, [pk]
        shl     bx, 1
        mov     [fdel + bx], ax
        call    teol
        jc      .bad
        xor     di, di                  ; 16 colors
.pc:    cmp     byte [tch], ' '
        jne     .ph
        call    tnext
        jmp     .pc
.ph:    call    thex
        jc      .bad
        shl     al, 4
        mov     ah, al
        call    thex
        jc      .bad
        or      al, ah
        mov     [ldpal + di], al
        inc     di
        cmp     di, 48
        jb      .pc
        call    teol
        jc      .bad
        xor     di, di                  ; the dot rows
        mov     word [py], 0
.y:     mov     cx, [tw]
.x:     call    thex
        jc      .bad
        mov     [imap + di], al
        inc     di
        loop    .x
        call    tcrlf                   ; (the last row may end without CR LF)
        inc     word [py]
        mov     ax, [py]
        cmp     ax, [th]
        jb      .y
        mov     ax, [pk]
        call    pack_frame
        inc     word [pk]
        mov     ax, [pk]
        cmp     ax, [nfr]
        jb      .f
        clc
        ret
.bad:   stc
        ret

tnext:                                  ; [tch] = the next byte of the text (0 at the end)
        pusha
        xor     al, al
        mov     edx, [iread]
        cmp     edx, [tsz]
        jae     .s
        inc     dword [iread]
        mov     bx, [ipos]
        cmp     bx, 512
        jb      .h
        mov     al, [dsel]              ; the next sector
        call    hd_dlba
        add     ax, [isec]
        call    hd_read
        mov     al, 0
        jc      .s
        inc     word [isec]
        xor     bx, bx
.h:     mov     al, [secbuf + bx]
        inc     bx
        mov     [ipos], bx
.s:     mov     [tch], al
        popa
        ret

tnum:                                   ; digits at [tch] -> AX. CF = 1: none
        xor     ax, ax
        mov     cl, [tch]
        sub     cl, '0'
        cmp     cl, 9
        ja      .no
.l:     mov     cl, [tch]
        sub     cl, '0'
        cmp     cl, 9
        ja      .e
        imul    ax, 10
        movzx   cx, cl
        add     ax, cx
        jc      .no
        call    tnext
        jmp     .l
.e:     clc
        ret
.no:    stc
        ret

texpect:                                ; AL must be [tch]: CF = 1 if not
        cmp     al, [tch]
        jne     .no
        call    tnext
        clc
        ret
.no:    stc
        ret

teol:                                   ; past the next LF. CF = 1: the text ended
.l:     mov     al, [tch]
        test    al, al
        jz      .no
        call    tnext
        cmp     al, 0Ah
        jne     .l
        clc
        ret
.no:    stc
        ret

tcrlf:                                  ; past CR / LF (none is fine)
.l:     cmp     byte [tch], 0Dh
        je      .n
        cmp     byte [tch], 0Ah
        jne     .r
.n:     call    tnext
        jmp     .l
.r:     ret

thex:                                   ; hex digit at [tch] -> AL (0-15), next. CF = 1: not hex
        mov     al, [tch]
        cmp     al, '0'
        jb      .no
        cmp     al, '9'
        jbe     .n
        and     al, 0DFh
        cmp     al, 'A'
        jb      .no
        cmp     al, 'F'
        ja      .no
        sub     al, 'A' - 10
        jmp     .ok
.n:     sub     al, '0'
.ok:    call    tnext
        clc
        ret
.no:    stc
        ret


; ---------------------------------------------------------------------
;  cab_screen : SI = title, [cab_guide] = its guide, [cab_mode] 0 = save
;  (empty drawers only), 1 = see (pictures only), [cmsg] = a message in
;  the guide instead (1 cannot choose, 2 saved, 3 write error, 4 cannot
;  read). The work frame: "Cabinet No. 0 (<- ->)", the 10 drawers (an
;  empty one: its number only, as TKx86), the buttons.
;  CF = 0: AL = drawer.  CF = 1: AH = 0 Back to Picture (or Esc on Save),
;  1 Back to Start Menu, 2 Esc (See)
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
        mov     si, s_cabar             ; " (" white, the arrows blue, ")" white
        mov     ah, A_W
        call    put_at
        mov     si, s_cabarr
        mov     ah, A_B
        call    put_at
        mov     si, s_cabarc
        mov     ah, A_W
        call    put_at
        call    cab_read                ; labels of the 10 drawers
        cmp     byte [cab_seek], 0      ; a new visit: ">" on a drawer that can be chosen
        je      .draw
        mov     byte [cab_seek], 0
        movzx   bx, byte [cab_sel]
        cmp     bx, 10
        jae     .draw
        cmp     byte [cab_use + bx], 0
        jne     .draw
        xor     bx, bx
.sk:    cmp     byte [cab_use + bx], 0
        jne     .sf
        inc     bx
        cmp     bx, 10
        jb      .sk
        jmp     .draw
.sf:    mov     [cab_sel], bl
.draw:  call    cab_btns                ; the buttons of this screen
        mov     al, [cab_nb]
        add     al, 10
        cmp     [cab_sel], al
        jb      .d
        dec     al
        mov     [cab_sel], al
.d:     call    cab_draw
        cmp     byte [cmsg], 2          ; ("Saved" stays; other messages go)
        je      .key
        mov     byte [cmsg], 0
.key:   call    getkey
        cmp     al, K_ESC
        je      .esc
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
        mov     al, [cab_sel]
        inc     al
        mov     ah, [cab_nb]
        add     ah, 10
        cmp     al, ah
        jae     .key
        mov     [cab_sel], al
        jmp     .draw
.k3:    cmp     ah, 48h
        jne     .key
        cmp     byte [cab_sel], 0
        je      .key
        dec     byte [cab_sel]
        jmp     .draw
.ent:   movzx   bx, byte [cab_sel]
        cmp     bx, 10
        jae     .btn
        cmp     byte [cab_use + bx], 0
        jne     .ok
        mov     byte [cmsg], 1          ; cannot be chosen: say why
        jmp     .draw
.ok:    mov     al, [cab_no]
        mov     ah, 10
        mul     ah
        add     al, [cab_sel]
        clc
        ret
.btn:   mov     ah, [cab_btnid + bx - 10]
        stc
        ret
.esc:   mov     ah, 0                   ; Save: back to the picture
        cmp     byte [cab_mode], 0
        je      .e
        mov     ah, 2
.e:     stc
        ret

cab_btns:                               ; cab_nb, cab_btnid, cab_btnt for this screen
        cmp     byte [cab_mode], 0
        jne     .see
        mov     byte [cab_btnid], 0     ; Save: [ Back to Picture ] (+ [ Back to Start Menu ])
        mov     word [cab_btnt], s_bpic
        mov     byte [cab_nb], 1
        cmp     byte [saved], 0
        je      .r
        mov     byte [cab_btnid + 1], 1
        mov     word [cab_btnt + 2], s_bmenub
        mov     byte [cab_nb], 2
.r:     ret
.see:   mov     byte [cab_btnid], 1     ; See: [ Back to Start Menu ]
        mov     word [cab_btnt], s_bmenub
        mov     byte [cab_nb], 1
        ret

cab_start:                              ; a new visit: at the last drawer chosen, not at a button
        cmp     byte [cab_sel], 10
        jb      .r
        mov     al, [dsel]
        aam                             ; AH = cabinet, AL = row
        mov     [cab_no], ah
        mov     [cab_sel], al
.r:     ret


cab_read:                               ; cab_kind, cab_name, cab_use of the 10 drawers
        xor     bx, bx
.l:     mov     al, [cab_no]
        mov     ah, 10
        mul     ah
        add     al, bl
        push    ax
        call    hd_dlba
        add     ax, 255
        call    hd_read
        pop     ax
        jnc     .r
        mov     byte [secbuf + 12], 0FFh  ; unreadable: neither empty nor picture
.r:     mov     cl, [secbuf + 12]
        cmp     cl, 1
        jb      .em
        cmp     cl, 4
        jbe     .k
        cmp     cl, 0FFh
        je      .k
.em:    xor     cl, cl                  ; empty
.k:     mov     [cab_kind + bx], cl
        push    ax
        mov     di, bx                  ; name (12)
        imul    di, 12
        add     di, cab_name
        mov     si, secbuf
        mov     cx, 12
        rep     movsb
        pop     ax
        mov     byte [cab_use + bx], 0
        mov     cl, [cab_kind + bx]
        cmp     byte [cab_mode], 0
        jne     .op
        test    cl, cl                  ; save: empty only
        jnz     .n
        mov     byte [cab_use + bx], 1
        jmp     .n
.op:    cmp     cl, 2                   ; open: a T that starts with "TKPIC "
        jne     .n
        call    hd_dlba
        call    hd_read
        jc      .n
        mov     si, secbuf
        mov     di, s_tkpic
        mov     cx, 6
        repe    cmpsb
        jne     .n
        mov     byte [cab_use + bx], 1
.n:     inc     bx
        cmp     bx, 10
        jb      .l
        ret


cab_draw:
        movzx   bx, byte [cmsg]         ; the guide, or a message (yellow)
        test    bx, bx
        jnz     .msg
        mov     si, [cab_guide]
        call    guide_set
        jmp     .rows
.msg:   mov     si, g_none
        call    guide_set
        shl     bx, 1
        mov     si, [cmsgs + bx]
        cmp     bx, 1 * 2
        jne     .ms
        cmp     byte [cab_mode], 0
        je      .ms
        mov     si, s_cpic
.ms:    xor     al, al
        mov     ah, A_Y
        call    guide_line
.rows:  xor     bx, bx
.r:     mov     al, bl
        add     al, [Lot]
        add     al, 3
        call    row_clear
        call    row_mk                  ; DI = the ">" cell
        mov     dh, A_D                 ; text colour
        cmp     byte [cab_use + bx], 0
        je      .c
        mov     dh, A_W
.c:     call    cab_isnew               ; saved now: yellow
        jz      .c2
        mov     dh, A_Y
.c2:    mov     ax, (A_B << 8) | '>'
        cmp     bl, [cab_sel]
        jne     .nm
        cmp     dh, A_W
        jne     .mk
        mov     dh, A_Y                 ; chosen and usable: yellow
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
        jz      .nx                     ; an empty drawer: the number only
        mov     al, ' '
        call    put_ch
        call    put_ch
        mov     al, '?'
        cmp     cl, 4
        ja      .kc
        push    bx
        movzx   bx, cl
        mov     al, [s_kinds + bx - 1]
        pop     bx
.kc:    call    put_ch
        mov     al, ' '
        call    put_ch
        mov     si, bx
        imul    si, 12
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
        mov     al, [Lot]               ; the buttons, after one blank row
        add     al, 13
        call    row_clear
.b:     mov     al, bl                  ; BX = 10, 11 ..
        sub     al, 10
        cmp     al, [cab_nb]
        jae     .bend
        add     al, [Lot]
        add     al, 14
        call    row_clear
        call    row_mk
        mov     ax, (A_W << 8) | ' '
        mov     dh, A_W
        cmp     bl, [cab_sel]
        jne     .bm
        mov     ax, (A_B << 8) | '>'
        mov     dh, A_Y
.bm:    call    put_ch
        add     di, 2
        mov     si, bx
        sub     si, 10
        shl     si, 1
        mov     si, [cab_btnt + si]
        mov     ah, dh
        call    put_at
        inc     bx
        jmp     .b
.bend:  ret

cab_isnew:                              ; BX = row: ZF = 0 if saved in this visit (save screen)
        push    ax
        push    bx
        push    cx
        cmp     byte [cab_mode], 0
        jne     .no
        mov     al, [cab_no]
        mov     ah, 10
        mul     ah
        add     al, bl
        movzx   bx, al
        mov     cl, al
        and     cl, 7
        shr     bx, 3
        mov     al, 1
        shl     al, cl
        test    [svbits + bx], al
        jmp     .r
.no:    xor     al, al                  ; ZF = 1
.r:     pop     cx
        pop     bx
        pop     ax
        ret


; =====================================================================
;  list_run : [m_items] (word table), [m_n] items from row [m_row], a
;  blank row before item [m_back] (0FFh: none), [m_dis] = 0 or a byte
;  table (1 = cannot be chosen: dark gray), start at [m_sel].
;  CF = 0: AL = chosen, CF = 1: Esc
; =====================================================================
list_run:
.draw:  xor     bx, bx
.it:    call    m_rowof                 ; AL = the row of item BX
        call    row_clear
        call    row_mk
        mov     dh, A_W
        mov     si, [m_dis]
        test    si, si
        jz      .en
        cmp     byte [si + bx], 0
        je      .en
        mov     dh, A_D
.en:    mov     ax, (A_W << 8) | ' '
        cmp     bl, [m_sel]
        jne     .m
        mov     ax, (A_B << 8) | '>'
        cmp     dh, A_W
        jne     .m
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
.ok:    movzx   bx, byte [m_sel]
        mov     si, [m_dis]
        test    si, si
        jz      .ok2
        cmp     byte [si + bx], 0
        jne     .key                    ; cannot be chosen
.ok2:   mov     al, bl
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
;  screen helpers
; =====================================================================
; layout: AL = frame width, AH = guide lines, BL = guide top row,
; BH = rows of the work frame. Both frames in the middle, the work frame
; 1 row under the guide.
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

rc_di:                                  ; AL = row, DL = column -> DI. Keeps AX
        push    ax
        mov     ah, 80
        mul     ah
        movzx   dx, dl
        add     ax, dx
        shl     ax, 1
        mov     di, ax
        pop     ax
        ret

; ui_frame: SI = the title of the work frame ([ttl_x] = a yellow word
; after it, or 0). Text mode, the TKx86 thick frame font and blue, the
; guide frame + "[ Picture Viewer ver.1 ]", the work frame, "[ Title ]"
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
        mov     si, font_tbl            ; the thick frame chars, as TKx86
.fl:    lodsw                           ; AL = first char, AH = count (0 = end)
        test    ah, ah
        jz      .fd
        movzx   dx, al
        movzx   cx, ah
        lodsw
        mov     bp, ax
        push    si
        mov     bx, 1000h               ; 16 bytes per char, block 0 (ES = CS)
        mov     ax, 1100h
        int     10h
        pop     si
        jmp     .fl
.fd:    mov     si, pal_tkx             ; the TKx86 light blue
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
        mov     al, [Lgt]               ; its name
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
        mov     si, [ttl_x]
        test    si, si
        jz      .e
        mov     ax, (A_W << 8) | ' '
        call    put_ch
        call    put_ch
        mov     ah, A_Y
        call    put_at
.e:     mov     ax, (A_W << 8) | ' '
        call    put_ch
        mov     al, ']'
        jmp     put_ch

box_w:                                  ; DL = the frame width
        mov     dl, [Lgr]
        sub     dl, [Lgl]
        inc     dl
        ret

; DI = top left, DH = rows, DL = cols, BX = 6 chars (tl, -, tr, |, bl, br),
; AH = colour
draw_box:
        push    di
        mov     al, [bx]
        call    put_ch
        movzx   cx, dl
        sub     cx, 2
        mov     al, [bx + 1]
        call    fill_at
        mov     al, [bx + 2]
        call    put_ch
        pop     di
        movzx   cx, dh
        sub     cx, 2
.s:     add     di, 160
        mov     al, [bx + 3]
        push    di
        call    put_ch
        movzx   si, dl
        sub     si, 2
        shl     si, 1
        add     di, si
        call    put_ch
        pop     di
        loop    .s
        add     di, 160
        mov     al, [bx + 4]
        call    put_ch
        movzx   cx, dl
        sub     cx, 2
        mov     al, [bx + 1]
        call    fill_at
        mov     al, [bx + 5]
        jmp     put_ch

; guide_set: SI = lines (0 each), 0FFh at the end -> the guide, white
guide_set:
        push    si
        mov     al, [Lgt]               ; clear the inside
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
        movzx   cx, byte [Lgr]
        sub     cl, [Lgl]
        dec     cx
        mov     ax, (A_W << 8) | ' '
        call    fill_at
        pop     ax
        ret

op_clear:                               ; the inside of the work frame
        mov     al, [Lot]
        inc     al
.c:     cmp     al, [Lob]
        jae     .r
        call    row_clear
        inc     al
        jmp     .c
.r:     ret

row_clear:                              ; AL = row: its cells inside the work frame. Keeps AX BX
        push    ax
        push    dx
        mov     dl, [Lgl]
        inc     dl
        call    rc_di
        movzx   cx, byte [Lgr]
        sub     cl, [Lgl]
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

put_num:                                ; AX = number -> screen at DI, white
        push    di
        mov     di, nbuf
        call    utoa
        mov     byte [di], 0
        pop     di
        mov     si, nbuf
        mov     ah, A_W
        jmp     put_at

pal_load:                               ; SI = DAC entries (register, R, G, B), 0FFh at the end
        lodsb
        cmp     al, 0FFh
        je      .r
        movzx   bx, al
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

; ---- text into memory (ES = DS) ----
scpy:                                   ; SI = string (0) -> [DI], without the 0
        lodsb
        test    al, al
        jz      .r
        stosb
        jmp     scpy
.r:     ret

utoa:                                   ; AX = 0-65535 -> decimal at [DI]
        push    bx
        push    cx
        push    dx
        mov     bx, 10
        xor     cx, cx
.d:     xor     dx, dx
        div     bx
        push    dx
        inc     cx
        test    ax, ax
        jnz     .d
.o:     pop     ax
        add     al, '0'
        stosb
        loop    .o
        pop     dx
        pop     cx
        pop     bx
        ret

put2d:                                  ; AL = 0-99 -> 2 digits at [DI]
        aam
        xchg    al, ah
        add     ax, '00'
        stosw
        ret

hex2:                                   ; AL -> 2 hex digits at [DI]
        push    ax
        shr     al, 4
        call    hex1
        pop     ax
hex1:   and     al, 0Fh                 ; AL (0-15) -> 1 hex digit at [DI]
        add     al, '0'
        cmp     al, '9'
        jbe     .s
        add     al, 7
.s:     stosb
        ret

crlf:   mov     ax, 0A0Dh
        stosw
        ret


; ---------------------------------------------------------------------
%include "engine.inc"
%include "gif.inc"
%include "usbrd.inc"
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
thick_ba:                               ; vertical: 4 dots wide (cols 2-5)
          times 16 db 3Ch
thick_bb:                               ; top right
          times 6 db 0
          times 3 db 0FCh
          times 7 db 3Ch
thick_bc:                               ; bottom right
          times 6 db 3Ch
          times 3 db 0FCh
          times 7 db 0
thick_c8:                               ; bottom left
          times 6 db 3Ch
          times 3 db 3Fh
          times 7 db 0
thick_c9:                               ; top left
          times 6 db 0
          times 3 db 3Fh
          times 7 db 3Ch
thick_cd:                               ; horizontal: 3 dots high (rows 6-8)
          times 6 db 0
          times 3 db 0FFh
          times 7 db 0


; =====================================================================
;  texts  (the guide: short, one thing a line)
; =====================================================================
s_plate   db "[ Picture Viewer ver.1 ]", 0
t_menu    db "Start menu", 0
t_load    db "Load from USB", 0
t_set     db "Settings", 0
t_save    db "Save to Drawer", 0
t_open    db "See from Drawer", 0
mm_items  dw s_m1, s_m2, s_m3
mm_dis    db 1, 1, 0
s_m1      db "Load picture from USB", 0
s_m2      db "See picture from Drawer", 0
s_m3      db "[ Back to TKx86 ]", 0
s_bmenu   db "[ Back to Start Menu ]", 0

g_menu    db "You can load your picture (photo, illustration)", 0
          db "        see it drawn with font dots", 0
          db "        save it in a Drawer to see it later", 0
          db 0FFh
s_nohdd   db "TKx86 disk not found", 0
g_usb     db "You can bring your pictures from Windows / Linux into this viewer", 0
          db "Accepted formats are .bmp / .jpg / .gif (animated GIFs too)", 0
          db "The file name must be ", 22h, "tkx86pic", 22h, " (e.g. tkx86pic.jpg)", 0
          db "Put the file in the top folder of the USB (FAT16 / FAT32 only)", 0
          db "* Insert the USB before turning on the PC", 0
          db 0FFh
s_rdusb   db "Reading USB...", 0
e_nodev   db "No USB found", 0
          db "- Is the USB FAT16 / FAT32 ?  (exFAT is not read)", 0
          db "- Was the USB in before turning on the PC ?", 0
          db 0FFh
e_none    db "No picture found", 0
          db "- Is the name ", 22h, "tkx86pic", 22h, " ?  (.jpg / .bmp / .gif, not .jpeg)", 0
          db "- Is it in the top folder of the USB ?", 0
          db 0FFh
e_rerr    db "USB read error", 0
          db 0FFh
s_x       db " x ", 0
s_fbad    db "this kind is not supported", 0
s_fbig    db "too large", 0
s_funk    db "not a JPEG / BMP / GIF picture", 0
s_fcant   db "cannot read", 0

it_names  dw s_i1, s_i2, s_i3, s_i4, s_i5, s_showb, s_bloadb, s_bmenub
set_rows  db 2, 3, 4, 5, 6, 8, 10, 11   ; the screen rows (from the work frame top)
s_i1      db "Size", 0
s_i2      db "Tone", 0
s_i3      db "Colors", 0
s_i4      db "Style", 0
s_i5      db "Rotation", 0
s_showb   db "[ Show Picture ]", 0
s_bloadb  db "[ Back to Load from USB ]", 0
s_bmenub  db "[ Back to Start Menu ]", 0
s_bpic    db "[ Back to Picture ]", 0
it_vals   dw vals_size, vals_tone, vals_colc, vals_style, vals_turn
vals_size  dw s_vs, s_vm, s_vl
vals_tone  dw s_tc, s_tg, s_tn
vals_colc  dw s_cm, s_cv
vals_colm  dw s_cm, s_cs
vals_style dw s_sso, s_ssh
vals_turn  dw s_t0, s_t1, s_t2, s_t3
vals_rotn  dw s_r0, s_r1, s_r2, s_r3  ; (the note: no degree sign)
s_vs      db "Small", 0
s_vm      db "Medium", 0
s_vl      db "Large", 0
s_tc      db "Color", 0
s_tg      db "Gray", 0
s_tn      db "Green", 0
s_cm      db "Matched to picture", 0
s_cv      db "Standard VGA 16", 0
s_cs      db "Standard 16 steps", 0
s_sso     db "Soft", 0
s_ssh     db "Sharp", 0
s_t0      db "0", 0F8h, 0
s_t1      db "90", 0F8h, 0
s_t2      db "180", 0F8h, 0
s_t3      db "270", 0F8h, 0
s_r0      db "0", 0
s_r1      db "90", 0
s_r2      db "180", 0
s_r3      db "270", 0

set_guide dw g_size, g_tone, g_colc, g_style, g_rot, g_show, g_none, g_none
g_size    db "Small    20 x 12 dots", 0
          db "Medium   40 x 25 dots", 0
          db "Large    80 x 50 dots  (full screen)", 0
          db 0FFh
g_tone    db "Color    in color", 0
          db "Gray     black and white", 0
          db "Green    like a green monitor", 0
          db 0FFh
g_colc    db "Matched to picture   16 colors picked from this picture", 0
          db "Standard VGA 16      the 16 fixed colors of the PC", 0
          db 0FFh
g_colm    db "Matched to picture   16 steps fitted to this picture", 0
          db "Standard 16 steps    16 even steps, dark to light", 0
          db 0FFh
g_style   db "Soft     mixes nearby dots  (for photos)", 0
          db "Sharp    keeps dots clear  (for pixel art)", 0
          db 0FFh
g_rot     db "Rotation   turns the picture to the right (clockwise)", 0
          db 0FFh
g_show    db "On the picture:  [Enter]  Save to Drawer", 0
          db "                 [Esc]    back to Settings", 0
          db 0FFh
g_none    db 0FFh
g_conv    db "Converting...", 0
          db 0FFh
g_cant    db "Cannot read this picture", 0
          db 0, "Push any key", 0
          db 0FFh

g_save    db "Choose an empty Drawer and push [Enter]", 0
          db "Saved as ", 22h, "Picture", 22h, " (you can change the name in TKx86)", 0
          db 0FFh
g_open    db "Choose a Drawer with a picture (in white) and push [Enter]", 0
          db 0FFh
cmsgs     dw 0, s_cused, s_saved, s_werr, s_ecant
s_cused   db "This Drawer is in use", 0
s_cpic    db "No picture in this Drawer", 0
s_saved   db "Saved", 0
s_werr    db "Disk write error (nothing saved)", 0
s_ecant   db "Cannot read this picture", 0
s_cabno   db "Cabinet No. ", 0
s_cabar   db " (", 0
s_cabarr  db 1Bh, " ", 1Ah, 0
s_cabarc  db ")", 0
s_kinds   db "PTIB"
s_tkpic   db "TKPIC ", 0
s_pname   db "Picture     "
s_note1   db "TKx86 Picture Viewer", 0
s_note1a  db "Picture Viewer  ", 0
s_frames  db " frames", 0
s_nsize   db "Size ", 0
s_lms     db "LMS"
s_nturn   db "  Rotation ", 0

        section .bss
Lgl       resb 1                        ; the layout of this screen
Lgr       resb 1
Lgt       resb 1
Lgb       resb 1
Lot       resb 1
Lob       resb 1
ttl_x     resw 1
sz        resb 1                        ; size 0 L, 1 M, 2 S
ssel      resb 1                        ; settings: row 0-7
sreach    resb 1                        ; settings: the last row reached
msel      resb 1                        ; start menu
fsel      resb 1                        ; the USB list
nohdd     resb 1
need_conv resb 1
usb_st    resb 1                        ; 0 not read yet, 1 list, 2 error
usb_err   resw 1
nfiles    resb 1
cur_ok    resb 1                        ; 1 = cur_file is open (pic_open done)
cur_file  resb 1
erow      resb 1
cab_mode  resb 1
cab_no    resb 1
cab_sel   resb 1                        ; 0-9, 10.. = the buttons
cab_nb    resb 1
cab_seek  resb 1                        ; 1 = put ">" on a drawer that can be chosen
cab_btnid resb 2
cab_btnt  resw 2
cab_title resw 1
cab_guide resw 1
cmsg      resb 1
saved     resb 1                        ; 1 = saved in this visit
svbits    resb 13                       ; the drawers saved in this visit
cab_kind  resb 10
cab_use   resb 10
cab_name  resb 120
dsel      resb 1
epos      resw 1                        ; save: bytes in secbuf
esec      resw 1                        ;       data sectors written
etot      resd 1                        ;       the size of the text
ewerr     resb 1
tsz       resd 1                        ; open: the size of the text
iread     resd 1                        ;       bytes read
isec      resw 1
ipos      resw 1
tch       resb 1
m_items   resw 1
m_dis     resw 1
m_n       resb 1
m_back    resb 1
m_row     resb 1
m_sel     resb 1
vchosen   resb 1
vcount    resb 1
fitems    resw 4                        ; the USB list: up to 3 files + Back
fdis      resb 4
fwhich    resb 4
fwhich_t  resb 1
ftxt      resb 3 * 48
nbuf      resb 8
ldpal     resb 48
lbuf      resb 80
bss_end:
