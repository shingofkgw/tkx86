;=====================================================================
;  BALUS ver.1 - the anatomy room of TKx86 (a P program)
;
;  Look into the machine, change it, run it, and see what happens:
;  DEBUG on the real PC, with hints. It may break things; that is the
;  point. If TKx86 stops working, switch off and on (or install again).
;
;  Memory: TKx86 loads BALUS to 5000:0000. BALUS moves itself to
;  2000:0000 at once, so 5000 is free for the program on the table.
;    1000  TKx86            2000  BALUS          3000  (free)
;    4000  fonts, colours, tables, the stack of BALUS
;    5000  the table (the program you look into)
;  Build : nasm -f bin -i src/ src/balus.asm -o tkx86p.bin
;  CPU 8086 only. The screen text is English.
;=====================================================================
cpu 8086
org 0

BALUS_SEG       equ 2000h

; ---- start: move to 2000:0000 and go on there ------------------------------
start:
        cli
        cld
        mov     ax, cs                  ; (5000)
        mov     ds, ax
        mov     ax, BALUS_SEG
        mov     es, ax
        xor     si, si
        xor     di, di
        mov     cx, (code_end - start + 1) / 2
        rep     movsw
        mov     ax, WSEG                ; BALUS's own stack
        mov     ss, ax
        mov     sp, W_STACK
        sti
        mov     ax, BALUS_SEG
        push    ax
        mov     ax, moved
        push    ax
        retf
moved:
        mov     ax, cs
        mov     ds, ax
        mov     es, ax
        mov     di, bss_start           ; .bss = 0
        mov     cx, bss_end - bss_start
        xor     al, al
        rep     stosb
        call    ivt_save0               ; TKx86's interrupt table (as TKx86 set it for a P)
        call    find_hdd                ; the TKx86 disk (before anything is changed)
        mov     byte [hdd_on], 1        ; (no switch: every write asks Y/N)
        call    dac_init
        call    shadow_reset            ; the program's screen: as after mode 03h
        mov     ax, 40h                 ; (TKx86 has just set mode 03h for us)
        push    ds
        mov     ds, ax
        mov     si, 49h
        push    cs
        pop     es
        mov     di, prog_bda
        mov     cx, 30
        rep     movsb
        pop     ds
        call    screen_to_balus
        mov     byte [prog_from], PF_UNSET  ; (nothing chosen yet: the head is empty)
        mov     word [pane_seg], TABLE_SEG
        mov     word [st_seg], TABLE_SEG
        call    regs_fresh
        call    focus_guide
        call    draw_all
        call    start_menu
        jmp     main_loop

PF_NONE         equ 0FFh        ; prog_from: nothing from a drawer
PF_TKX86        equ 0FEh        ;            TKx86 itself (5000:0100 = 1000:0100)
PF_UNSET        equ 0FDh        ;            nothing chosen yet (the start pop-up)

; the registers as TKx86 gives them to a P program
regs_fresh:
        push    es
        push    cs
        pop     es
        mov     di, r_regs
        xor     ax, ax
        mov     cx, 8
        cld
        rep     stosw
        mov     ax, TABLE_SEG
        mov     cx, 4
        rep     stosw                   ; DS ES SS CS
        xor     ax, ax
        stosw                           ; IP
        mov     ax, 0202h
        stosw                           ; flags
        pop     es
        call    regs_keep
        mov     byte [prog_alive], 1
        ret
regs_keep:                              ; the values now = "before" (nothing yellow)
        push    es
        push    cs
        pop     es
        mov     si, r_regs
        mov     di, p_regs
        mov     cx, 14
        cld
        rep     movsw
        pop     es
        ret

; ---- the first pop-up: what goes on the table ----------------------------------------
start_menu:
        mov     byte [sm_sel], 0
        call    draw_all                ; (nothing chosen yet: the frames only)
.d:     call    sm_draw
.k:     xor     ah, ah
        int     16h
        cmp     ah, 48h
        je      .up
        cmp     ah, 50h
        je      .dn
        cmp     al, 0Dh
        je      .go
        cmp     al, 1Bh
        je      .esc
        jmp     .k
.up:    cmp     byte [sm_sel], 0
        je      .k
        dec     byte [sm_sel]
        jmp     .d
.dn:    cmp     byte [sm_sel], SM_N - 1
        jae     .k
        inc     byte [sm_sel]
        jmp     .d
