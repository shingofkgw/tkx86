;=====================================================================
;  screen.inc - BALUS: drawing the anatomy room (ver.1, the key layout)
;
;  The room is page 7 of the 80x25 text screen (B800:7000): the program on
;  the table keeps page 0. Everything is written straight into video memory
;  (ES = B800 while drawing).
;
;   (rows counted from 0 here; on the screen people count 1-25)
;   row 0       BALUS ver.1                 | [ Registers ] (rows 0-6)
;   row 2       Drawer 02: Sample P1        |   SI alone on row 1
;   rows 3-22   [ Memory 5000:  ASM Mode ]  | [ Flags ] (7-14) [ Stack ]
;               (row 4 = "Jump to:  ____",  |
;               17 lines from row 5)        | F1-F7, the same for every frame (16-22)
;   row 23      [Space] ...   [Enter] ...   (the frame that has the focus)
;   row 24      [Tab] [Esc] [Ctrl+J] Jump to   [F8] Undo   [F9] Save
;=====================================================================

VSEG            equ 0B800h
PAGE7           equ 7000h       ; page 7 of mode 03h

A_FRAME         equ 0Fh         ; white: frames, titles
A_TEXT          equ 0Fh         ; white: what matters
A_DIM           equ 07h         ; light gray: names, the letters of bytes
A_DARK          equ 08h         ; dark gray: outside the program, the line after the address
A_YEL           equ 0Eh         ; yellow: what is chosen, what changed
A_BLUE          equ 09h         ; light blue: the keys
A_HINT          equ 0Ah         ; light green: the guide lines
A_CPU           equ 0Ah         ; light green: the CPU (the > and its line)
A_RED           equ 0Ch         ; light red: errors, the stop mark
A_GRAY          equ 08h         ; dark gray: what cannot be chosen
A_SEL           equ 71h         ; blue on gray: what is being typed (as HxMode)
A_GREEN         equ 0Ah         ; light green: the start mark
A_BAD           equ 0FCh        ; blinking light red on gray: a field not taken
A_BADT          equ 8Ch         ; blinking light red: the same, on black

MARK_START      equ 10h         ; the start mark (a right triangle)
MARK_STOP       equ 0FEh        ; the stop mark (a small square)
MARK_BOTH       equ 07h         ; start and stop on one line (a dot, light blue)

; the frames
MEM_L           equ 0
MEM_R           equ 47
MEM_T           equ 3
MEM_B           equ 22
MEM_ASK         equ 4           ; the line under the title: "Jump to:" ...
MEM_ROW0        equ 5
MEM_LINES       equ 17
MEM_MCOL        equ 28          ; where the instructions start
REG_L           equ 48
REG_R           equ 79
REG_T           equ 0
REG_B           equ 6
FLG_L           equ 48
FLG_R           equ 62
FLG_T           equ 7
FLG_B           equ 14
STK_L           equ 63
STK_R           equ 79
STK_T           equ 7
STK_B           equ 14
STK_ROW0        equ 9
STK_LINES       equ 5
KP_ROW0         equ 16              ; F1-F7: rows 16-22
KP_COL          equ 49              ; (col 48 stays empty)
ROW_FOCUS       equ 23              ; Space / Enter of the frame that has the focus
ROW_BOTTOM      equ 24              ; Tab Esc Ctrl+J F8 F9
COL_ENTER       equ 31              ; [Enter] over [F8], for every frame (ends before F1-F7)
COL_TAB         equ 1
COL_ESC         equ 7
COL_JUMP        equ 13
COL_UNDO        equ 31

; focus
FO_MEM          equ 0
FO_REGS         equ 1
FO_FLAGS        equ 2
FO_LAST         equ 2

; DI = the cell (row AL, col AH) of page 7
at_rc:
        push    ax
        push    dx
        mov     dl, ah
        mov     ah, 80
        mul     ah
        xor     dh, dh
        add     ax, dx
        shl     ax, 1
        add     ax, PAGE7
        mov     di, ax
        pop     dx
        pop     ax
        ret

put_s:                                  ; SI = text (0 at the end), AH = colour
        lodsb
        or      al, al
        jz      .r
        stosw
        jmp     put_s
.r:     ret
put_sn:                                 ; the same, at most CX chars
        jcxz    .r
.l:     lodsb
        or      al, al
        jz      .r
        stosw
        loop    .l
.r:     ret
put_h2:                                 ; AL as 2 hex digits, colour BH
        push    ax
        push    cx
        mov     ah, al
        mov     cl, 4
        shr     al, cl
        call    .d
        mov     al, ah
        and     al, 0Fh
        call    .d
        pop     cx
        pop     ax
        ret
.d:     add     al, '0'
        cmp     al, '9'
        jbe     .p
        add     al, 7
.p:     push    ax
        mov     ah, bh
        stosw
        pop     ax
        ret
put_h4:                                 ; AX as 4 hex digits, colour BH
        xchg    al, ah
        call    put_h2
        xchg    al, ah
        jmp     put_h2
put_sp:                                 ; CX spaces, colour AH
        push    ax
        mov     al, ' '
        rep     stosw
        pop     ax
        ret

; clear the inside of a rectangle: rows DL..DH, cols BL..BH
clear_box:
        push    ax
        push    cx
        mov     al, dl
.r:     mov     ah, bl
        call    at_rc
        mov     cl, bh
        sub     cl, bl
        inc     cl
        xor     ch, ch
        push    ax
        mov     ax, (A_TEXT << 8) | ' '
        rep     stosw
        pop     ax
        inc     al
        cmp     al, dh
        jbe     .r
        pop     cx
        pop     ax
        ret

; a frame: rows DL..DH, cols BL..BH; AL = 0 thin white / 1 thick yellow
frame:
        push    ax
        mov     cx, thin_set
        mov     ah, A_FRAME
        or      al, al
        jz      .k
        mov     cx, thick_set
        mov     ah, A_YEL
