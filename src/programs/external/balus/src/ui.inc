;=====================================================================
;  ui.inc - BALUS: the keys (ver.1, prototype 4)
;
;  F1-F7 (bottom right) work from every frame, on the yellow line of Memory:
;  F1 ► Start here / from 0000     F2 ■ Stop here / Remove Stop
;  F3 Look at Program Screen       F4 Step   (exec yellow line)
;  F5 Slow   (exec ► to ■)         F6 Normal (exec ► to ■) / Run OS (TKx86)
;  F7 Stop exec (while it runs)
;  Row 24: Tab / Shift+Tab (Memory -> Registers -> Flags), Esc, Ctrl+J Jump to
;  (Memory), F8 Undo / Redo (the last change only), F9 Save.
;  Esc: one step out (stop typing / back to Memory / in Memory: Exit BALUS?)
;
;  ► = the start, ■ = the stop. The yellow line (the finger) is the next line
;  to run: Step, Walk and Run take it along.
;
;  Memory:    Up/Down PgUp/PgDn Home/End choose a line, Space = ASM / Hex,
;             Enter = Edit Code (an instruction) / Edit Bytes (8, as HxMode)
;  Registers: arrows choose, Enter = Edit Value, Space = see where it points
;  Flags:     arrows choose, Enter = flip 0 / 1
;=====================================================================

ED_NONE         equ 0
ED_ROW          equ 1           ; 8 bytes of the Memory frame
ED_REG          equ 2           ; a register
ED_LINE         equ 3           ; an instruction, written over its line

K_UP            equ 48h
K_DOWN          equ 50h
K_LEFT          equ 4Bh
K_RIGHT         equ 4Dh
K_PGUP          equ 49h
K_PGDN          equ 51h
K_HOME          equ 47h
K_END           equ 4Fh

focus           db FO_MEM
ed_mode         db ED_NONE
ed_sel          db 0
ed_buf          times 8 db 0
ed_val          dw 0
reg_sel         db 0
flag_sel        db 0
in_selall       db 0            ; the field is chosen: typing replaces it
ed_n            db 0            ; digits typed into a register (0-4)
wk_on           db 0            ; walking (the keys say: any key stops)
key             dw 0

; ---- the main loop -----------------------------------------------------------
main_loop:
        call    get_key                 ; AX
        mov     [key], ax
        cmp     al, 1Bh
        jne     .ne
        call    esc_key
        jmp     main_loop
.ne:    cmp     byte [ed_mode], ED_NONE ; typing a value: the keys go there
        jne     .disp
        mov     si, fkey_tbl
.fk:    mov     bx, [si]
        or      bx, bx
        jz      .tab
        cmp     ax, bx
        je      .call
        add     si, 4
        jmp     .fk
.call:  call    [si + 2]
        jmp     main_loop
.tab:   cmp     al, 9                   ; Tab / Shift+Tab
        je      .tb
        cmp     ax, 0F00h
        jne     .disp
.tb:    mov     al, [focus]
        cmp     word [key], 0F00h
        je      .back
        inc     al
        cmp     al, FO_LAST
        jbe     .set
        xor     al, al
        jmp     .set
.back:  dec     al
        jns     .set
        mov     al, FO_LAST
.set:   call    set_focus
        jmp     main_loop
.disp:  mov     bl, [focus]
        xor     bh, bh
        shl     bx, 1
        call    [focus_keys + bx]
        jmp     main_loop

focus_keys      dw keys_mem, keys_regs, keys_flags

fkey_tbl:
        dw 3B00h, key_start             ; F1
        dw 3C00h, key_stop              ; F2
        dw 3D00h, key_screen            ; F3
        dw 3E00h, key_step              ; F4
        dw 3F00h, key_walk              ; F5
        dw 4000h, key_run               ; F6
        dw 4200h, key_undo              ; F8
        dw 4300h, op_save               ; F9
        dw 0

get_key:
        xor     ah, ah
        int     16h
        ret

; Esc: one step out
esc_key:
        cmp     byte [ed_mode], ED_NONE ; typing a value: cancel it
        je      .e1
        mov     byte [ed_mode], ED_NONE
        call    draw_mem
        call    draw_regs
        jmp     focus_guide
.e1:    cmp     byte [focus], FO_MEM    ; Registers / Flags: back to Memory
        je      .e2
        cmp     byte [rp_on], 0         ; (Registers looking at a target: back first)
        je      .e3
        jmp     rp_back
.e3:
        mov     al, FO_MEM
        jmp     set_focus
.e2:    jmp     exit_ask                ; Memory: Exit BALUS?

; the focus: AL = FO_..
set_focus:
        mov     [focus], al
        mov     byte [ed_mode], ED_NONE
        mov     byte [rp_on], 0
        call    draw_frames
        call    draw_mem
        call    draw_regs
        call    draw_flags
        ; (fall through)
; the keys (F1-F7 and rows 23-24)
focus_guide:
        jmp     draw_panel

; is the finger on the start (►)? ZF = 1 if yes
on_start:
        mov     ax, [pane_seg]
        cmp     ax, [st_seg]
        jne     .r
        mov     ax, [pane_cur]
        cmp     ax, [st_off]
.r:     ret

; is the finger on the stop (■)? ZF = 1 if yes
on_stop:
        cmp     byte [stop_on], 0
        je      .no
        mov     ax, [pane_seg]
        cmp     ax, [stop_seg]
        jne     .r
        mov     ax, [pane_cur]
        cmp     ax, [stop_off]
.r:     ret
.no:    or      sp, sp                  ; (ZF = 0)
        ret