.esc:   jmp     go_tkx86
.go:    mov     al, [sm_sel]
        or      al, al
        jnz     .t2
        call    draw_all                ; Program in Drawer
        xor     al, al
        call    drawer_popup
        jc      start_menu
        call    load_drawer
        jc      start_menu
        jmp     .done
.t2:    cmp     al, 1
        jne     .t3
        call    load_tkx86              ; OS (TKx86), from the disk
        jc      start_menu
        jmp     .done
.t3:    call    table_clear             ; New Program
.done:  mov     byte [focus], FO_MEM
        call    draw_all
        ret

sm_sel          db 0
SM_N            equ 3
SM_TOP          equ 8
SM_LEFT         equ 25
SM_RIGHT        equ 54
sm_draw:
        push    es
        mov     ax, VSEG
        mov     es, ax
        mov     dx, ((SM_TOP + SM_N + 3) << 8) | SM_TOP  ; a blank line above and below
        mov     bx, (SM_RIGHT << 8) | SM_LEFT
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
        mov     ax, ((SM_LEFT + 2) << 8) | SM_TOP
        mov     si, s_sm_title
        mov     bl, A_FRAME
        call    title
        xor     cx, cx
        mov     si, s_sm_items
.l:     mov     al, cl
        add     al, SM_TOP + 2
        mov     ah, SM_LEFT + 2
        call    at_rc
        mov     ax, (A_TEXT << 8) | ' '
        mov     dh, A_TEXT
        cmp     cl, [sm_sel]
        jne     .n
        mov     ax, (A_BLUE << 8) | '>'
        mov     dh, A_YEL
.n:     stosw
        mov     ax, (A_TEXT << 8) | ' '
        stosw
        mov     ah, dh
        call    put_s
        inc     cx
        cmp     cx, SM_N
        jb      .l
        pop     es
        ret

s_sm_title      db "Select Target", 0
s_sm_items      db "Program in Drawer", 0
                db "OS (TKx86)", 0
                db "New Program", 0

; TKx86 itself: the disk (LBA 1 ..) -> 5000:0100, as at 1000:0100
load_tkx86:
        cmp     byte [hd_drv], 0FFh
        je      .nodisk
        call    table_clear
        mov     word [hd_bseg], TABLE_SEG
        mov     word [hd_boff], 0100h
        mov     ax, 1
        mov     cx, SNAP_SECS
.l:     call    hd_read
        jc      .derr
        inc     ax
        add     word [hd_boff], 512
        loop    .l
        call    tkx_on_table
        call    tkx_sum                 ; as on the disk: Run OS needs not ask
        mov     [tkx_disk_sum], ax
        clc
        ret
.nodisk:
        mov     si, e_disk
        call    hint_err
        stc
        ret
.derr:  call    table_clear
        mov     si, e_disk
        call    hint_err
        stc
        ret

tkx_on_table:                           ; the table holds TKx86 itself (from 0100)
        mov     byte [prog_from], PF_TKX86
        mov     word [prog_org], 0100h
        mov     word [a_last], 0100h + SNAP_SECS * 512
        mov     word [prog_size], SNAP_SECS * 512
        mov     word [st_off], 0100h
        mov     word [r_ip], 0100h
        call    regs_keep
        mov     word [pane_top], 0100h
        mov     word [pane_cur], 0100h
        ret

; the table empty: 5000:0000 - FFFF = 00, registers as for a new P
table_clear:
        push    es
        mov     ax, TABLE_SEG
        mov     es, ax
        xor     di, di
        mov     cx, 8000h
        xor     ax, ax
        cld
        rep     stosw
        pop     es
        mov     byte [prog_from], PF_NONE
        mov     byte [prog_kind], 1     ; a new program is a P
        mov     byte [undo_kind], 0
        mov     word [prog_size], 0
        mov     word [a_last], 0
        mov     word [prog_org], 0
        mov     word [st_seg], TABLE_SEG
        mov     word [st_off], 0
        mov     byte [stop_on], 0
        call    prog_fresh_screen
        call    regs_fresh
        mov     word [pane_seg], TABLE_SEG
        mov     word [pane_top], 0
        mov     word [pane_cur], 0
        mov     byte [pane_view], 0
        jmp     tbl_keep_sum            ; (as on the disk: nothing to save yet)