.k:     mov     [fr_set], cx
        mov     [fr_attr], ah
        mov     al, dl                  ; top
        mov     ah, bl
        call    at_rc
        mov     si, [fr_set]
        mov     al, [si]
        call    .put
        mov     cl, bh
        sub     cl, bl
        dec     cl
        xor     ch, ch
        mov     al, [si + 1]
.t:     call    .put
        loop    .t
        mov     al, [si + 2]
        call    .put
        mov     al, dl                  ; sides
.s:     inc     al
        cmp     al, dh
        jae     .b
        push    ax
        mov     ah, bl
        call    at_rc
        mov     si, [fr_set]
        mov     al, [si + 3]
        call    .put
        pop     ax
        push    ax
        mov     ah, bh
        call    at_rc
        mov     al, [si + 3]
        call    .put
        pop     ax
        jmp     .s
.b:     mov     al, dh                  ; bottom
        mov     ah, bl
        call    at_rc
        mov     si, [fr_set]
        mov     al, [si + 4]
        call    .put
        mov     cl, bh
        sub     cl, bl
        dec     cl
        xor     ch, ch
        mov     al, [si + 1]
.bl:    call    .put
        loop    .bl
        mov     al, [si + 5]
        call    .put
        pop     ax
        ret
.put:   push    ax
        mov     ah, [fr_attr]
        stosw
        pop     ax
        ret

; "[ text ]" at row AL, col AH, colour BL. SI = text
title:
        call    at_rc
        push    bx
        mov     ah, bl
        mov     al, '['
        stosw
        mov     al, ' '
        stosw
        call    put_s
        mov     al, ' '
        stosw
        mov     al, ']'
        stosw
        pop     bx
        ret

fr_attr         db 0
fr_set          dw 0
thin_set        db 0DAh, 0C4h, 0BFh, 0B3h, 0C0h, 0D9h
thick_set       db 0C9h, 0CDh, 0BBh, 0BAh, 0C8h, 0BCh

; AL = 1 if the frame of focus AH has the focus (thick yellow)
is_focus:
        xor     al, al
        cmp     ah, [focus]
        jne     .r
        inc     al
.r:     ret

; ---- the whole room ----------------------------------------------------------
draw_all:
        push    es
        mov     ax, VSEG
        mov     es, ax
        cld
        mov     di, PAGE7
        mov     ax, (A_TEXT << 8) | ' '
        mov     cx, 2000
        rep     stosw
        pop     es
        call    draw_frames
        call    draw_head
        cmp     byte [prog_from], PF_UNSET  ; nothing chosen yet: the frames only
        je      .r
        call    draw_mem
        call    draw_regs
        call    draw_flags
        call    draw_stack
        call    draw_panel
.r:     ret

draw_frames:                            ; the frames and their titles (focus = thick)
        push    es
        mov     ax, VSEG
        mov     es, ax
        mov     ah, FO_MEM
        call    is_focus
        mov     dx, (MEM_B << 8) | MEM_T
        mov     bx, (MEM_R << 8) | MEM_L
        call    frame
        call    mem_title
        mov     ah, FO_REGS
        call    is_focus
        mov     dx, (REG_B << 8) | REG_T
        mov     bx, (REG_R << 8) | REG_L
        call    frame
        mov     ax, ((REG_L + 2) << 8) | REG_T
        mov     si, s_regs
        mov     bl, A_FRAME
        call    title
        mov     ah, FO_FLAGS
        call    is_focus
        mov     dx, (FLG_B << 8) | FLG_T
        mov     bx, (FLG_R << 8) | FLG_L
        call    frame
        mov     ax, ((FLG_L + 2) << 8) | FLG_T
        mov     si, s_flags
        mov     bl, A_FRAME
        call    title
        xor     al, al
        mov     dx, (STK_B << 8) | STK_T
        mov     bx, (STK_R << 8) | STK_L
        call    frame
        mov     ax, ((STK_L + 2) << 8) | STK_T
        mov     si, s_stack
        mov     bl, A_FRAME
        call    title
        pop     es
        ret

mem_title:                              ; "[ Memory 5000:  ASM Mode ]"   (ES = VSEG)
        mov     ax, ((MEM_L + 2) << 8) | MEM_T
        call    at_rc
        mov     ah, A_FRAME
        mov     si, s_mem1
        call    put_s
        mov     bh, A_FRAME
        mov     ax, [pane_seg]
        call    put_h4
        mov     ah, A_FRAME
        mov     si, s_mem2
        call    put_s
        mov     si, s_asm_mode
        cmp     byte [pane_view], 0
        je      .m
        mov     si, s_hex_mode
.m:     mov     ah, A_YEL
        call    put_s
        mov     ah, A_FRAME
        mov     si, s_mem3
        call    put_s
        ret

; ---- rows 0-2: BALUS ver.1, (empty), what is on the table ------------------------------
draw_head:
        push    es
        mov     ax, VSEG
        mov     es, ax
        mov     dx, 0200h               ; rows 0-2, cols 0-47
        mov     bx, (MEM_R << 8) | 0
        call    clear_box
        mov     ax, (18 << 8) | 0
        call    at_rc
        mov     si, s_title
        mov     ah, A_TEXT
        call    put_s
        mov     ax, (1 << 8) | 2
        call    at_rc
        mov     al, [prog_from]
        cmp     al, PF_TKX86
        je      .tk
        cmp     al, PF_NONE
        je      .e
        cmp     al, PF_UNSET
        je      .r
        mov     si, s_drawer            ; "Drawer 13: Kungfu" (13 yellow)
        mov     ah, A_TEXT
        call    put_s
        mov     al, [prog_from]
        aam                             ; AH = tens, AL = ones
        add     ax, '00'
        xchg    al, ah
        push    ax
        mov     ah, A_YEL
        stosw
        pop     ax
        mov     al, ah
        mov     ah, A_YEL
        stosw
        mov     ax, (A_TEXT << 8) | ':'
        stosw
        mov     al, ' '
        stosw
        mov     si, prog_name
        mov     ah, A_TEXT
        mov     cx, 12
        call    put_sn
        jmp     .r