; ---- F3 -----------------------------------------------------------------------------
key_screen:
        call    show_prog
        jmp     focus_guide

; ---- F1 / F2: the marks on the yellow line (as code, from every frame) -----------------
key_start:                              ; F1: ► on the finger's line; on it: ► to the top
        cmp     byte [pane_view], 0
        jne     .r
        call    on_start
        jne     .here
        mov     word [st_seg], TABLE_SEG ; back to the first line of the program
        mov     ax, [prog_org]
        mov     [st_off], ax
        jmp     .d
.here:  mov     ax, [pane_seg]
        mov     [st_seg], ax
        mov     ax, [pane_cur]
        mov     [st_off], ax
.d:     call    draw_mem
        jmp     draw_panel
.r:     ret

key_stop:                               ; F2: ■ on the finger's line (on it: off)
        cmp     byte [pane_view], 0
        jne     .r
        call    on_stop
        jne     .set
        mov     byte [stop_on], 0
        jmp     .d
.set:   mov     ax, [pane_seg]
        mov     [stop_seg], ax
        mov     ax, [pane_cur]
        mov     [stop_off], ax
        mov     byte [stop_on], 1
.d:     call    draw_mem
        jmp     draw_panel
.r:     ret

; ---- F4 / F5 / F6 ----------------------------------------------------------------------
; the program can run again after it ended: a fresh start
ensure_alive:
        cmp     byte [prog_alive], 0
        jne     .r
        call    prog_fresh_screen
        call    regs_fresh
        mov     ax, [st_seg]
        mov     [r_cs], ax
        mov     ax, [st_off]
        mov     [r_ip], ax
        call    regs_keep
        call    draw_all
.r:     ret

; CS:IP = the start (►)
cpu_to_start:
        mov     ax, [st_seg]
        mov     [r_cs], ax
        mov     ax, [st_off]
        mov     [r_ip], ax
        ret

key_step:                               ; F4: do the yellow line, the finger goes on
        cmp     byte [pane_view], 0     ; (as bytes: the lines are not instructions)
        jne     .r
        call    ensure_alive
        mov     ax, [pane_seg]
        mov     [r_cs], ax
        mov     ax, [pane_cur]
        mov     [r_ip], ax
        mov     word [t_count], 1
        mov     byte [undo_kind], 0     ; (what ran cannot be undone)
        call    trace_go
        jmp     draw_panel
.r:     ret

key_run:                                ; F6: from ► to ■ (or the end)
        cmp     byte [prog_from], PF_TKX86
        jne     .p
        jmp     run_os
.p:     mov     byte [undo_kind], 0
        call    ensure_alive
        call    cpu_to_start
        jmp     run_go

; F5: from ►, one step after another, slowly, on the room's screen.
; A key or the red mark stops it.
WALK_TICKS      equ 4                   ; (about 0.2 s a step)
key_walk:
        mov     byte [undo_kind], 0
        call    ensure_alive
        call    cpu_to_start
        call    pane_follow
        mov     byte [wk_on], 1
        call    draw_mem
        call    draw_panel
        mov     cx, WALK_TICKS          ; the first step after a moment too
        jmp     .w
.l:     mov     word [t_count], 1
        call    trace_go
        cmp     byte [prog_alive], 0    ; it ended
        je      .r
        cmp     byte [stop_why], SW_STEP
        jne     .r
        call    at_stop_mark
        je      .r
        mov     cx, WALK_TICKS
.w:     push    cx
        call    tick_now
        mov     [wk_tick], dx
.t:     mov     ah, 1                   ; a key: stop walking
        int     16h
        jnz     .key
        call    tick_now
        cmp     dx, [wk_tick]
        je      .t
        pop     cx
        loop    .w
        jmp     .l
.key:   pop     cx
        xor     ah, ah
        int     16h
.r:     mov     byte [wk_on], 0
        jmp     focus_guide

wk_tick         dw 0
tick_now:                               ; DX = the BIOS tick count (low word)
        push    ax
        push    cx
        xor     ah, ah
        int     1Ah
        pop     cx
        pop     ax
        ret

at_stop_mark:                           ; ZF = 1 if CS:IP is on the red mark
        cmp     byte [stop_on], 0
        je      .no
        mov     ax, [r_cs]
        cmp     ax, [stop_seg]
        jne     .r
        mov     ax, [r_ip]
        cmp     ax, [stop_off]
.r:     ret
.no:    or      sp, sp                  ; (ZF = 0)
        ret

; ---- Memory -----------------------------------------------------------------------
keys_mem:
        cmp     byte [ed_mode], ED_ROW
        jne     .n
        jmp     edit_row_key
.n:     mov     ax, [key]
        cmp     ah, K_UP
        je      .up
        cmp     ah, K_DOWN
        je      .dn
        cmp     ah, K_PGUP
        je      .pu
        cmp     ah, K_PGDN
        je      .pd
        cmp     ah, K_HOME
        je      .home
        cmp     ah, K_END
        je      .end
        cmp     al, ' '
        je      .vt
        cmp     al, 0Dh
        je      .enter
        cmp     ax, 240Ah               ; Ctrl+J (not Ctrl+Enter: the key is J)
        je      .jump
        ret
.jump:  jmp     jump_to
.vt:    jmp     view_toggle
.up:    call    cur_up
        jmp     .dm
.dn:    call    cur_down
        jmp     .dm
.pu:    call    page_up
        jmp     .dm
.pd:    call    page_down
        jmp     .dm
.home:  call    go_home
        jmp     .dm