; a new program: its screen as TKx86 gives it (mode 03h, page 0), its table fresh
prog_fresh_screen:
        mov     ax, 0003h               ; (the room is drawn again after this)
        int     10h
        call    shadow_reset
        call    ivtp_fresh
        mov     al, [bal_pic]
        mov     [prog_pic], al
        call    screen_to_balus
        ret

; drawer AL -> the table (a P or an I program). CF = 1: could not (the hint says why)
load_drawer:
        mov     [ld_no], al
        call    read_label
        jc      .err
        cmp     byte [lb_kind], 1
        je      .p
        cmp     byte [lb_kind], 3
        jne     .notp
.p:
        cmp     word [lb_size + 2], 0
        jne     .big
        cmp     word [lb_size], 65024
        ja      .big
        call    table_clear
        mov     ax, [lb_size]
        mov     [prog_size], ax
        mov     [a_last], ax
        mov     cx, ax                  ; sectors
        add     cx, 511
        mov     cl, ch
        shr     cl, 1
        xor     ch, ch
        mov     al, [ld_no]
        call    hd_dlba
        mov     word [hd_bseg], TABLE_SEG
        mov     word [hd_boff], 0
        jcxz    .ok
.rl:    call    hd_read
        jc      .err
        inc     ax
        add     word [hd_boff], 512
        loop    .rl
.ok:    mov     al, [ld_no]
        mov     [prog_from], al
        mov     al, [lb_kind]
        mov     [prog_kind], al
        call    tbl_keep_sum
        mov     si, lb_name
        mov     di, prog_name
        mov     cx, 13
        push    es
        push    cs
        pop     es
        cld
        rep     movsb
        pop     es
        clc
        ret
.notp:  mov     si, e_notp
        jmp     .e
.big:   mov     si, e_toobig
        jmp     .e
.err:   mov     si, e_disk
.e:     call    hint_err
        stc
        ret

ld_no           db 0

CMD_MAX         equ 70
cmd_buf         times CMD_MAX + 2 db 0      ; what is typed (an instruction, an address)

strlen:                                 ; SI -> AL = length
        push    si
        xor     al, al
.l:     cmp     byte [si], 0
        je      .r
        inc     si
        inc     al
        jmp     .l
.r:     pop     si
        ret

lower:
        cmp     al, 'A'
        jb      .r
        cmp     al, 'Z'
        ja      .r
        add     al, 20h
.r:     ret

; ---- reading the arguments -------------------------------------------------------
; an address: "seg:off" or "off" (the segment as last used). SI moves.
; Out: CF = 0: DX = seg, AX = off. CF = 1: none / wrong (ZF = 1: none)
get_addr:
        call    as_skip
        or      al, al
        jz      .none
        call    get_regval              ; "ds:si" too
        jnc     .h1
        call    as_number
        jc      .bad
.h1:    push    ax
        call    as_skip
        cmp     al, ':'
        pop     ax
        jne     .off
        inc     si
        push    ax                      ; (the segment: as_number uses DX)
        call    as_skip
        call    get_regval
        jnc     .h2
        call    as_number
        jnc     .h2
        pop     dx
        jmp     .bad
.h2:    pop     dx
        clc
        ret
.off:   mov     dx, [pane_seg]           ; (the segment of the Memory frame)
        clc
        ret
.none:  xor     al, al                  ; ZF = 1
        stc
        ret
.bad:   or      al, 1                   ; ZF = 0
        stc
        ret

; a register name at SI -> AX = its value (SI moves). CF = 1: not a register
get_regval:
        push    si
        call    as_getword
        jz      .no
        call    reg_index
        jc      .no
        mov     bx, ax
        mov     ax, [r_regs + bx]
        pop     bx                      ; (drop the start)
        clc
        ret
.no:    pop     si
        stc
        ret

; as_word = a register name? AX = its offset in r_regs. CF = 1: no
reg_index:                              ; (keeps SI)
        push    si
        mov     si, reg_tbl
.l:     mov     ax, [si]
        or      al, al
        jz      .no
        cmp     ax, [as_word]
        jne     .n
        cmp     byte [as_word + 2], 0
        jne     .n
        mov     al, [si + 2]
        xor     ah, ah
        pop     si
        clc
        ret
.n:     add     si, 5
        jmp     .l
.no:    pop     si
        stc
        ret

; a number (hex) -> AX. CF = 1: none / wrong
get_num:
        call    as_skip
        or      al, al
        jz      .none
        jmp     as_number
