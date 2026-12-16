;=====================================================================
;  text.inc - BALUS: the words on the screen (English)
;  messages, the explanations of an instruction (kept for later)
;=====================================================================

; ---- messages -----------------------------------------------------------------
e_unknown       db "Unknown command (? = the list)", 0
e_dead          db "The program has ended", 0
e_hdd_off       db "HDD:OFF (press x)", 0
e_disk          db "Disk error", 0
e_notp          db "Not a P or I program", 0
e_toobig        db "Too big (65,024 bytes at most)", 0
e_noname        db "Name? (s 13 MyProg)", 0
e_notempty      db "That drawer is not empty (only the one it came from)", 0
e_nothing       db "Nothing to save: write something first", 0

as_err_tbl      dw 0, ae1, ae2, ae3, ae4, ae5, ae6, ae7, ae8
ae1     db "Unknown instruction", 0
ae2     db "Check the operands", 0
ae3     db "Too far for a short jump (-128..+127)", 0
ae4     db "Size? Add BYTE or WORD   (mov byte [bx],1)", 0
ae5     db "Not on the 8086", 0
ae6     db "Number too big", 0
ae7     db "Sizes do not match   (AL is a byte, AX a word)", 0
ae8     db "Bad memory address: [BX] [BP] [SI] [DI] and +/- a number", 0

h_tkx86         db "TKx86 itself, from the disk. Change it, Ctrl+T: try it, Ctrl+S: write it", 0
h_empty         db "An empty table. Enter: write an instruction on the line", 0
h_loaded        db "On the table. F10: one step   F6: walk   F9: run", 0
h_dump          db "d: the bytes and their letters", 0
h_m_vram        db "B800 = the screen: 2 bytes a cell (the char, its colour)", 0
h_m_tkx         db "1000 = TKx86 itself (its code from 1000:0100)", 0
h_m_table       db "5000 = the table: the program you look into", 0
h_m_balus       db "2000 = BALUS itself (changing it may break BALUS)", 0
h_m_disk        db "4000:0000 = where Ctrl+R reads the disk sectors", 0
h_m_ivt         db "0000 = the interrupt table: 4 bytes (IP, CS) each", 0
h_m_bios        db "0040 = the BIOS data (screen mode at 0049, keys from 001E)", 0
h_enter         db "Written", 0
h_enter_vram    db "Written on the program's screen: F3 to see it", 0
h_unasm         db "u: the bytes read as instructions", 0
h_reg           db "r ax 1234 sets AX. Flags: r zf 1", 0
h_reg_done      db "Set", 0
h_asm           db "Type an instruction (mov ax,b800). Empty line = done", 0
h_asm_done      db "Done. u to read it, t to do it", 0
h_ended         db "The program ended (INT 20h). The green mark is back at the start", 0
h_break         db "Stopped by Ctrl+Break", 0
h_int3          db "INT3 in the program: stopped there (F10 / F9 go on)", 0
h_gfx           db "Graphics mode: BALUS shows text-mode programs only", 0
h_saved         db "Saved to Drawer "
h_saved_no      db "00", 0
h_loaded_sec    db "Read to 4000:0000", 0
h_written_sec   db "Written to the disk", 0
h_hdd_on        db "HDD:ON  s and w may write the TKx86 disk now", 0
h_hdd_off       db "HDD:OFF  nothing can be written to the disk", 0
h_in_val        db "Port 0000 = 00", 0
h_out_done      db "Written to the port", 0