.end:   call    go_end
.dm:    call    draw_mem
        jmp     draw_panel              ; (F1 / F2 say what they would do here)
.enter: cmp     byte [pane_view], 0
        jne     .eb
        jmp     edit_code_line
.eb:    push    es                      ; bytes: edit the 8 bytes of the line (as HxMode)
        push    ds
        mov     si, [pane_cur]
        mov     ds, [pane_seg]
        push    cs
        pop     es
        mov     di, ed_buf
        mov     cx, 8
        cld
        rep     movsb
        pop     ds
        pop     es
        mov     byte [ed_sel], 0
        mov     byte [ed_mode], ED_ROW
        call    draw_mem
        jmp     focus_guide

; Home: the start of the program (or of the segment). End: its last instruction
go_home:
        xor     ax, ax
        cmp     word [pane_seg], TABLE_SEG
        jne     .s
        mov     ax, [prog_org]
.s:     mov     [pane_top], ax
        mov     [pane_cur], ax
        ret
go_end:
        cmp     word [pane_seg], TABLE_SEG
        jne     .r
        mov     ax, [a_last]
        cmp     ax, [prog_org]
        jbe     go_home
        cmp     byte [pane_view], 0
        je      .c
        dec     ax                      ; bytes: the row of the last byte
        and     al, 0F8h
        jmp     .s
.c:     call    line_prev               ; code: the instruction before the end
.s:     mov     [pane_cur], ax
        mov     cx, MEM_LINES - 4       ; shown near the bottom
.t:     push    cx
        call    line_prev
        pop     cx
        cmp     ax, [prog_org]
        jbe     .tz
        loop    .t
        jmp     .ts
.tz:    mov     ax, [prog_org]
.ts:    mov     [pane_top], ax
        cmp     byte [pane_view], 0     ; as code: the finger on a line that is shown
        jne     .r                      ; (reading back from the end may not land
        call    draw_code_quiet         ;  on the lines read from the top)
        mov     ax, [pane_cur]
        mov     dx, [line_offs]
        xor     bx, bx
.f:     cmp     [line_offs + bx], ax
        ja      .nx
        mov     dx, [line_offs + bx]
.nx:    add     bx, 2
        cmp     bx, MEM_LINES * 2
        jb      .f
        mov     [pane_cur], dx
.r:     ret

; Space / F4: as code <-> as bytes, from the chosen line
view_toggle:
        cmp     byte [ed_mode], ED_NONE
        jne     .x
        cmp     byte [pane_view], 0
        jne     .tocode
        mov     ax, [pane_top]          ; (as code: kept, to come back to the same lines)
        mov     [pv_ctop], ax
        mov     ax, [pane_cur]
        mov     [pv_ccur], ax
        and     al, 0F8h                ; bytes: lines of 8
        mov     [pane_cur], ax
        mov     [pane_top], ax
        mov     byte [pane_view], 1
        jmp     .vd
.tocode:
        mov     byte [pane_view], 0
        mov     ax, [pv_ccur]           ; the instruction chosen before, if still in this line
        mov     bx, ax
        and     bl, 0F8h
        cmp     bx, [pane_cur]
        jne     .vn
        mov     [pane_cur], ax
        mov     ax, [pv_ctop]
        mov     [pane_top], ax
        jmp     .vd
.vn:    mov     ax, [pane_cur]
        mov     [pane_top], ax
.vd:    call    draw_mem
        jmp     focus_guide
.x:     ret

edit_row_key:
        mov     ax, [key]
        cmp     ah, K_LEFT
        je      .l
        cmp     ah, K_RIGHT
        je      .r
        cmp     al, 0Dh
        je      .w
        call    as_hexdigit_k           ; AL = 0..15, CF = 1: not hex
        jc      .x
        mov     bl, [ed_sel]
        xor     bh, bh
        mov     ah, [ed_buf + bx]       ; calculator-style: 00 -> 3 = 03 -> A = 3A
        mov     cl, 4
        shl     ah, cl
        or      ah, al
        mov     [ed_buf + bx], ah
        jmp     draw_mem
.l:     cmp     byte [ed_sel], 0
        je      .x
        dec     byte [ed_sel]
        jmp     draw_mem
.r:     cmp     byte [ed_sel], 7
        jae     .x
        inc     byte [ed_sel]
        jmp     draw_mem
.w:     mov     cx, 8
        call    undo_mem_before
        push    es                      ; write the 8 bytes back
        mov     es, [pane_seg]
        mov     di, [pane_cur]
        mov     si, ed_buf
        mov     cx, 8
        cld
        rep     movsb
        pop     es
        mov     ax, [pane_cur]
        add     ax, 8
        call    grow_prog
        call    undo_mem_after
        mov     byte [ed_mode], ED_NONE
        call    draw_mem
        call    focus_guide
        mov     si, h_enter
        cmp     word [pane_seg], VSEG
        jne     .h
        mov     si, h_enter_vram
.h:     jmp     hint_ok
.x:     ret

; AX = the end of what was just written: on the table, the program grows to it
grow_prog:
        cmp     word [pane_seg], TABLE_SEG
        jne     .r
        cmp     ax, [a_last]
        jbe     .r
        mov     [a_last], ax
.r:     ret

as_hexdigit_k:                          ; [key] AL -> 0..15
        mov     al, [key]
        jmp     as_hexdigit