.tk:    mov     si, s_tkx_t
        jmp     .s
.e:     mov     si, s_empty_t
.s:     mov     ah, A_TEXT
        call    put_s
.r:     pop     es
        ret

; ---- the big frame: memory as instructions or as bytes -----------------------------
draw_mem:
        push    es
        mov     ax, VSEG
        mov     es, ax
        mov     dx, ((MEM_B - 1) << 8) | (MEM_T + 1)
        mov     bx, ((MEM_R - 1) << 8) | (MEM_L + 1)
        call    clear_box
        call    mem_title
        cmp     byte [pane_view], 0
        je      .code
        call    draw_bytes
        jmp     .a
.code:  call    draw_code
.a:     cmp     byte [ask_on], 0
        je      .r
        call    draw_ask_in
.r:     pop     es
        ret

; AX = an offset in pane_seg. CF = 1: on the table, but outside the program
out_of_prog:
        cmp     word [pane_seg], TABLE_SEG
        jne     .in
        cmp     ax, [prog_org]
        jb      .out
        cmp     ax, [a_last]
        jae     .out
.in:    clc
        ret
.out:   stc
        ret

; the mark of offset range AX .. AX + CX - 1: ► start, ■ stop, • both (ln_mk, ln_mka)
line_mark:
        mov     byte [ln_mk], ' '
        mov     byte [ln_mka], A_TEXT
        push    bx
        push    dx
        xor     dl, dl                  ; DL bit 0 = start here, bit 1 = stop here
        mov     bx, [pane_seg]
        cmp     bx, [st_seg]
        jne     .ns
        mov     bx, [st_off]
        sub     bx, ax
        cmp     bx, cx
        jae     .ns
        or      dl, 1
.ns:    cmp     byte [stop_on], 0
        je      .m
        mov     bx, [pane_seg]
        cmp     bx, [stop_seg]
        jne     .m
        mov     bx, [stop_off]
        sub     bx, ax
        cmp     bx, cx
        jae     .m
        or      dl, 2
.m:     cmp     dl, 1
        jne     .m2
        mov     byte [ln_mk], MARK_START
        mov     byte [ln_mka], A_GREEN
.m2:    cmp     dl, 2
        jne     .m3
        mov     byte [ln_mk], MARK_STOP
        mov     byte [ln_mka], A_RED
.m3:    cmp     dl, 3
        jne     .r
        mov     byte [ln_mk], MARK_BOTH
        mov     byte [ln_mka], A_BLUE
.r:     pop     dx
        pop     bx
        ret

; is the line at AX the finger's? (always shown: F1 F2 F4 work from every frame)
; ln_sel = 1 (2: being written)
line_sel:
        mov     byte [ln_sel], 0
        cmp     ax, [pane_cur]
        jne     .r
        mov     byte [ln_sel], 1
        cmp     byte [ed_mode], ED_LINE
        jne     .r
        mov     byte [ln_sel], 2        ; being written
.r:     ret

; the colours and the mark of the line at AX (as code)
line_colours:
        mov     byte [ln_ad], A_DIM     ; the address gray, the rest white
        mov     byte [ln_a], A_TEXT
        mov     byte [ln_m], A_TEXT
        mov     byte [ln_c], A_DIM
        call    out_of_prog
        jnc     .in
        mov     byte [ln_ad], A_DARK
        mov     byte [ln_a], A_DARK
        mov     byte [ln_m], A_DARK
        mov     byte [ln_c], A_DARK
.in:    push    cx
        mov     cx, 1
        call    line_mark
        pop     cx
        call    line_sel
        cmp     byte [ln_sel], 0
        je      .r
        mov     byte [ln_ad], A_YEL     ; the finger: yellow (the mark keeps its colour)
        mov     byte [ln_a], A_YEL
        mov     byte [ln_m], A_YEL
.r:     ret

; one instruction a line:  "> 0005| CD10  ..    INT 10"
draw_code:
        mov     ax, [pane_seg]
        mov     [dis_seg], ax
        mov     ax, [pane_top]
        mov     [dis_ptr], ax
        mov     byte [ln_i], 0
.l:     mov     bl, [ln_i]
        cmp     bl, MEM_LINES
        jb      .go
        jmp     .e
.go:    xor     bh, bh
        shl     bx, 1
        mov     cx, [dis_ptr]
        mov     [line_offs + bx], cx
        mov     [ln_off], cx
        call    dis_one
        mov     [ln_len], al
        mov     ax, [ln_off]
        call    line_colours
        mov     al, [ln_i]
        add     al, MEM_ROW0
        mov     ah, MEM_L + 1
        call    at_rc
        mov     al, [ln_mk]
        mov     ah, [ln_mka]
        stosw
        mov     ax, (A_TEXT << 8) | ' '
        stosw
        mov     bh, [ln_ad]             ; the address
        mov     ax, [ln_off]
        call    put_h4
        mov     ax, (A_DARK << 8) | 0B3h
        stosw
        mov     ax, (A_TEXT << 8) | ' '
        stosw
        cmp     byte [ln_sel], 2
        jne     .nf
        call    draw_field
        jmp     .nx
.nf:    ; the room for bytes + chars: the mnemonic at min(MEM_MCOL, MEM_R - L)
        mov     si, dis_txt
        call    strlen
        xor     ah, ah
        mov     dx, MEM_R
        sub     dx, ax
        cmp     dx, MEM_MCOL
        jbe     .mc
        mov     dx, MEM_MCOL
.mc:    mov     [ln_mcol], dl
        sub     dx, 10                  ; W = mcol - 10 (bytes from col 9)
        jns     .w0
        xor     dx, dx
.w0:    mov     ax, dx                  ; slots = (W - 1) / 3, at most 6
        or      ax, ax
        jz      .s0
        dec     ax
.s0:    mov     cl, 3
        div     cl
        xor     ah, ah
        cmp     al, 6
        jbe     .s6
        mov     al, 6