; ---- the guide line: where the focus is, what each command does -----------------
h_esc           db "Esc again: back to TKx86      (any other key: stay)", 0
h_f_code        db "Up/Down: choose  Enter: write over it  F7: start here  F8: stop here  Tab", 0
h_f_bytes       db "Up/Down: choose  Enter: change the 8 bytes  F7: start  F8: stop  Space: code", 0
h_f_regs        db "Arrows: choose a register   Enter: type a new value   Tab: the flags", 0
h_f_flags       db "Arrows: choose a flag   Enter: 0 <-> 1   Tab: the memory", 0
h_ed_row        db "Left/Right: choose  0-F: type (00 -> 3 = 03)  Enter: write  Esc: cancel", 0
h_ed_reg        db "0-F: type the value (0000 -> 5 = 0005)   Enter: set   Esc: cancel", 0
h_ed_code       db "Type an instruction (numbers are hex). Unknown ones are not taken", 0
h_ed_same       db "Written. The next line: type, or Esc", 0
h_ed_nop        db "0 bytes left over: NOP (90) put there. Next line, or Esc", 0
h_ed_over       db "Written: it was longer, the next instruction is changed too", 0
h_start         db "The start: F10 = one step from here, F9 = run from here", 0
h_stop_on       db "The stop mark: F9 runs up to here", 0
h_stop_off      db "The stop mark is off", 0
h_at_stop       db "Stopped at the red mark", 0
h_walk          db "Walking: one step at a time.  Any key: stop", 0
h_ask           db "Enter: OK   Esc: cancel", 0
h_yn            db "Y: yes   any other key: no", 0
h_cancel        db "Not done", 0
h_jumped        db "Jumped", 0
h_tried         db "The TKx86 you tried is on the table. Ctrl+S: write it to the disk", 0
h_tkx_saved     db "TKx86 saved", 0
q_os            db "OS not saved", 0, "Save (Y/N)?", 0          ; (two lines)
q_notsaved      db "Not saved", 0, "Save (Y/N)?", 0
q_exit          db "Exit BALUS (Y/N)?", 0
e_addr          db "Address?  5000:0000  B800:0000  or just 0100 (in this segment)", 0
e_try           db "Try is for TKx86 itself: Ctrl+L, TKx86 itself", 0
q_over          db "Overwrite Drawer "
q_over_no       db "00 (Y/N)?", 0
q_wsec          db "Write sector "
q_wsec_no       db "0000 and on to the disk? (Y/N)", 0
q_tkx           db "Overwrite TKx86 (Y/N)?", 0
s_ask_jump      db "Jump to:  ", 0
s_ask_read      db "Read sector, how many:", 0
s_ask_write     db "Write sector, how many:", 0
s_ask_port      db "Port (and a value to write):", 0
h_flag_done     db "Changed: the next jump may go the other way", 0

; ---- explain: what the instruction of the last step did ----------------------------
; st_txt = it (as u shows it), st_before = the registers before, r_regs = after.
; The hint: "MOV ES,AX : put AX (B800) into ES -> ES=B800 (the screen)"
explain:
        push    es
        push    cs
        pop     es
        cld
        mov     di, ex_buf
        mov     si, st_txt
        call    ex_copy
        mov     si, s_ex_sep
        call    ex_copy
        mov     [ex_di], di
        ; split: prefixes, the mnemonic, operand 1, operand 2
        mov     si, st_txt
        mov     byte [ex_rep], 0
.pf:    call    ex_word                 ; -> ex_w
        call    ex_is_pfx
        jne     .mn
        cmp     byte [ex_w], 'R'        ; REP / REPE / REPNE
        jne     .pf
        mov     byte [ex_rep], 1
        jmp     .pf
.mn:    mov     di, ex_op1
        call    ex_operand
        mov     di, ex_op2
        call    ex_operand
        mov     di, [ex_di]
        cmp     byte [ex_rep], 0
        je      .t
        mov     si, s_ex_rep
        call    ex_copy
.t:     mov     bx, ex_tbl              ; the template of the mnemonic
.tl:    mov     si, [bx]
        or      si, si
        jz      .none
        push    di
        mov     di, ex_w
        call    str_eq
        pop     di
        je      .tf
        add     bx, 4
        jmp     .tl
.none:  mov     si, s_ex_none
        jmp     .tmpl
.tf:    mov     si, [bx + 2]
        cmp     si, x_int
        jne     .tmpl
        call    ex_int                  ; INT: the service it calls
.tmpl:  call    ex_expand
        call    ex_result
        mov     byte [di], 0
        pop     es
        mov     si, ex_buf
        jmp     hint_ok