.none:  stc
        ret

; nothing more on the line? CF = 1 if there is
end_of_line:
        call    as_skip
        or      al, al
        jz      .ok
        stc
        ret
.ok:    clc
        ret

hex4_to:                                ; AX -> 4 hex chars at ES:DI
        push    ax
        mov     al, ah
        call    .b
        pop     ax
.b:     push    ax
        mov     cl, 4
        shr     al, cl
        call    .d
        pop     ax
        and     al, 0Fh
.d:     add     al, '0'
        cmp     al, '9'
        jbe     .p
        add     al, 7
.p:     stosb
        ret

; ---- one instruction (F4): t_count steps, then the room shows where it is ----------
trace_go:
        cmp     byte [prog_alive], 0
        je      .dead
        call    regs_keep
.l:     call    step_one                ; CF = 1: it stopped (ended, broke)
        jc      .shown
        dec     word [t_count]
        jnz     .l
        jmp     after_stop
.shown: ret
.dead:  mov     si, e_dead
        jmp     hint_err

t_count         dw 1

; one step. INT n / INT3 / INTO are run through in one go (a breakpoint after)
step_one:
        ; what is the instruction? (for the explanation, and INT)
        mov     ax, [r_cs]
        mov     [dis_seg], ax
        mov     ax, [r_ip]
        mov     [dis_ptr], ax
        call    dis_one
        mov     [st_len], al
        mov     al, [dis_kind]
        mov     [st_kind], al
        push    es                      ; the text, kept for explain
        push    cs
        pop     es
        mov     si, dis_txt
        mov     di, st_txt
        mov     cx, 48
        cld
        rep     movsb
        pop     es
        mov     si, r_regs              ; the registers before, for explain
        mov     di, st_before
        push    es
        push    cs
        pop     es
        mov     cx, 14
        rep     movsw
        pop     es
        cmp     byte [st_kind], DK_INT
        jne     .tf
        ; INT: a breakpoint on the next instruction, run without TF
        mov     ax, [r_cs]
        mov     [bp_seg], ax
        mov     ax, [r_ip]
        mov     bl, [st_len]
        xor     bh, bh
        add     ax, bx
        mov     [bp_off], ax
        push    ds
        mov     ds, [bp_seg]
        mov     bx, ax
        mov     al, [bx]
        mov     byte [bx], 0CCh
        pop     ds
        mov     [bp_byte], al
        mov     byte [bp_on], 1
        mov     al, 1
        jmp     .go
.tf:    xor     al, al
.go:    call    prog_go
        cmp     byte [stop_why], SW_STOPKEY ; (F7 during one step: the step is done)
        jne     .pf
        mov     byte [stop_why], SW_STEP
.pf:
        ; PUSHF with TF on pushed a TF: take it away
        cmp     byte [stop_why], SW_STEP
        jne     .chk
        mov     si, st_txt
        mov     di, s_pushf_w
        call    str_eq
        jne     .chk
        push    ds
        mov     bx, [r_sp]
        mov     ds, [r_ss]
        and     word [bx], 0FEFFh
        pop     ds
.chk:   mov     al, [stop_why]
        cmp     al, SW_STEP
        je      .ok
        call    stopped                 ; ended / broke / INT3: tell and show
        stc
        ret
.ok:    clc
        ret

st_len          db 0
st_kind         db 0
st_txt          times 48 db 0
st_before       times 14 dw 0
s_pushf_w       db "PUSHF", 0

str_eq:                                 ; SI, DI: ZF = 1 if the same text
        push    si
        push    di
.l:     mov     al, [si]
        cmp     al, [di]
        jne     .r
        inc     si
        inc     di
        or      al, al
        jnz     .l
.r:     pop     di
        pop     si
        ret

; the program stopped by itself (INT 20h, Ctrl+Break, its own INT3)
stopped:
        mov     al, [stop_why]
        cmp     al, SW_INT3
        je      .i3
        call    cleanup_after
        mov     byte [prog_alive], 0
        mov     ax, [st_seg]            ; the green mark goes back to the start
        mov     [r_cs], ax
        mov     ax, [st_off]
        mov     [r_ip], ax
        call    screen_to_balus
        call    pane_follow
        call    draw_all
        mov     si, h_ended
        cmp     byte [stop_why], SW_END
        je      .m
        mov     si, h_break