.s6:    mov     [ln_slots], al
        mov     cl, [ln_len]            ; bytes shown: all, or slots - 1 and "+"
        mov     byte [ln_more], 0
        cmp     cl, al
        jbe     .nb
        mov     cl, al
        or      cl, cl
        jz      .nb0
        dec     cl
.nb0:   mov     byte [ln_more], 1
.nb:    mov     [ln_show], cl
        push    ds                      ; the bytes
        mov     si, [ln_off]
        mov     ds, [cs:pane_seg]
        mov     cl, [cs:ln_show]
        xor     ch, ch
        mov     bh, [cs:ln_a]
        jcxz    .hz
.hl:    lodsb
        call    put_h2
        loop    .hl
.hz:    pop     ds
        mov     al, [ln_slots]          ; pad the bytes to 2 x slots
        sub     al, [ln_show]
        shl     al, 1
        xor     ah, ah
        mov     cx, ax
        cmp     byte [ln_more], 0
        je      .pd
        dec     cx
        mov     al, '+'
        mov     ah, [ln_a]
        stosw
.pd:    mov     ah, A_TEXT
        inc     cx                      ; + the space
        call    put_sp
        push    ds                      ; the chars of the same bytes
        mov     si, [ln_off]
        mov     ds, [cs:pane_seg]
        mov     cl, [cs:ln_show]
        xor     ch, ch
        mov     ah, [cs:ln_c]
        jcxz    .cz
.cl:    lodsb
        call    printable
        stosw
        loop    .cl
.cz:    pop     ds
        mov     al, [ln_i]              ; the mnemonic
        add     al, MEM_ROW0
        mov     ah, [ln_mcol]
        call    at_rc
        mov     si, dis_txt
        mov     ah, [ln_m]
        mov     cx, 40
        call    put_sn
.nx:    inc     byte [ln_i]
        jmp     .l
.e:     mov     ax, [dis_ptr]
        mov     [pane_next], ax
        ret

; the line being written (an instruction): cmd_buf at DI, to the frame
FIELD_W         equ MEM_R - 9           ; cols 9 .. MEM_R - 1
A_FSEL          equ 1Eh                 ; yellow on blue: chosen (typing replaces it)
A_CUR           equ 71h                 ; the cursor in the field (a blue block)
draw_field:
        mov     si, cmd_buf
        mov     cx, FIELD_W
        mov     ah, A_SEL
        cmp     byte [in_selall], 0
        je      .b
        mov     ah, A_FSEL
.b:     cmp     byte [bad_field], 0     ; not taken: blinking red
        je      .t
        mov     ah, A_BAD
.t:     lodsb
        or      al, al
        jz      .c
        stosw
        loop    .t
        ret
.c:     cmp     byte [in_selall], 0
        jne     .f
        mov     ax, (A_CUR << 8) | 0DBh
        stosw
        dec     cx
.f:     mov     ah, A_SEL
        jmp     put_sp

; 8 bytes a line (as HxMode):  "> 0010| 48 65 6C 6C 6F 20 57 6F  Hello Wo"
draw_bytes:
        mov     byte [ln_i], 0
        mov     ax, [pane_top]
        mov     [ln_off], ax
.l:     mov     bl, [ln_i]
        cmp     bl, MEM_LINES
        jb      .go
        mov     ax, [ln_off]
        mov     [pane_next], ax
        ret
.go:    xor     bh, bh
        shl     bx, 1
        mov     ax, [ln_off]
        mov     [line_offs + bx], ax
        push    cx                      ; the marks: in this row?
        mov     cx, 8
        call    line_mark
        pop     cx
        call    line_sel
.s:     mov     al, [ln_i]
        add     al, MEM_ROW0
        mov     ah, MEM_L + 1
        call    at_rc
        mov     al, [ln_mk]
        mov     ah, [ln_mka]
        stosw
        mov     ax, (A_TEXT << 8) | ' '
        stosw
        mov     ax, [ln_off]
        mov     bh, A_TEXT
        call    out_of_prog
        jnc     .a0
        mov     bh, A_DARK
.a0:    cmp     bh, A_TEXT              ; the address gray (dark outside, yellow chosen)
        jne     .a2
        mov     bh, A_DIM
.a2:    cmp     byte [ln_sel], 0
        je      .a1
        mov     bh, A_YEL
.a1:    mov     ax, [ln_off]
        call    put_h4
        mov     ax, (A_DARK << 8) | 0B3h
        stosw
        mov     ax, (A_TEXT << 8) | ' '
        stosw
        xor     cx, cx                  ; the 8 bytes
.b:     call    byte_at
        call    byte_attr
        call    put_h2
        mov     ax, (A_TEXT << 8) | ' '
        stosw
        inc     cx
        cmp     cx, 8
        jb      .b
        xor     cx, cx                  ; the 8 chars
.c:     call    byte_at
        call    printable
        call    byte_attr
        cmp     bh, A_TEXT
        jne     .ca
        mov     bh, A_DIM
.ca:    cmp     bh, A_SEL
        jne     .cb
        mov     bh, A_YEL
.cb:    mov     ah, bh
        stosw
        inc     cx
        cmp     cx, 8
        jb      .c
        add     word [ln_off], 8
        inc     byte [ln_i]
        jmp     .l

byte_at:                                ; AL = byte CX of the line at ln_off (or the row being edited)
        cmp     byte [ln_sel], 0
        je      .m
        cmp     byte [ed_mode], ED_ROW
        jne     .m
        push    bx
        mov     bx, cx
        mov     al, [ed_buf + bx]
        pop     bx
        ret
.m:     push    ds
        push    si
        mov     si, [cs:ln_off]
        add     si, cx
        mov     ds, [cs:pane_seg]
        mov     al, [si]
        pop     si
        pop     ds
        ret
byte_attr:                              ; BH = the colour of byte CX of this line (keeps AX)
        push    ax
        mov     ax, [ln_off]
        add     ax, cx
        mov     bh, A_TEXT
        call    out_of_prog
        jnc     .c
        mov     bh, A_DARK