ex_di           dw 0
ex_rep          db 0
ex_w            times 10 db 0
ex_op1          times 32 db 0
ex_op2          times 32 db 0
ex_buf          times 128 db 0
s_ex_sep        db " : ", 0
s_ex_rep        db "repeat CX times: ", 0
s_ex_none       db "not an 8086 instruction: the CPU may do anything", 0
ex_pfx_tbl      dw s_ex_es, s_ex_cs, s_ex_ss, s_ex_ds, s_lock_w, s_rep_w, s_repe_w, s_repne_w, 0
s_ex_es         db "ES:", 0
s_ex_cs         db "CS:", 0
s_ex_ss         db "SS:", 0
s_ex_ds         db "DS:", 0

ex_is_pfx:                              ; ZF = 1 if ex_w is a prefix
        push    si
        push    di
        mov     bx, ex_pfx_tbl
.l:     mov     si, [bx]
        or      si, si
        jz      .no
        mov     di, ex_w
        call    str_eq
        je      .r
        add     bx, 2
        jmp     .l
.no:    or      bx, bx                  ; ZF = 0
.r:     pop     di
        pop     si
        ret

ex_copy:                                ; SI -> DI (without the 0), not past ex_buf + 118
        lodsb
        or      al, al
        jz      .r
        cmp     di, ex_buf + 118
        jae     ex_copy
        stosb
        jmp     ex_copy
.r:     ret

ex_word:                                ; the next word at SI (up to a space) -> ex_w
        push    di
        mov     di, ex_w
        mov     cx, 9
.s:     cmp     byte [si], ' '
        jne     .l
        inc     si
        jmp     .s
.l:     mov     al, [si]
        or      al, al
        jz      .e
        cmp     al, ' '
        je      .e
        inc     si
        jcxz    .l
        stosb
        dec     cx
        jmp     .l
.e:     mov     byte [di], 0
        pop     di
        ret

ex_operand:                             ; SI -> DI, up to "," or the end
        cmp     byte [si], ' '
        jne     .l
        inc     si
        jmp     ex_operand
.l:     mov     al, [si]
        or      al, al
        jz      .e
        inc     si
        cmp     al, ','
        je      .e
        stosb
        jmp     .l
.e:     mov     byte [di], 0
        ret

; the template at SI -> DI. %1 / %2 = an operand, %3 / %4 = the same with the value
; it had before (if it is a register): "AX (B800)"
ex_expand:
        lodsb
        or      al, al
        jz      .r
        cmp     al, '%'
        jne     .p
        lodsb
        push    si
        mov     si, ex_op1
        cmp     al, '1'
        je      .o
        cmp     al, '3'
        je      .o
        mov     si, ex_op2
.o:     push    ax
        push    si
        call    ex_copy
        pop     si
        pop     ax
        cmp     al, '3'
        jb      .n
        call    ex_regval
.n:     pop     si
        jmp     ex_expand
.p:     cmp     di, ex_buf + 118
        jae     ex_expand
        stosb
        jmp     ex_expand
.r:     ret

; SI = an operand: a register? then " (its value before)" at DI
ex_regval:
        mov     bx, st_before
        call    ex_reg_of
        jc      .r
        push    ax
        mov     ax, ' ' | ('(' << 8)
        stosw
        pop     ax
        call    ex_val
        mov     al, ')'
        stosb
.r:     ret

ex_val:                                 ; AX, CL = 1 byte / 2 word -> hex at DI
        cmp     cl, 1
        je      .b
        jmp     hex4_to
.b:     jmp     hex4_to.b

; SI = a register name (2 letters, nothing after), BX = st_before / r_regs
; -> AX = its value, CL = 1 byte / 2 word. CF = 1: not a register
ex_reg_of:
        cmp     byte [si + 2], 0
        jne     .no
        cmp     byte [si + 1], 0
        je      .no
        mov     dx, [si]
        push    di
        mov     di, reg_tbl             ; 16 bits (and the segments, IP)