; Enter on an instruction: write over it, in its own line. After Enter the next
; line comes in the same way (as DEBUG's a); Esc = done. An instruction BALUS
; does not know: the field blinks red until the next key.
edit_code_line:
.start: mov     ax, [pane_seg]
        mov     [dis_seg], ax
        mov     ax, [pane_cur]
        mov     [dis_ptr], ax
        call    dis_one
        mov     [el_old], al
        push    es                      ; its text -> the field, chosen
        push    cs
        pop     es
        mov     si, dis_txt
        mov     di, cmd_buf
        call    lower_copy
        pop     es
        mov     byte [in_selall], 1
        mov     byte [ed_mode], ED_LINE
        call    focus_guide
.d:     call    draw_mem
.k:     call    get_key
        call    bad_off                 ; any key: the red blink stops
        cmp     al, 1Bh
        je      .done
        cmp     al, 0Dh
        je      .write
        cmp     ax, 3D00h               ; F3: look at the program's screen, then go on
        jne     .n
        call    show_prog
        jmp     .d
.n:     cmp     ah, K_LEFT
        je      .unsel
        cmp     ah, K_RIGHT
        je      .unsel
        cmp     al, 8
        je      .bs
        cmp     al, ' '
        jb      .d
        cmp     al, 7Eh
        ja      .d
        cmp     byte [in_selall], 0     ; typing over the chosen text: a new line
        je      .add
        mov     byte [cmd_buf], 0
        mov     byte [in_selall], 0
.add:   mov     si, cmd_buf
        push    ax
        call    strlen
        xor     ah, ah
        mov     bx, ax
        pop     ax
        cmp     bx, FIELD_W - 1
        jae     .d
        mov     [cmd_buf + bx], al
        mov     byte [cmd_buf + bx + 1], 0
        jmp     .d
.unsel: mov     byte [in_selall], 0
        jmp     .d
.bs:    cmp     byte [in_selall], 0
        je      .bs1
        mov     byte [cmd_buf], 0
        mov     byte [in_selall], 0
        jmp     .d
.bs1:   mov     si, cmd_buf
        call    strlen
        or      al, al
        jz      .d
        xor     ah, ah
        mov     bx, ax
        mov     byte [cmd_buf + bx - 1], 0
        jmp     .d
.write: mov     si, cmd_buf             ; an empty line: done
        call    as_skip
        or      al, al
        jz      .done
        mov     si, cmd_buf
        mov     ax, [pane_cur]
        mov     [as_off], ax
        call    as_one
        jnc     .ok
        mov     byte [in_selall], 0
        call    bad_on                  ; not taken: the field blinks red
        jmp     .d
.ok:    mov     cl, [as_len]            ; keep what is there (for F8)
        cmp     cl, [el_old]
        jae     .ul
        mov     cl, [el_old]
.ul:    xor     ch, ch
        call    undo_mem_before
        push    es                      ; write it
        mov     es, [pane_seg]
        mov     di, [pane_cur]
        mov     si, as_buf
        mov     cl, [as_len]
        xor     ch, ch
        cld
        rep     movsb
        mov     al, [el_old]            ; shorter: NOP in the rest
        sub     al, [as_len]
        jbe     .w
        mov     cl, al
        xor     ch, ch
        mov     al, 90h
        rep     stosb
.w:     pop     es
        mov     ax, [pane_cur]          ; the program grows to what was written
        mov     bl, [as_len]
        xor     bh, bh
        add     ax, bx
        call    grow_prog
        call    undo_mem_after
        mov     byte [ed_mode], ED_NONE
        call    draw_code_quiet         ; (line_offs as the frame shows it now)
        call    cur_down                ; the next line
        jmp     .start
.done:  mov     byte [ed_mode], ED_NONE
        mov     byte [in_selall], 0
        call    draw_mem
        jmp     focus_guide

el_old          db 0

; the red blink of a field that was not taken (the BIOS blink bit, on only then)
bad_field       db 0
bad_on:
        mov     byte [bad_field], 1
        push    ax
        push    bx
        mov     ax, 1003h
        mov     bl, 1
        int     10h
        pop     bx
        pop     ax
        ret
bad_off:
        cmp     byte [bad_field], 0
        je      .r
        mov     byte [bad_field], 0
        push    ax
        push    bx
        mov     ax, 1003h
        xor     bl, bl
        int     10h
        pop     bx
        pop     ax
.r:     ret

lower_copy:                             ; SI -> ES:DI, lower case, with the 0
        lodsb
        call    lower
        stosb
        or      al, al
        jnz     lower_copy
        ret

; ---- the lines of the Memory frame -----------------------------------------------------
; the line after AX (as code: the next instruction; as bytes: + 8)
line_next:
        cmp     byte [pane_view], 0
        jne     .b
        push    bx
        mov     bx, [pane_seg]
        mov     [dis_seg], bx
        mov     [dis_ptr], ax
        call    dis_one
        mov     ax, [dis_ptr]
        pop     bx
        ret
.b:     add     ax, 8
        ret

; the line before AX. As code it cannot be known for sure (instructions have
; different lengths): the first start from 12 bytes back that lands on AX.
line_prev:
        cmp     byte [pane_view], 0
        jne     .b
        or      ax, ax
        jz      .r
        mov     [lp_to], ax
        mov     cx, 12
        cmp     ax, cx
        jae     .k
        mov     cx, ax
.k:     mov     ax, [lp_to]
        sub     ax, cx
        mov     [lp_p], ax
.w:     mov     ax, [lp_p]              ; walk from there
        mov     bx, [pane_seg]
        mov     [dis_seg], bx
        mov     [dis_ptr], ax
        push    cx
        call    dis_one
        pop     cx
        mov     ax, [dis_ptr]
        cmp     ax, [lp_to]
        je      .f
        ja      .nx
        cmp     ax, [lp_p]              ; (wrapped)
        jb      .nx
        mov     [lp_p], ax
        jmp     .w
.f:     mov     ax, [lp_p]
        ret
.nx:    loop    .k
        mov     ax, [lp_to]
        dec     ax
.r:     ret
.b:     cmp     ax, 8
        jb      .z
        sub     ax, 8
        ret
.z:     xor     ax, ax
        ret

pv_ctop         dw 0            ; the code view, kept while the bytes are shown
pv_ccur         dw 0
lp_to           dw 0
lp_p            dw 0

cur_down:
        mov     ax, [pane_cur]
        cmp     ax, [line_offs + (MEM_LINES - 1) * 2]
        jne     .n
        mov     ax, [pane_top]          ; the last line: scroll
        call    line_next
        mov     [pane_top], ax
.n:     mov     ax, [pane_cur]
        call    line_next
        mov     [pane_cur], ax
        ret
cur_up:
        mov     ax, [pane_cur]
        cmp     ax, [pane_top]
        jne     .in
        call    line_prev
        mov     [pane_top], ax
        mov     [pane_cur], ax
        ret
.in:    xor     bx, bx                  ; the line above, as shown
.l:     cmp     ax, [line_offs + bx]
        je      .f
        add     bx, 2
        cmp     bx, MEM_LINES * 2
        jb      .l
        mov     [pane_top], ax          ; (not shown: start there)
        ret
.f:     or      bx, bx
        jz      .r
        mov     ax, [line_offs + bx - 2]
        mov     [pane_cur], ax
.r:     ret
page_down:
        mov     ax, [pane_next]
        mov     [pane_top], ax
        mov     [pane_cur], ax
        ret
page_up:
        mov     cx, MEM_LINES
        mov     ax, [pane_top]
.l:     push    cx
        call    line_prev
        pop     cx
        loop    .l
        mov     [pane_top], ax
        mov     [pane_cur], ax
        ret

; after a step: the frame shows CS:IP (as code), the chosen line = CS:IP
pane_follow:
        mov     byte [pane_view], 0
        mov     ax, [r_cs]
        cmp     ax, [pane_seg]
        jne     .set
        call    draw_code_quiet         ; line_offs of the frame as it would be now
        mov     ax, [r_ip]
        xor     bx, bx
.l:     cmp     ax, [line_offs + bx]
        je      .in
        add     bx, 2
        cmp     bx, (MEM_LINES - 2) * 2 ; (in the last 2 lines: start again)
        jb      .l
.set:   mov     ax, [r_cs]
        mov     [pane_seg], ax
        mov     ax, [r_ip]              ; 3 lines before it, if they can be found
        call    line_prev
        call    line_prev
        call    line_prev
        mov     [pane_top], ax
.in:    mov     ax, [r_ip]
        mov     [pane_cur], ax
        ret

; line_offs as the frame would show them (without drawing)
draw_code_quiet:
        mov     ax, [pane_top]
        xor     bx, bx
.l:     mov     [line_offs + bx], ax
        push    bx
        call    line_next
        pop     bx
        add     bx, 2
        cmp     bx, MEM_LINES * 2
        jb      .l
        ret


; ---- Registers: three columns ------------------------------------------------------------
keys_regs:
        cmp     byte [ed_mode], ED_REG
        jne     .n
        jmp     edit_reg_key
.n:     mov     ax, [key]
        mov     bl, [reg_sel]
        xor     bh, bh
        cmp     ah, K_UP
        je      .up
        cmp     ah, K_DOWN
        je      .dn
        cmp     ah, K_LEFT
        je      .lt
        cmp     ah, K_RIGHT
        je      .rt
        cmp     al, ' '
        je      .sp
        cmp     al, 0Dh
        je      .ed
        ret
.up:    mov     al, [reg_up + bx]
        jmp     .s
.dn:    mov     al, [reg_down + bx]
        jmp     .s
.lt:    mov     al, [reg_left + bx]
        jmp     .s
.rt:    mov     al, [reg_right + bx]
.s:     mov     [reg_sel], al
        call    draw_regs
        cmp     byte [rp_on], 0         ; looking where they point: this one too
        je      .p
        call    rp_target
        jc      .p
        call    rp_go
.p:     jmp     draw_panel
.sp:    jmp     rp_space
.ed:    mov     word [ed_val], 0        ; "____": typed from the right
        mov     byte [ed_n], 0
        mov     byte [ed_mode], ED_REG
        call    draw_regs
        jmp     focus_guide

; the places (index = reg_sel):   AX BX CX DX CS DS ES SS SI DI BP SP IP
;   rows                           2  3  4  5  2  3  4  5  1  2  3  4  5
reg_up          db 0, 0, 1, 2, 4, 4, 5, 6, 8, 8, 9,10,11
reg_down        db 1, 2, 3, 3, 5, 6, 7, 7, 9,10,11,12,12
reg_left        db 0, 1, 2, 3, 0, 1, 2, 3, 4, 4, 5, 6, 7
reg_right       db 4, 5, 6, 7, 9,10,11,12, 8, 9,10,11,12

; ---- Space in Registers: see where the register points (Space again: back) ----------
; where each one points: the segment register (offset in r_regs) and the offset
; register (0FFh: none, 0FEh: 0000)
;                    AX    BX    CX    DX    CS    DS    ES    SS    SI    DI    BP    SP    IP
rp_seg_of       db 0FFh, R_DS, 0FFh, 0FFh, R_CS, R_DS, R_ES, R_SS, R_DS, R_ES, R_SS, R_SS, R_CS
rp_off_of       db 0FFh, R_BX, 0FFh, 0FFh, 0FEh, 0FEh, 0FEh, 0FEh, R_SI, R_DI, R_BP, R_SP, R_IP
rp_on           db 0            ; Memory shows where a register points
rp_bseg         dw 0            ; what Memory showed before
rp_btop         dw 0
rp_bcur         dw 0

; DX:AX = where the chosen register points. CF = 1: it does not point anywhere
rp_target:
        mov     bl, [reg_sel]
        xor     bh, bh
        mov     al, [rp_seg_of + bx]
        cmp     al, 0FFh
        je      .no
        mov     cl, [rp_off_of + bx]
        mov     bl, al
        mov     dx, [r_regs + bx]
        xor     ax, ax
        cmp     cl, 0FEh
        je      .ok
        mov     bl, cl
        mov     ax, [r_regs + bx]
.ok:    clc
        ret
.no:    stc
        ret

; Memory to DX:AX (the finger there)
rp_go:
        mov     [pane_seg], dx
        cmp     byte [pane_view], 0
        je      .c
        and     al, 0F8h                ; as bytes: lines of 8
        mov     [pane_top], ax
        mov     [pane_cur], ax
        jmp     .d
.c:     mov     [pane_cur], ax
        call    line_prev               ; a line or two before it, if they can be found
        call    line_prev
        mov     [pane_top], ax
.d:     call    draw_frames             ; (the segment in the title)
        jmp     draw_mem

rp_space:
        cmp     byte [rp_on], 0         ; there already: nothing (Esc = back)
        jne     .r
        call    rp_target
        jc      .r
        push    ax
        mov     ax, [pane_seg]
        mov     [rp_bseg], ax
        mov     ax, [pane_top]
        mov     [rp_btop], ax
        mov     ax, [pane_cur]
        mov     [rp_bcur], ax
        pop     ax
        mov     byte [rp_on], 1
        call    rp_go
        jmp     draw_panel
.r:     ret

rp_back:                                ; Esc: Memory as it was before See target
        mov     byte [rp_on], 0
        mov     ax, [rp_bseg]
        mov     [pane_seg], ax
        mov     ax, [rp_btop]
        mov     [pane_top], ax
        mov     ax, [rp_bcur]
        mov     [pane_cur], ax
        call    draw_frames
        call    draw_mem
        jmp     draw_panel

reg_off_sel:                            ; BX = the offset in r_regs of the chosen one
        mov     bl, [reg_sel]
        xor     bh, bh
        mov     ax, bx
        shl     bx, 1
        shl     bx, 1
        add     bx, ax                  ; x 5
        mov     bl, [reg_tbl + bx + 2]
        xor     bh, bh
        ret

edit_reg_key:                           ; as HxMode's Jump to: 0-F from the right, BS
        mov     ax, [key]
        cmp     al, 0Dh
        je      .set
        cmp     al, 8
        je      .bs
        call    as_hexdigit_k
        jc      .x
        cmp     byte [ed_n], 4
        jae     .x
        inc     byte [ed_n]
        mov     bx, [ed_val]            ; ___5 -> A = __5A
        mov     cl, 4
        shl     bx, cl
        or      bl, al
        mov     [ed_val], bx
        jmp     draw_regs
.bs:    cmp     byte [ed_n], 0
        je      .x
        dec     byte [ed_n]
        mov     cl, 4
        shr     word [ed_val], cl
        jmp     draw_regs
.set:   call    reg_off_sel             ; ("_" = 0)
        mov     ax, [r_regs + bx]
        mov     dx, [ed_val]
        mov     [undo_reg], bx          ; (for F8)
        mov     [undo_vold], ax
        mov     [undo_vnew], dx
        mov     byte [undo_kind], UK_REG
        mov     byte [undo_redo], 0
        mov     [r_regs + bx], dx
        mov     byte [ed_mode], ED_NONE
        call    reg_moved
        jmp     focus_guide
.x:     ret

; a register was set (BX = its offset): CS / IP move the next line to run
reg_moved:
        cmp     bx, R_CS
        je      .f
        cmp     bx, R_IP
        jne     .d
.f:     call    pane_follow
        call    draw_mem
.d:     call    draw_regs
        jmp     draw_stack


; ---- Flags: two columns -----------------------------------------------------------------
keys_flags:
        mov     ax, [key]
        mov     bl, [flag_sel]
        xor     bh, bh
        cmp     ah, K_UP
        je      .up
        cmp     ah, K_DOWN
        je      .dn
        cmp     ah, K_LEFT
        je      .lt
        cmp     ah, K_RIGHT
        je      .rt
        cmp     al, 0Dh
        je      .t
        ret
.up:    mov     al, [flag_up + bx]
        jmp     .s
.dn:    mov     al, [flag_down + bx]
        jmp     .s
.lt:    mov     al, [flag_left + bx]
        jmp     .s
.rt:    mov     al, [flag_right + bx]
.s:     mov     [flag_sel], al
        jmp     draw_flags
.t:     mov     cl, [flag_bits + bx]    ; 0 <-> 1
        mov     ax, 1
        shl     ax, cl
        xor     [r_fl], ax
        mov     [undo_reg], ax          ; (for F8: the same flip again)
        mov     byte [undo_kind], UK_FLAG
        mov     byte [undo_redo], 0
        call    draw_flags
        jmp     draw_panel

;                 ZF SF PF CF OF AF IF DF TF
flag_up         db 0, 0, 1, 2, 3, 5, 5, 6, 7
flag_down       db 1, 2, 3, 4, 4, 6, 7, 8, 8
flag_left       db 0, 1, 2, 3, 4, 0, 1, 2, 3
flag_right      db 5, 6, 7, 8, 8, 5, 6, 7, 8

; ---- Ctrl+J: jump to an address of the table (Memory), as HxMode's Jump to ------------
; "Jump to:  ____" under the Memory title: 0-F come in from the right, BS takes the last,
; Enter jumps ("_" = 0), Esc = Cancel. Only 5000 (the table): no segment to type.
jump_to:
        mov     word [jmp_val], 0
        mov     byte [jmp_n], 0
        mov     byte [ask_on], 1
        call    focus_guide
.d:     call    draw_ask
.k:     call    get_key
        cmp     al, 1Bh
        je      .esc
        cmp     al, 0Dh
        je      .go
        cmp     al, 8
        je      .bs
        call    as_hexdigit
        jc      .k
        cmp     byte [jmp_n], 4
        jae     .k
        inc     byte [jmp_n]
        mov     bx, [jmp_val]
        mov     cl, 4
        shl     bx, cl
        or      bl, al
        mov     [jmp_val], bx
        jmp     .d
.bs:    cmp     byte [jmp_n], 0
        je      .k
        dec     byte [jmp_n]
        mov     cl, 4
        shr     word [jmp_val], cl
        jmp     .d
.go:    mov     word [pane_seg], TABLE_SEG
        mov     ax, [jmp_val]
        cmp     byte [pane_view], 0     ; as bytes: lines of 8
        je      .s
        and     al, 0F8h
.s:     mov     [pane_top], ax
        mov     [pane_cur], ax
        call    .end
        call    draw_frames             ; (the segment in the title)
        jmp     draw_mem
.esc:
.end:   mov     byte [ask_on], 0
        call    draw_ask
        jmp     focus_guide

; ---- F8: Undo / Redo, the last change only -------------------------------------------
; A change = Write to Memory (Edit Code / Edit Bytes), Set Value, Flip. After F4-F6
; nothing can be undone (what ran cannot be taken back): F8 gray.
UK_MEM          equ 1
UK_REG          equ 2
UK_FLAG         equ 3
UNDO_MAX        equ 16
undo_kind       db 0            ; 0: nothing to undo
undo_redo       db 0            ; 1: undone (F8 = Redo)
undo_seg        dw 0
undo_off        dw 0
undo_len        dw 0
undo_old        times UNDO_MAX db 0
undo_new        times UNDO_MAX db 0
undo_alold      dw 0            ; a_last before / after
undo_alnew      dw 0
undo_reg        dw 0            ; the register (offset in r_regs) / the flag (its bit)
undo_vold       dw 0
undo_vnew       dw 0

; CX bytes at pane_seg:pane_cur are about to be written: keep them
undo_mem_before:
        push    ds
        push    es
        mov     byte [undo_kind], 0
        cmp     cx, UNDO_MAX
        jbe     .n
        mov     cx, UNDO_MAX
.n:     mov     [undo_len], cx
        mov     ax, [a_last]
        mov     [undo_alold], ax
        mov     ax, [pane_cur]
        mov     [undo_off], ax
        mov     si, ax
        mov     ax, [pane_seg]
        mov     [undo_seg], ax
        push    cs
        pop     es
        mov     di, undo_old
        mov     ds, ax
        cld
        rep     movsb
        pop     es
        pop     ds
        ret
; they are written: keep the new ones too
undo_mem_after:
        push    ds
        push    es
        mov     ax, [a_last]
        mov     [undo_alnew], ax
        mov     cx, [undo_len]
        mov     si, [undo_off]
        push    cs
        pop     es
        mov     di, undo_new
        mov     ds, [undo_seg]
        cld
        rep     movsb
        pop     es
        pop     ds
        mov     byte [undo_kind], UK_MEM
        mov     byte [undo_redo], 0
        ret

key_undo:
        mov     al, [undo_kind]
        cmp     al, UK_MEM
        je      .mem
        cmp     al, UK_REG
        je      .reg
        cmp     al, UK_FLAG
        je      .flag
        ret
.mem:   mov     si, undo_old
        mov     ax, [undo_alold]
        cmp     byte [undo_redo], 0
        je      .m
        mov     si, undo_new
        mov     ax, [undo_alnew]
.m:     mov     [a_last], ax
        push    es
        mov     es, [undo_seg]
        mov     di, [undo_off]
        mov     cx, [undo_len]
        cld
        rep     movsb
        pop     es
        jmp     .done
.reg:   mov     bx, [undo_reg]
        mov     ax, [undo_vold]
        cmp     byte [undo_redo], 0
        je      .r1
        mov     ax, [undo_vnew]
.r1:    mov     [r_regs + bx], ax
        call    reg_moved
        jmp     .done
.flag:  mov     ax, [undo_reg]
        xor     [r_fl], ax
.done:  xor     byte [undo_redo], 1
        call    draw_mem
        call    draw_regs
        call    draw_flags
        call    draw_stack
        jmp     draw_panel

; ---- Esc in Memory: Exit BALUS? -----------------------------------------------------
; As on the disk: "Exit BALUS (Y/N)?". Changed: "Not saved. Save (Y/N)?"
; Y = save first (a drawer: the list; the OS: its place), N = exit as it is, Esc = stay.
exit_ask:
        call    is_changed
        jne     .ch
        mov     si, q_exit
        call    yes_no
        jc      .r
        jmp     go_tkx86
.ch:    mov     si, q_notsaved
        call    ask_key
        cmp     al, 'n'
        je      .go
        cmp     al, 'y'
        jne     .r
        cmp     byte [prog_from], PF_TKX86
        jne     .dr
        call    save_tkx86
        jmp     .s
.dr:    call    op_save
.s:     jc      .r
.go:    jmp     go_tkx86
.r:     ret

; ZF = 1 if the table is as on the disk (as it was read or saved)
is_changed:
        cmp     byte [prog_from], PF_TKX86
        jne     .t
        call    tkx_sum
        cmp     ax, [tkx_disk_sum]
        ret
.t:     call    tbl_sum
        cmp     ax, [tbl_disk_sum]
        ret

; AX = the sum of the table as a program can be saved (5000:0000 - FDFF)
tbl_sum:
        push    ds
        push    cx
        push    si
        push    dx
        mov     ax, TABLE_SEG
        mov     ds, ax
        xor     si, si
        xor     dx, dx
        mov     cx, 65024 / 2
        cld
.l:     lodsw
        add     dx, ax
        rol     dx, 1
        loop    .l
        mov     ax, dx
        pop     dx
        pop     si
        pop     cx
        pop     ds
        ret
tbl_keep_sum:                           ; the table now = as on the disk
        call    tbl_sum
        mov     [tbl_disk_sum], ax
        ret
tbl_disk_sum    dw 0

; ---- F9: the table -> a drawer (or TKx86 itself -> the disk). CF = 1: not written ---
op_save:
        cmp     byte [hd_drv], 0FFh
        je      .nodisk
        cmp     byte [prog_from], PF_TKX86
        jne     .dr
        mov     si, q_tkx
        call    yes_no
        jc      .r
        jmp     save_tkx86              ; (CF = 1: not written)
.dr:    mov     al, 1
        call    drawer_popup
        pushf
        push    ax
        call    draw_all
        pop     ax
        popf
        jc      .r
        mov     [sv_no], al
        push    es
        push    cs
        pop     es
        mov     si, dp_name
        mov     di, sv_name
        mov     cx, 13
        cld
        rep     movsb
        pop     es
        mov     word [sv_size], 0
        mov     al, [sv_no]
        call    read_label
        jc      .derr
        cmp     byte [lb_kind], 0
        je      .w
        push    es                      ; not empty: its name stays, and ask first
        push    cs
        pop     es
        mov     si, lb_name
        mov     di, sv_name
        mov     cx, 12
        cld
        rep     movsb
        mov     byte [di], 0
        mov     al, [sv_no]             ; "Overwrite Drawer 03? (Y/N)"
        aam
        add     ax, '00'
        mov     [q_over_no], ah
        mov     [q_over_no + 1], al
        pop     es
        mov     si, q_over
        call    yes_no
        jc      .r
        mov     al, [sv_no]             ; (read the label again for save_drawer)
        call    read_label
        jc      .derr
.w:     jmp     save_drawer             ; (CF = 1: not written)
.derr:  mov     si, e_disk
        jmp     .e
.nodisk:
        mov     si, e_disk
.e:     call    hint_err
.r:     stc
        ret

; TKx86 itself (the table at 5000:0100) -> the disk, LBA 1 ..  CF = 1: failed
save_tkx86:
        mov     word [hd_bseg], TABLE_SEG
        mov     word [hd_boff], 0100h
        mov     ax, 1
        mov     cx, SNAP_SECS
.l:     call    hd_write
        jc      .derr
        inc     ax
        add     word [hd_boff], 512
        loop    .l
        call    tkx_sum                 ; what the disk holds now
        mov     [tkx_disk_sum], ax
        mov     si, h_tkx_saved
        call    notice
        clc
        ret
.derr:  mov     si, e_disk
        call    hint_err
        stc
        ret

; ---- F6 with TKx86 itself on the table: Run OS -----------------------------------------
; The table -> TKx86's place (1000), and into it. BALUS is gone after this.
; Changed and not saved: "OS not saved. Save (Y/N)?"  Y = write it first,
; N = run it as it is (the disk stays), Esc = stay in BALUS.
run_os:
        call    tkx_sum
        cmp     ax, [tkx_disk_sum]
        je      .go
        mov     si, q_os
        call    ask_key
        cmp     al, 'n'
        je      .go
        cmp     al, 'y'
        jne     .r
        call    save_tkx86
        jc      .r
.go:    push    ds                      ; the table -> TKx86's place
        push    es
        mov     ax, TABLE_SEG
        mov     ds, ax
        mov     ax, TKX_SEG
        mov     es, ax
        mov     si, 0100h
        mov     di, si
        mov     cx, SNAP_SECS * 256
        cld
        rep     movsw
        pop     es
        pop     ds
        jmp     jump_tkx86
.r:     ret

; AX = the sum of the words of TKx86 on the table (5000:0100 ..)
tkx_sum:
        push    ds
        push    cx
        push    si
        push    dx
        mov     ax, TABLE_SEG
        mov     ds, ax
        mov     si, 0100h
        xor     dx, dx
        mov     cx, SNAP_SECS * 256
        cld
.l:     lodsw
        add     dx, ax
        rol     dx, 1
        loop    .l
        mov     ax, dx
        pop     dx
        pop     si
        pop     cx
        pop     ds
        ret
tkx_disk_sum    dw 0

; "SSSS:OOOO" of AX:BX -> cmd_buf
seg_off_buf:
        push    es
        push    cs
        pop     es
        mov     di, cmd_buf
        call    hex4_to
        mov     al, ':'
        stosb
        mov     ax, bx
        call    hex4_to
        mov     byte [di], 0
        pop     es
        ret