.m:     jmp     hint_ok
.i3:    call    after_stop
        mov     si, h_int3
        jmp     hint_ok

; after a step / a breakpoint: the room again (if the program changed the screen),
; the frame follows CS:IP
after_stop:
        cmp     byte [vid_dirty], 0
        jne     .scr
        cmp     byte [on_prog], 0
        je      .nd
.scr:   call    screen_to_balus
        call    draw_all
.nd:    call    pane_follow
        call    draw_mem
        call    draw_regs
        call    draw_flags
        call    draw_stack
        cmp     byte [prog_gfx], 0
        je      .r
        mov     si, h_gfx
        call    hint_err
.r:     ret

; ---- F6: run from CS:IP (the start) to the red mark, or to the end ------------------
run_go:
        cmp     byte [prog_alive], 0
        je      .dead
        call    regs_keep
        cmp     byte [stop_on], 0       ; the red mark: a breakpoint there
        je      .run
        call    at_stop_mark            ; (on it now: one step off it first)
        jne     .bp
        call    step_one
        jnc     .bp
        ret
.bp:    mov     ax, [stop_seg]
        mov     [bp_seg], ax
        mov     ax, [stop_off]
        mov     [bp_off], ax
        push    ds
        mov     ds, [bp_seg]
        mov     bx, ax
        mov     al, [bx]
        mov     byte [bx], 0CCh
        pop     ds
        mov     [bp_byte], al
        mov     byte [bp_on], 1
.run:   call    screen_to_prog          ; the program runs on its own screen
        mov     al, 1
        call    prog_go
        cmp     byte [stop_why], SW_STOPKEY
        jne     .nk
        mov     ax, [r_cs]              ; F7 in the program's own code: stopped there
        cmp     ax, [st_seg]
        je      .mark
        mov     byte [stop_why], SW_BREAK ; (elsewhere, in the BIOS ...: as Ctrl+Break)
.nk:    cmp     byte [stop_why], SW_STEP
        je      .mark
        cmp     byte [stop_why], SW_INT3
        je      .i3
        jmp     stopped
.mark:  call    screen_to_balus         ; stopped at the red mark (or by F7)
        call    draw_all
        jmp     after_stop
.i3:    call    screen_to_balus
        call    draw_all
        jmp     stopped
.dead:  mov     si, e_dead
        jmp     hint_err

; ---- F1: the program's screen until a key ----------------------------------------------
show_prog:
        cmp     byte [prog_gfx], 0
        jne     .g
        call    screen_to_prog
        xor     ah, ah
        int     16h
        call    screen_to_balus
        call    draw_all
        ret
.g:     mov     si, h_gfx
        jmp     hint_err

sv_no           db 0
sv_name         times 13 db 0
sv_size         dw 0

; write the table to drawer [sv_no]. The label of it is in W_SEC (read_label).
; CF = 1: not written
save_drawer:
        mov     ax, [sv_size]           ; the size: as asked / as it came / up to a_last
        or      ax, ax
        jnz     .sz
        mov     ax, [prog_size]
        mov     bl, [sv_no]
        cmp     bl, [prog_from]
        je      .sz0
        xor     ax, ax
.sz0:   cmp     ax, [a_last]
        jae     .sz
        mov     ax, [a_last]
.sz:    or      ax, ax
        jz      .zero
        add     ax, 7                   ; in 8-byte rows (as TKx86)
        jc      .big
        and     al, 0F8h
        cmp     ax, 65024
        ja      .big
        mov     [sv_size], ax
        ; the label: a new one, or the old one with the new size
        cmp     byte [lb_kind], 0
        jne     .old
        push    es
        mov     ax, WSEG
        mov     es, ax
        mov     di, W_SEC
        mov     cx, 512
        xor     al, al
        cld
        rep     stosb
        mov     di, W_SEC
        mov     si, sv_name
        mov     cx, 12
.n:     lodsb
        or      al, al
        jz      .np
        stosb
        loop    .n
        jmp     .nd
.np:    mov     al, ' '
        rep     stosb
.nd:    mov     al, [prog_kind]         ; P or I, as it came
        stosb
        mov     ax, [sv_size]
        stosw
        xor     ax, ax
        stosw
        mov     si, s_note              ; 4 lines of 30
        mov     cx, 120
        rep     movsb
        pop     es
        jmp     .wr