.w:     mov     ax, [di]
        or      al, al
        jz      .b8
        cmp     ax, dx
        je      .wf
        add     di, 5
        jmp     .w
.wf:    mov     al, [di + 2]
        xor     ah, ah
        mov     di, ax
        mov     ax, [bx + di]
        mov     cl, 2
        pop     di
        clc
        ret
.b8:    mov     di, r8_names            ; 8 bits: AL CL DL BL AH CH DH BH
        xor     cx, cx
.bl:    cmp     dx, [di]
        je      .bf
        add     di, 2
        inc     cx
        cmp     cx, 8
        jb      .bl
        pop     di
.no:    stc
        ret
.bf:    mov     di, cx
        and     di, 3
        mov     al, [ex_r8_off + di]
        xor     ah, ah
        mov     di, ax
        mov     ax, [bx + di]
        cmp     cl, 4
        jb      .lo
        mov     al, ah
.lo:    xor     ah, ah
        mov     cl, 1
        pop     di
        clc
        ret
ex_r8_off       db R_AX, R_CX, R_DX, R_BX

; the result after the step
ex_result:
        mov     ax, [ex_w]
        cmp     al, 'J'
        jne     .lp
        cmp     word [ex_w + 1], 'MP'   ; JMP: it always goes
        je      .r
        jmp     .cond
.lp:    cmp     word [ex_w], 'LO'       ; LOOP / LOOPE / LOOPNE (not LODSB)
        jne     .cmp
        cmp     word [ex_w + 2], 'OP'
        jne     .cmp
.cond:  mov     ax, [st_before + R_IP]  ; jumped?
        mov     bl, [st_len]
        xor     bh, bh
        add     ax, bx
        mov     si, s_ex_nojump
        cmp     ax, [r_ip]
        je      .cp
        mov     si, s_ex_jump
.cp:    jmp     ex_copy
.cmp:   mov     si, ex_w                ; CMP / TEST / CMPSx / SCASx: the flags
        mov     si, ex_flag_tbl
.fl:    lodsw
        or      ax, ax
        jz      .mul
        push    si
        mov     si, ax
        push    di
        mov     di, ex_w
        call    str_eq
        pop     di
        pop     si
        jne     .fl
        mov     si, s_ex_arrow
        call    ex_copy
        mov     si, s_ex_zf
        mov     dx, 0040h
        call    .flag
        mov     si, s_ex_cf
        mov     dx, 0001h
        call    .flag
        mov     si, s_ex_sf
        mov     dx, 0080h
        call    .flag
        ret
.flag:  call    ex_copy
        mov     al, '0'
        test    [r_fl], dx
        jz      .f0
        inc     al
.f0:    stosb
        ret
.mul:   mov     si, ex_ax_tbl           ; MUL DIV ..: AX and DX
.ml:    lodsw
        or      ax, ax
        jz      .reg
        push    si
        mov     si, ax
        push    di
        mov     di, ex_w
        call    str_eq
        pop     di
        pop     si
        jne     .ml
        mov     si, s_ex_axdx
        call    ex_copy
        mov     ax, [r_ax]
        call    hex4_to
        mov     si, s_ex_dx
        call    ex_copy
        mov     ax, [r_dx]
        jmp     hex4_to
.reg:   mov     si, ex_noreg_tbl        ; these change no register worth telling
.nl:    lodsw
        or      ax, ax
        jz      .op1
        push    si
        mov     si, ax
        push    di
        mov     di, ex_w
        call    str_eq
        pop     di
        pop     si
        jne     .nl
        ret
.op1:   mov     si, ex_op1              ; the first operand is a register: its new value
        mov     bx, r_regs
        push    di
        call    ex_reg_of
        pop     di
        jc      .r
        push    ax
        push    cx
        mov     si, s_ex_arrow
        call    ex_copy
        mov     si, ex_op1
        call    ex_copy
        mov     al, '='
        stosb
        pop     cx
        pop     ax
        push    ax
        call    ex_val
        pop     ax
        cmp     ax, VSEG                ; a segment on the screen
        jne     .r
        cmp     byte [ex_op1 + 1], 'S'
        jne     .r
        mov     si, s_ex_screen
        call    ex_copy
.r:     ret

s_ex_jump       db " -> jumped", 0
s_ex_nojump     db " -> did not jump", 0
s_ex_arrow      db " -> ", 0
s_ex_zf         db "ZF=", 0
s_ex_cf         db " CF=", 0
s_ex_sf         db " SF=", 0
s_ex_axdx       db " -> AX=", 0
s_ex_dx         db " DX=", 0
s_ex_screen     db " (the screen)", 0
ex_flag_tbl     dw m_cmp, m_test, m_cmpsb, m_cmpsw, m_scasb, m_scasw, 0
ex_ax_tbl       dw m_mul, m_imul, m_div, m_idiv, m_cwd, 0
ex_noreg_tbl    dw m_out, m_push, m_call, m_ret, m_retf, m_iret, m_int, m_jmp, m_xchg, 0

; INT n: the name of the service n
ex_int:
        push    di
        mov     si, ex_op1
        call    as_number               ; (SI: the number text)
        pop     di
        jc      .g
        mov     si, ex_int_tbl
.l:     cmp     byte [si], 0FFh
        je      .g
        cmp     al, [si]
        je      .f
        add     si, 3
        jmp     .l
.f:     mov     si, [si + 1]
        ret
.g:     mov     si, x_int
        ret

ex_int_tbl:
        db 10h
        dw x_i10
        db 16h
        dw x_i16
        db 13h
        dw x_i13
        db 1Ah
        dw x_i1a
        db 20h
        dw x_i20
        db 21h
        dw x_i21
        db 19h
        dw x_i19
        db 12h
        dw x_i12
        db 11h
        dw x_i11
        db 15h
        dw x_i15
        db 05h
        dw x_i05
        db 03h
        dw x_i03
        db 0FFh

x_int   db "call interrupt %1 (its address is in the table at 0000:4 x %1)", 0
x_i10   db "the BIOS screen service (AH = what to do: 0E = write a char)", 0
x_i16   db "the BIOS keyboard service (AH=00: wait for a key -> AX)", 0
x_i13   db "the BIOS disk service (AH = 02 read, 03 write)", 0
x_i1a   db "the BIOS clock (AH=00: ticks since midnight -> CX:DX)", 0
x_i20   db "end of the program: back to BALUS", 0
x_i21   db "DOS -- but there is no DOS under TKx86!", 0
x_i19   db "start the PC again (reads the boot disk)", 0
x_i12   db "the memory size in KB -> AX", 0
x_i11   db "the list of the equipment -> AX", 0
x_i15   db "the BIOS system services", 0
x_i05   db "print the screen (to a printer)", 0
x_i03   db "a breakpoint", 0

; the templates: %1 %2 = operand 1 / 2, %3 %4 = with the value before
ex_tbl:
        dw m_mov, x_mov
        dw m_add, x_add
        dw m_adc, x_adc
        dw m_sub, x_sub
        dw m_sbb, x_sbb
        dw m_and, x_and
        dw m_or, x_or
        dw m_xor, x_xor
        dw m_cmp, x_cmp
        dw m_test, x_test
        dw s_inc, x_inc
        dw s_dec, x_dec
        dw m_neg, x_neg
        dw m_not, x_not
        dw m_mul, x_mul
        dw m_imul, x_imul
        dw m_div, x_div
        dw m_idiv, x_idiv
        dw m_push, x_push
        dw m_pop, x_pop
        dw m_xchg, x_xchg
        dw m_lea, x_lea
        dw m_les, x_les
        dw m_lds, x_lds
        dw m_jmp, x_jmp
        dw m_jz, x_jz
        dw m_jnz, x_jnz
        dw m_jc, x_jc
        dw m_jnc, x_jnc
        dw m_ja, x_ja
        dw m_jna, x_jna
        dw m_js, x_js
        dw m_jns, x_jns
        dw m_jo, x_jo
        dw m_jno, x_jno
        dw m_jpe, x_jpe
        dw m_jpo, x_jpo
        dw m_jl, x_jl
        dw m_jnl, x_jnl
        dw m_jng, x_jng
        dw m_jg, x_jg
        dw m_loop, x_loop
        dw m_loope, x_loope
        dw m_loopne, x_loopne
        dw m_jcxz, x_jcxz
        dw m_call, x_call
        dw m_ret, x_ret
        dw m_retf, x_retf
        dw m_iret, x_iret
        dw m_int, x_int
        dw m_int3, x_int3
        dw m_into, x_into
        dw m_shl, x_shl
        dw m_shr, x_shr
        dw m_sar, x_sar
        dw m_rol, x_rol
        dw m_ror, x_ror
        dw m_rcl, x_rcl
        dw m_rcr, x_rcr
        dw m_clc, x_clc
        dw m_stc, x_stc
        dw m_cmc, x_cmc
        dw m_cli, x_cli
        dw m_sti, x_sti
        dw m_cld, x_cld
        dw m_std, x_std
        dw m_nop, x_nop
        dw m_hlt, x_hlt
        dw m_wait, x_wait
        dw m_in, x_in
        dw m_out, x_out
        dw m_movsb, x_movsb
        dw m_movsw, x_movsw
        dw m_stosb, x_stosb
        dw m_stosw, x_stosw
        dw m_lodsb, x_lodsb
        dw m_lodsw, x_lodsw
        dw m_cmpsb, x_cmpsb
        dw m_cmpsw, x_cmpsw
        dw m_scasb, x_scasb
        dw m_scasw, x_scasw
        dw m_cbw, x_cbw
        dw m_cwd, x_cwd
        dw m_pushf, x_pushf
        dw m_popf, x_popf
        dw m_sahf, x_sahf
        dw m_lahf, x_lahf
        dw m_xlatb, x_xlatb
        dw m_daa, x_bcd
        dw m_das, x_bcd
        dw m_aaa, x_bcd
        dw m_aas, x_bcd
        dw m_aam, x_bcd
        dw m_aad, x_bcd
        dw 0

x_mov   db "put %4 into %1", 0
x_add   db "%1 = %3 + %4", 0
x_adc   db "%1 = %3 + %4 + CF", 0
x_sub   db "%1 = %3 - %4", 0
x_sbb   db "%1 = %3 - %4 - CF", 0
x_and   db "%1 = %3 AND %4 (bits on in both)", 0
x_or    db "%1 = %3 OR %4 (bits on in either)", 0
x_xor   db "%1 = %3 XOR %4 (bits that differ)", 0
x_cmp   db "compare %3 with %4 (only the flags change)", 0
x_test  db "%3 AND %4, only the flags change", 0
x_inc   db "%1 = %3 + 1", 0
x_dec   db "%1 = %3 - 1", 0
x_neg   db "%1 = 0 - %3", 0
x_not   db "every bit of %3 flipped", 0
x_mul   db "AX (DX:AX) = AL (AX) x %3", 0
x_imul  db "AX (DX:AX) = AL (AX) x %3, with the sign", 0
x_div   db "AX (DX:AX) / %3: the answer in AL (AX), the rest in AH (DX)", 0
x_idiv  db "AX (DX:AX) / %3 with the sign: AL (AX), rest AH (DX)", 0
x_push  db "put %3 on the stack (SP - 2)", 0
x_pop   db "take the top of the stack into %1 (SP + 2)", 0
x_xchg  db "swap %3 and %4", 0
x_lea   db "put the address of %2 (not what is there) into %1", 0
x_les   db "load %1 and ES from the 4 bytes at %2", 0
x_lds   db "load %1 and DS from the 4 bytes at %2", 0
x_jmp   db "go to %1", 0
x_jz    db "go to %1 if ZF=1 (zero, equal)", 0
x_jnz   db "go to %1 if ZF=0 (not zero, not equal)", 0
x_jc    db "go to %1 if CF=1 (carry, below)", 0
x_jnc   db "go to %1 if CF=0 (no carry, not below)", 0
x_ja    db "go to %1 if above (CF=0 and ZF=0)", 0
x_jna   db "go to %1 if not above (CF=1 or ZF=1)", 0
x_js    db "go to %1 if SF=1 (minus)", 0
x_jns   db "go to %1 if SF=0 (plus)", 0
x_jo    db "go to %1 if OF=1 (overflow)", 0
x_jno   db "go to %1 if OF=0", 0
x_jpe   db "go to %1 if PF=1 (even bits)", 0
x_jpo   db "go to %1 if PF=0 (odd bits)", 0
x_jl    db "go to %1 if less (SF and OF differ)", 0
x_jnl   db "go to %1 if not less", 0
x_jng   db "go to %1 if not greater", 0
x_jg    db "go to %1 if greater", 0
x_loop  db "CX = CX - 1, go to %1 if CX is not 0", 0
x_loope db "CX = CX - 1, go to %1 if CX is not 0 and ZF=1", 0
x_loopne db "CX = CX - 1, go to %1 if CX is not 0 and ZF=0", 0
x_jcxz  db "go to %1 if CX = 0", 0
x_call  db "remember the way back (on the stack), go to %1", 0
x_ret   db "go back to the address on the stack", 0
x_retf  db "go back (segment too) to the address on the stack", 0
x_iret  db "come back from an interrupt (IP, CS, flags from the stack)", 0
x_int3  db "a breakpoint (INT 3)", 0
x_into  db "INT 4 if OF=1", 0
x_shl   db "shift the bits of %3 left by %2 (x 2 each)", 0
x_shr   db "shift the bits of %3 right by %2 (/ 2 each)", 0
x_sar   db "shift %3 right by %2, the sign kept", 0
x_rol   db "rotate the bits of %3 left by %2", 0
x_ror   db "rotate the bits of %3 right by %2", 0
x_rcl   db "rotate %3 left by %2 through CF", 0
x_rcr   db "rotate %3 right by %2 through CF", 0
x_clc   db "CF = 0", 0
x_stc   db "CF = 1", 0
x_cmc   db "CF flipped", 0
x_cli   db "IF = 0: no hardware interrupts (keys, the timer) for now", 0
x_sti   db "IF = 1: hardware interrupts again", 0
x_cld   db "DF = 0: string instructions go up (SI, DI + 1)", 0
x_std   db "DF = 1: string instructions go down (SI, DI - 1)", 0
x_nop   db "nothing (one byte: 90)", 0
x_hlt   db "wait for the next hardware interrupt", 0
x_wait  db "wait for the number chip (FPU)", 0
x_in    db "read port %4 into %1", 0
x_out   db "write %4 to port %3", 0
x_movsb db "copy a byte [DS:SI] -> [ES:DI], SI and DI move on", 0
x_movsw db "copy a word [DS:SI] -> [ES:DI], SI and DI move on", 0
x_stosb db "put AL at [ES:DI], DI moves on", 0
x_stosw db "put AX at [ES:DI], DI moves on", 0
x_lodsb db "AL = the byte at [DS:SI], SI moves on", 0
x_lodsw db "AX = the word at [DS:SI], SI moves on", 0
x_cmpsb db "compare the bytes at [DS:SI] and [ES:DI]", 0
x_cmpsw db "compare the words at [DS:SI] and [ES:DI]", 0
x_scasb db "compare AL with the byte at [ES:DI]", 0
x_scasw db "compare AX with the word at [ES:DI]", 0
x_cbw   db "AL -> AX, the sign kept", 0
x_cwd   db "AX -> DX:AX, the sign kept", 0
x_pushf db "put the flags on the stack", 0
x_popf  db "take the flags from the stack", 0
x_sahf  db "the flags = AH (SF ZF AF PF CF)", 0
x_lahf  db "AH = the flags (SF ZF AF PF CF)", 0
x_xlatb db "AL = the byte at [BX + AL] (a table)", 0
x_bcd   db "adjust AL for decimal numbers (BCD)", 0