.c:     cmp     byte [ln_sel], 0
        je      .r
        mov     bh, A_YEL
        cmp     byte [ed_mode], ED_ROW
        jne     .r
        cmp     cl, [ed_sel]
        jne     .r
        mov     bh, A_SEL
.r:     pop     ax
        ret

printable:                              ; AL -> itself or "."
        cmp     al, 20h
        jb      .d
        cmp     al, 7Eh
        jbe     .r
.d:     mov     al, '.'
.r:     ret

ln_i            db 0
ln_off          dw 0
ln_len          db 0
ln_sel          db 0
ln_mk           db 0
ln_mka          db 0
ln_a            db 0
ln_ad           db 0
ln_m            db 0
ln_c            db 0
ln_mcol         db 0
ln_slots        db 0
ln_show         db 0
ln_more         db 0
line_offs       times MEM_LINES dw 0
pane_next       dw 0            ; the address after the last line

; ---- the line under the Memory title: "Jump to:  __5A" (as HxMode's Jump to) --------
draw_ask:
        push    es
        mov     ax, VSEG
        mov     es, ax
        call    draw_ask_in
        pop     es
        ret
draw_ask_in:                            ; (ES = VSEG)
        mov     dx, (MEM_ASK << 8) | MEM_ASK
        mov     bx, ((MEM_R - 1) << 8) | (MEM_L + 1)
        call    clear_box
        cmp     byte [ask_on], 0
        je      .r
        mov     ax, ((MEM_L + 2) << 8) | MEM_ASK
        call    at_rc
        mov     si, s_ask_jump
        mov     ah, A_YEL
        call    put_s
        mov     ax, [jmp_val]
        mov     dl, [jmp_n]
        jmp     put_cells
.r:     ret

ask_on          db 0
jmp_val         dw 0
jmp_n           db 0

; 4 cells of a hex value being typed (as HxMode): AX = the value, DL = digits typed
; (from the right); the cells not typed yet are "_". Blue on gray.  (ES:DI)
put_cells:
        push    cx
        push    bx
        mov     bx, ax
        mov     cx, 4
.l:     push    cx
        mov     al, '_'
        cmp     cl, dl                  ; cell 4-CX from the left: typed if CX <= DL
        ja      .p
        mov     ax, bx                  ; the digit of this cell: bits 4*(CX-1)
        dec     cl
        shl     cl, 1
        shl     cl, 1
        shr     ax, cl
        and     al, 0Fh
        add     al, '0'
        cmp     al, '9'
        jbe     .p
        add     al, 7
.p:     mov     ah, A_SEL
        stosw
        pop     cx
        loop    .l
        pop     bx
        pop     cx
        ret

; ---- Registers: AX BX CX DX | CS DS ES SS | SI DI BP SP IP ----------------------------
REG_N           equ 13
draw_regs:
        push    es
        mov     ax, VSEG
        mov     es, ax
        mov     dx, ((REG_B - 1) << 8) | (REG_T + 1)
        mov     bx, ((REG_R - 1) << 8) | (REG_L + 1)
        call    clear_box
        mov     si, reg_tbl
        xor     cx, cx                  ; CL = index
.l:     lodsw
        or      al, al
        jz      .r
        mov     [rg_name], ax
        lodsb
        xor     ah, ah
        mov     bx, ax                  ; offset
        lodsw                           ; row, col
        call    at_rc
        mov     dl, A_DIM               ; the name gray, the value white (yellow if changed)
        mov     dh, A_TEXT
        mov     ax, [r_regs + bx]
        cmp     ax, [p_regs + bx]
        je      .c
        mov     dh, A_YEL
.c:     cmp     byte [focus], FO_REGS
        jne     .p
        cmp     cl, [reg_sel]
        jne     .p
        mov     dx, (A_YEL << 8) | A_YEL ; chosen: yellow
        cmp     byte [ed_mode], ED_REG
        jne     .p
        mov     dh, A_SEL               ; being typed: 4 cells, as HxMode's Jump to
.p:     push    ax
        mov     ax, [rg_name]
        mov     ah, dl
        stosw
        mov     al, [rg_name + 1]
        stosw
        mov     al, ' '
        stosw
        pop     ax
        cmp     dh, A_SEL
        jne     .v
        push    dx
        mov     ax, [ed_val]
        mov     dl, [ed_n]
        call    put_cells
        pop     dx
        jmp     .nx
.v:     mov     bh, dh
        call    put_h4
.nx:    inc     cx
        jmp     .l
.r:     pop     es
        ret

rg_name         dw 0
reg_tbl:                                ; name, offset, row, col (the index order: down the columns)
        db "AX", R_AX, 2, 50
        db "BX", R_BX, 3, 50
        db "CX", R_CX, 4, 50
        db "DX", R_DX, 5, 50
        db "CS", R_CS, 2, 60
        db "DS", R_DS, 3, 60
        db "ES", R_ES, 4, 60
        db "SS", R_SS, 5, 60
        db "SI", R_SI, 1, 70            ; (alone in the line under the title)
        db "DI", R_DI, 2, 70
        db "BP", R_BP, 3, 70
        db "SP", R_SP, 4, 70
        db "IP", R_IP, 5, 70
        db 0, 0

; ---- Flags: ZF SF PF CF OF | AF IF DF TF ------------------------------------------
FLAG_N          equ 9
draw_flags:
        push    es
        mov     ax, VSEG
        mov     es, ax
        xor     cx, cx
.l:     mov     al, cl                  ; row, col
        mov     ah, FLG_L + 2
        cmp     al, 5
        jb      .rc
        sub     al, 5
        mov     ah, FLG_L + 9
.rc:    add     al, FLG_T + 2
        call    at_rc
        mov     bx, cx
        mov     al, [flag_bits + bx]
        push    cx
        mov     cl, al
        mov     dx, 1
        shl     dx, cl
        pop     cx
        mov     ah, A_DIM               ; the name
        mov     bh, A_TEXT              ; the value
        mov     si, [r_fl]
        xor     si, [p_fl]
        test    si, dx
        jz      .c
        mov     bh, A_YEL
.c:     cmp     byte [focus], FO_FLAGS
        jne     .p
        cmp     cl, [flag_sel]
        jne     .p
        mov     ah, A_YEL
        mov     bh, A_YEL
.p:     mov     bl, cl                  ; the name: 2 chars
        shl     bl, 1
        push    bx
        xor     bh, bh
        mov     al, [s_flagnames + bx]
        stosw
        mov     al, [s_flagnames + bx + 1]
        stosw
        pop     bx
        mov     al, ' '
        stosw
        mov     ah, bh
        mov     al, '0'
        test    [r_fl], dx
        jz      .v
        inc     al
.v:     stosw
        inc     cx
        cmp     cx, FLAG_N
        jb      .l
        pop     es
        ret

s_flagnames     db "ZFSFPFCFOFAFIFDFTF"
flag_bits       db 6, 7, 2, 0, 11, 4, 9, 10, 8

; ---- Stack: the top first ------------------------------------------------------------
draw_stack:
        push    es
        mov     ax, VSEG
        mov     es, ax
        mov     dx, ((STK_B - 1) << 8) | (STK_T + 1)
        mov     bx, ((STK_R - 1) << 8) | (STK_L + 1)
        call    clear_box
        xor     dx, dx                  ; DX = items: (10000h - SP) / 2
        mov     ax, [r_sp]
        or      ax, ax
        jz      .n
        neg     ax
        shr     ax, 1
        mov     dx, ax
.n:     or      dx, dx                  ; empty: nothing
        jz      .r
        mov     ax, ((STK_L + 1) << 8) | STK_ROW0
        call    at_rc
        mov     ax, (A_GREEN << 8) | '>'  ; the top (where SP points): green
        stosw
        xor     cx, cx
        mov     si, [r_sp]
.l:     cmp     cx, dx
        jae     .more
        cmp     cx, STK_LINES
        jae     .more
        mov     al, cl
        add     al, STK_ROW0
        mov     ah, STK_L + 3
        call    at_rc
        mov     bh, A_DIM
        mov     ax, si
        call    put_h4
        mov     ax, (A_TEXT << 8) | ' '
        stosw
        push    ds
        mov     ds, [cs:r_ss]
        mov     ax, [si]
        pop     ds
        mov     bh, A_TEXT
        or      cx, cx                  ; the top is yellow if SP just moved
        jnz     .v
        push    ax
        mov     ax, [r_sp]
        cmp     ax, [p_regs + R_SP]
        pop     ax
        je      .v
        mov     bh, A_YEL
.v:     call    put_h4
        add     si, 2
        inc     cx
        jmp     .l
.more:  sub     dx, cx                  ; "+n" on the bottom line
        jz      .r
        mov     ax, ((STK_L + 9) << 8) | STK_B
        call    at_rc
        mov     ax, (A_DIM << 8) | '+'
        stosw
        mov     ax, dx
        mov     bh, A_DIM
        cmp     ax, 0FFh
        jbe     .two
        call    put_h4
        jmp     .r
.two:   call    put_h2
.r:     pop     es
        ret

; ---- the keys --------------------------------------------------------------------------
;   rows 16-22, col 49: F1-F7, the same for every frame (what runs the program)
;   row 23: [Space] ... (col 1)  [Enter] ... (col 31, over [F8]) of the frame that has the
;           focus. While typing: [Enter] ... at col 1, over [Esc] Cancel
;   row 24: [Tab] [Esc] [Ctrl+J] Jump to (Memory)  [F8] Undo / Redo  [F9] Save (col 49)
; A "rich" text: 1 white, 2 gray, 3 green, 4 red, 5 blue (a key), 6 yellow, then chars.
; kp_dim = 1: all gray (the key does nothing now)
draw_panel:
        push    es
        mov     ax, VSEG
        mov     es, ax
        mov     dx, (MEM_B << 8) | (KP_ROW0 - 1)
        mov     bx, (79 << 8) | (KP_COL - 1)
        call    clear_box
        mov     dx, (ROW_BOTTOM << 8) | ROW_FOCUS
        mov     bx, (79 << 8) | 0
        call    clear_box
        cmp     byte [prog_from], PF_UNSET  ; nothing chosen yet: no keys
        jne     .go
        jmp     .r
.go:    xor     al, al                  ; typing / walking: the F keys gray
        cmp     byte [ed_mode], ED_NONE
        jne     .bz
        cmp     byte [ask_on], 0
        jne     .bz
        cmp     byte [wk_on], 0
        je      .nb
.bz:    inc     al
.nb:    mov     [kp_busy], al
        mov     byte [kp_alldim], 0
        call    kp_fkeys
        cmp     byte [wk_on], 0         ; Slow: everything gray but F7 (any key stops it,
        je      .nw                     ;  F7 is the one shown, as for Normal)
        mov     byte [kp_alldim], 1
        jmp     .free
.nw:    cmp     byte [kp_busy], 0
        je      .free
        mov     si, kp_en_mem           ; typing: what Enter does, Esc = Cancel
        cmp     byte [ask_on], 0
        je      .t1
        mov     si, kp_en_jump
        jmp     .t2
.t1:    cmp     byte [ed_mode], ED_REG
        jne     .t2
        mov     si, kp_en_set
.t2:    mov     ax, (COL_TAB << 8) | ROW_FOCUS
        xor     dl, dl
        call    kp_at
        mov     si, kp_esc_cancel
        mov     ax, (COL_TAB << 8) | ROW_BOTTOM
        call    kp_at
        mov     dl, 1
        call    kp_undo
        mov     dl, 1
        call    kp_save
        jmp     .r
.free:  mov     al, [focus]
        cmp     al, FO_REGS
        je      .regs
        cmp     al, FO_FLAGS
        je      .flags
        mov     si, kp_sp_asm           ; Memory: the mode Space goes to is white
        cmp     byte [pane_view], 0
        je      .sm
        mov     si, kp_sp_hex
.sm:    mov     ax, (COL_TAB << 8) | ROW_FOCUS
        xor     dl, dl
        call    kp_at
        mov     si, kp_en_code
        cmp     byte [pane_view], 0
        je      .e1
        mov     si, kp_en_bytes
.e1:    call    kp_enter
        mov     si, kp_jump
        mov     ax, (COL_JUMP << 8) | ROW_BOTTOM
        xor     dl, dl
        call    kp_at
        jmp     .row24
.regs:  mov     si, kp_sp_ra            ; Space: see target (gray: there already / nowhere)
        mov     dl, 1
        cmp     byte [rp_on], 0
        jne     .rs
        call    rp_target               ; (AX BX CX DX change)
        mov     si, kp_sp_ra
        mov     dl, 0
        jnc     .rs
        mov     dl, 1
.rs:    mov     ax, (COL_TAB << 8) | ROW_FOCUS
        call    kp_at
        mov     si, kp_en_val
        call    kp_enter
        jmp     .row24
.flags: mov     si, kp_en_flip
        call    kp_enter
.row24: mov     si, kp_tab
        mov     ax, (COL_TAB << 8) | ROW_BOTTOM
        xor     dl, dl
        call    kp_at
        mov     si, kp_esc
        mov     ax, (COL_ESC << 8) | ROW_BOTTOM
        call    kp_at
        xor     dl, dl
        cmp     byte [undo_kind], 0
        jne     .u
        inc     dl
.u:     call    kp_undo
        xor     dl, dl
        call    kp_save
        cmp     byte [kp_alldim], 0     ; Slow: F7 white
        je      .r
        mov     byte [kp_alldim], 0
        mov     al, 6
        mov     si, kp_f7
        xor     dl, dl
        call    kp_line
.r:     pop     es
        ret

kp_enter:                               ; row 23, col 38: SI (white)
        mov     ax, (COL_ENTER << 8) | ROW_FOCUS
        xor     dl, dl
        jmp     kp_at
kp_undo:                                ; row 24: [F8] Undo / Redo, DL = 1: gray
        mov     si, kp_f8_undo
        cmp     byte [undo_redo], 0
        je      .s
        mov     si, kp_f8_redo
.s:     mov     ax, (COL_UNDO << 8) | ROW_BOTTOM
        jmp     kp_at
kp_save:                                ; row 24, under F7: [F9] Save, DL = 1: gray
        mov     si, kp_f9
        mov     ax, (KP_COL << 8) | ROW_BOTTOM
        jmp     kp_at

; F1-F7 (rows 16-22). kp_busy = 1: all gray
kp_fkeys:
        mov     dl, [kp_busy]           ; F1 / F2: as code only
        cmp     byte [pane_view], 0
        je      .f1
        mov     dl, 1
.f1:    mov     si, kp_f1_a
        push    dx
        call    on_start
        pop     dx
        jne     .f1s
        mov     si, kp_f1_b
        mov     ax, [st_seg]            ; ► at the top already: nothing to do
        cmp     ax, TABLE_SEG
        jne     .f1s
        mov     ax, [st_off]
        cmp     ax, [prog_org]
        jne     .f1s
        mov     dl, 1
.f1s:   xor     al, al
        call    kp_line
        mov     bh, [kp_attr]           ; "from 0000"
        mov     ax, [prog_org]
        call    put_h4
        mov     dl, [kp_busy]           ; F2
        cmp     byte [pane_view], 0
        je      .f2
        mov     dl, 1
.f2:    mov     si, kp_f2_a
        push    dx
        call    on_stop
        pop     dx
        jne     .f2s
        mov     si, kp_f2_b
.f2s:   mov     al, 1
        call    kp_line
        mov     dl, [kp_busy]           ; F3
        mov     al, 2
        mov     si, kp_f3
        call    kp_line
        mov     dl, [kp_busy]           ; F4: as code only
        cmp     byte [pane_view], 0
        je      .f4
        mov     dl, 1
.f4:    mov     al, 3
        mov     si, kp_f4
        call    kp_line
        mov     dl, [kp_busy]           ; F5
        mov     al, 4
        mov     si, kp_f5
        call    kp_line
        mov     dl, [kp_busy]           ; F6
        mov     al, 5
        mov     si, kp_f6p
        cmp     byte [prog_from], PF_TKX86
        jne     .f6
        mov     si, kp_f6o
.f6:    call    kp_line
        mov     dl, [kp_busy]           ; F7
        mov     al, 6
        mov     si, kp_f7
        jmp     kp_line

; row KP_ROW0 + AL, col KP_COL: SI = rich text, DL = 1: gray     (ES = VSEG)
kp_line:
        add     al, KP_ROW0
        mov     ah, KP_COL
; row AL, col AH: SI = rich text, DL = 1: gray
kp_at:
        or      dl, [kp_alldim]
        mov     [kp_dim], dl
        call    at_rc
        jmp     put_rich

put_rich:
        mov     ah, A_TEXT
        cmp     byte [kp_dim], 0
        je      .l
        mov     ah, A_GRAY
.l:     lodsb
        or      al, al
        jz      .r
        cmp     al, 7                   ; 1 .. 6: a colour (7 = the dot itself)
        jae     .c
        cmp     byte [kp_dim], 0
        jne     .l
        push    bx
        mov     bl, al
        xor     bh, bh
        mov     ah, [rich_attr + bx]
        pop     bx
        jmp     .l
.c:     stosw
        jmp     .l
.r:     mov     [kp_attr], ah
        ret

; the keys only (rows 15-24): after a key changed what they say
draw_bottom     equ draw_panel

rich_attr       db 0, A_TEXT, A_GRAY, A_GREEN, A_RED, A_BLUE, A_YEL
kp_dim          db 0
kp_attr         db 0
kp_busy         db 0
kp_alldim       db 0            ; 1: every key gray (Slow)

kp_sp_asm       db 5, "[Space] ", 2, "ASM Mode / ", 1, "Hex Mode", 0    ; (now ASM: Space = Hex)
kp_sp_hex       db 5, "[Space] ", 1, "ASM Mode", 2, " / Hex Mode", 0
kp_en_code      db 5, "[Enter] ", 1, "Edit Code", 0
kp_en_bytes     db 5, "[Enter] ", 1, "Edit Bytes", 0
kp_en_val       db 5, "[Enter] ", 1, "Edit Value", 0
kp_en_flip      db 5, "[Enter] ", 1, "Flip 0 / 1", 0
kp_en_mem       db 5, "[Enter] ", 1, "Write to Memory", 0
kp_en_set       db 5, "[Enter] ", 1, "Set Value", 0
kp_en_jump      db 5, "[Enter] ", 1, "Jump", 0
kp_esc_cancel   db 5, "[Esc] ", 1, "Cancel", 0
kp_sp_ra        db 5, "[Space] ", 1, "See target", 0
kp_tab          db 5, "[Tab]", 0
kp_esc          db 5, "[Esc]", 0
kp_jump         db 5, "[Ctrl+J] ", 1, "Jump to", 0
kp_f8_undo      db 5, "[F8] ", 1, "Undo", 0
kp_f8_redo      db 5, "[F8] ", 1, "Redo", 0
kp_f9           db 5, "[F9] ", 1, "Save", 0
kp_f1_a         db 5, "[F1] ", 3, MARK_START, 1, " Start here", 2, " / from ", 0
kp_f1_b         db 5, "[F1] ", 3, MARK_START, 2, " Start here / ", 1, "from ", 0
kp_f2_a         db 5, "[F2] ", 4, MARK_STOP, 1, " Stop here", 2, " / Remove Stop", 0
kp_f2_b         db 5, "[F2] ", 4, MARK_STOP, 2, " Stop here / ", 1, "Remove Stop", 0
kp_f3           db 5, "[F3] ", 1, "Look at Program Screen", 0
kp_f4           db 5, "[F4] ", 1, "Step   (exec ", 6, "yellow", 1, " line)", 0
kp_f5           db 5, "[F5] ", 1, "Slow   (exec ", 3, MARK_START, 1, " to ", 4, MARK_STOP, 1, ")", 0
kp_f6p          db 5, "[F6] ", 1, "Normal (exec ", 3, MARK_START, 1, " to ", 4, MARK_STOP, 1, ")", 0
kp_f6o          db 5, "[F6] ", 1, "Run OS (TKx86)", 0
kp_f7           db 5, "[F7] ", 1, "Stop exec", 0

; ---- pop-ups: a word to read, a question ------------------------------------------------
; A small box in the middle, as wide as its words: a blank line above and below
; (and between two lines). No keys line: any key closes a word, Y / N answer a question.
; SI = line 1, BX = line 2 (0: none), AH = the colour
popup_box:
        push    es
        mov     [pp_attr], ah
        mov     [pp_s1], si
        mov     [pp_s2], bx
        call    strlen
        mov     cl, al
        or      bx, bx
        jz      .w
        mov     si, bx
        call    strlen
        cmp     al, cl
        jbe     .w
        mov     cl, al
.w:     add     cl, 8                   ; "|   words   |"
        mov     bl, 80                  ; cols BL .. BH
        sub     bl, cl
        shr     bl, 1
        mov     bh, bl
        add     bh, cl
        dec     bh
        mov     dx, (14 << 8) | 10      ; rows 10-14 (two lines: 9-15)
        cmp     word [pp_s2], 0
        je      .h
        mov     dx, (15 << 8) | 9
.h:     mov     ax, VSEG
        mov     es, ax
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
        push    bx
        push    dx
        call    frame
        pop     dx
        pop     bx
        mov     al, dl                  ; the words: 3 spaces in
        add     al, 2
        mov     ah, bl
        add     ah, 4
        push    ax
        call    at_rc
        mov     si, [pp_s1]
        mov     ah, [pp_attr]
        call    put_s
        pop     ax
        cmp     word [pp_s2], 0
        je      .r
        add     al, 2
        call    at_rc
        mov     si, [pp_s2]
        mov     ah, [pp_attr]
        call    put_s
.r:     pop     es
        ret

pp_attr         db 0
pp_s1           dw 0
pp_s2           dw 0

; SI = a word to read (white): any key, then the room again
notice:
        mov     ah, A_TEXT
notice_c:
        xor     bx, bx
        call    popup_box
        call    get_key
        jmp     draw_all
; SI = a question of two lines (red), the second right after the first's 0.
; AL = the key (lower case). Then the room again
ask_key:
        mov     bx, si
.e:     cmp     byte [bx], 0
        je      .s
        inc     bx
        jmp     .e
.s:     inc     bx
        mov     ah, A_RED
        call    popup_box
        call    get_key
        call    lower
        push    ax
        call    draw_all
        pop     ax
        ret
; SI = a question (red) "(Y/N)?". CF = 0 only for Y
yes_no:
        mov     ah, A_RED
        xor     bx, bx
        call    popup_box
        call    get_key
        call    lower
        push    ax
        call    draw_all
        pop     ax
        cmp     al, 'y'
        je      .y
        stc
        ret
.y:     clc
        ret

; the old message lines are gone: what happened is seen on the screen, a word
; that must be read comes in a pop-up
hint_ok:
        ret
hint_err:                               ; SI = what went wrong (red, in a pop-up)
        mov     ah, A_RED
        jmp     notice_c

s_title         db "BALUS ver.1", 0
s_drawer        db "Drawer ", 0
s_empty_t       db "New Program", 0
s_tkx_t         db "OS (TKx86)", 0
s_regs          db "Registers", 0
s_flags         db "Flags", 0
s_stack         db "Stack", 0
s_mem1          db "[ Memory ", 0
s_mem2          db ":  ", 0
s_mem3          db " ]", 0
s_asm_mode      db "ASM Mode", 0
s_hex_mode      db "Hex Mode", 0