.old:   push    es
        mov     ax, WSEG
        mov     es, ax
        mov     ax, [sv_size]
        mov     [es:W_SEC + 13], ax
        mov     word [es:W_SEC + 15], 0
        mov     al, [prog_kind]
        mov     [es:W_SEC + 12], al
        pop     es
.wr:    ; the data first, then the label
        mov     al, [sv_no]
        call    hd_dlba
        mov     word [hd_bseg], TABLE_SEG
        mov     word [hd_boff], 0
        mov     cx, [sv_size]
        add     cx, 511
        mov     cl, ch
        shr     cl, 1
        xor     ch, ch
.wl:    call    hd_write
        jc      .derr
        inc     ax
        add     word [hd_boff], 512
        loop    .wl
        mov     al, [sv_no]
        call    hd_dlba
        add     ax, 255
        call    hd_sec_buf
        call    hd_write
        jc      .derr
        mov     al, [sv_no]             ; from now on, the table comes from there
        cmp     al, [prog_from]
        je      .same
        mov     [prog_from], al
        push    es                      ; (a new drawer: its name)
        push    cs
        pop     es
        mov     si, sv_name
        mov     di, prog_name
        mov     cx, 13
        cld
        rep     movsb
        pop     es
.same:  mov     ax, [sv_size]
        mov     [prog_size], ax
        call    draw_head
        mov     al, [sv_no]             ; "Saved to Drawer 13."
        aam
        add     ax, '00'
        mov     [h_saved_no], ah
        mov     [h_saved_no + 1], al
        call    tbl_keep_sum            ; as on the disk now
        mov     si, h_saved
        call    notice
        clc
        ret
.zero:  mov     si, e_nothing
        jmp     .e
.big:   mov     si, e_toobig
        jmp     .e
.derr:  mov     si, e_disk
.e:     call    hint_err
        stc
        ret

s_note          db "Made with BALUS               "
                times 90 db ' '

; ---- into TKx86 as it is at 1000 now (Run OS, after the copy) -----------------------
jump_tkx86:
        call    cleanup_after           ; the PC as after a program, the table of TKx86
        push    ds
        push    es
        cli
        mov     ax, WSEG
        mov     ds, ax
        xor     di, di
        mov     es, di
        mov     si, W_IVT0
        mov     cx, 512
        cld
        rep     movsw
        pop     es
        pop     ds
        mov     al, [bal_pic]
        out     21h, al
        mov     dl, [hd_drv]            ; as the boot sector leaves it
        mov     ax, TKX_SEG
        mov     ds, ax
        mov     es, ax
        mov     ss, ax
        mov     sp, 0FFFEh
        sti
        jmp     TKX_SEG:0100h

; ---- Esc: back to TKx86 --------------------------------------------------------------
go_tkx86:
        call    cleanup_after
        cli
        push    ds                      ; TKx86's interrupt table
        mov     ax, WSEG
        mov     ds, ax
        xor     di, di
        mov     es, di
        mov     si, W_IVT0
        mov     cx, 512
        cld
        rep     movsw
        pop     ds
        mov     al, [bal_pic]
        out     21h, al
        sti
        int     20h                     ; TKx86 checks itself and takes over

%include "text.inc"
%include "screen.inc"
%include "ui.inc"
%include "run.inc"
%include "drawer.inc"
%include "disasm.inc"
%include "asm.inc"

code_end:

; ---- data that starts as 0 (cleared at the start) --------------------------------
section .bss
bss_start:
hdd_on          resb 1          ; 1: BALUS may write the disk (it asks Y/N each time)
prog_org        resw 1          ; where the program starts on the table (0, TKx86: 0100)
st_seg          resw 1          ; the start (F7): where the green mark goes back to
st_off          resw 1
stop_on         resb 1          ; the red mark (F8)
stop_seg        resw 1
stop_off        resw 1
prog_from       resb 1          ; the drawer the table came from (0FFh = none)
prog_size       resw 1
prog_kind       resb 1          ; 1 = P, 3 = I (Internal): kept when saved
prog_name       resb 13
a_last          resw 1          ; the end of what a / e wrote on the table
pane_seg        resw 1          ; the Memory frame: its segment,
pane_top        resw 1          ;   the first line,
pane_cur        resw 1          ;   the line chosen,
pane_view       resb 1          ;   0 = as code, 1 = as bytes
bss_end:
