;=====================================================================
;  asm.inc - BALUS: the assembler (one line -> machine code)
;
;  In : SI = the line (0 at the end), [as_off] = the address it goes to
;  Out: CF = 0: as_buf / [as_len] = the bytes
;       CF = 1: AL = the error (AE_...)
;  One instruction a line, no labels. 8086 only. Numbers are hex (as
;  BALUS shows them): 41, B800, 0x41, 41h, +05, -02, 'A' all work.
;  The bytes are the ones NASM makes (the same short forms), except
;  that a JMP to a near place is made short (EB) as DEBUG does;
;  JMP NEAR keeps E9.
;  Needs the mnemonic strings and r8/r16/sreg names of disasm.inc.
;  DS = ES = BALUS. Keeps BP.
;=====================================================================

AE_UNKNOWN      equ 1           ; Unknown instruction
AE_OPERAND      equ 2           ; Check the operands
AE_FAR          equ 3           ; Too far for a short jump
AE_SIZE         equ 4           ; Size? (BYTE or WORD)
AE_8086         equ 5           ; Not on the 8086
AE_BIG          equ 6           ; Number too big
AE_MIX          equ 7           ; Sizes do not match
AE_MEM          equ 8           ; Bad memory address

; operand types
OT_NONE         equ 0
OT_R8           equ 1
OT_R16          equ 2
OT_SREG         equ 3
OT_IMM          equ 4
OT_MEM          equ 5
OT_FAR          equ 6           ; seg:off

; one operand (OP1 / OP2 = as_op1 / as_op2, BX points to one)
O_TYPE          equ 0
O_REG           equ 1
O_VAL           equ 2           ; immediate / displacement / far offset
O_SIZE          equ 4           ; 0, 1 = BYTE, 2 = WORD, 3 = FAR (keyword)
O_MOD           equ 5
O_RM            equ 6
O_SEG           equ 7           ; far segment (word)
O_JMP           equ 9           ; 1 = SHORT, 2 = NEAR
O_LEN           equ 10

; classes of mnemonics
C_NONE          equ 0           ; data = the opcode
C_ALU           equ 1           ; data = 0..7
C_TEST          equ 2
C_XCHG          equ 3
C_MOV           equ 4
C_EA            equ 5           ; LEA LES LDS: data = opcode
C_INCDEC        equ 6           ; data = 0 / 1
C_PUSH          equ 7
C_POP           equ 8
C_SHIFT         equ 9           ; data = 0..7
C_GRP3          equ 10          ; data = 2..7
C_RET           equ 11          ; data = C3 / CB
C_INT           equ 12
C_AAM           equ 13          ; data = D4 / D5
C_JCC           equ 14          ; data = opcode (70-7F, E0-E3)
C_JMP           equ 15
C_CALL          equ 16
C_IN            equ 17
C_OUT           equ 18
C_DB            equ 19
C_DW            equ 20

as_off          dw 0
as_len          db 0
as_buf          times 40 db 0
as_sovr         db 0            ; segment override + 1
as_lock         db 0
as_rep          db 0
as_class        db 0
as_data         db 0
as_nops         db 0            ; how many operands
as_word         times 10 db 0   ; the last word read (upper case)
as_op1          times O_LEN db 0
as_op2          times O_LEN db 0

%macro MN 3                     ; name, class, data
        dw      %1
        db      %2, %3
%endmacro

; ---------------------------------------------------------------------
as_one:
        push    bp
        xor     ax, ax
        mov     [as_len], al
        mov     [as_sovr], al
        mov     [as_lock], al
        mov     [as_rep], al
        mov     [as_nops], al
        mov     di, as_op1
        mov     cx, O_LEN * 2
        cld
        rep     stosb
.pfx:   call    as_skip
        or      al, al
        jz      .unk
        push    si
        call    as_getword
        jz      .unk0                   ; not a word
        call    as_skip
        cmp     al, ':'                 ; "ES:" in front
        jne     .nseg
        call    as_sregword
        jc      .nseg
        inc     si
        inc     al
        mov     [as_sovr], al
        pop     ax
        jmp     .pfx
.nseg:  mov     bx, s_lock_w
        call    as_is
        jne     .nlock
        mov     byte [as_lock], 0F0h
        pop     ax
        jmp     .pfx
.nlock: mov     bx, as_rep_tbl          ; REP REPE REPZ REPNE REPNZ
.rl:    mov     dx, [bx]
        or      dx, dx
        jz      .mn
        push    bx
        mov     bx, dx
        call    as_is
        pop     bx
        je      .isrep
        add     bx, 3
        jmp     .rl
.isrep: mov     al, [bx + 2]
        mov     [as_rep], al
        pop     ax
        jmp     .pfx
.mn:    pop     ax                      ; (the start of the mnemonic: not needed)
        mov     bx, as_mtab             ; look up the mnemonic
.ml:    mov     dx, [bx]
        or      dx, dx
        jz      .unk
        push    bx
        mov     bx, dx
        call    as_is
        pop     bx
        je      .found
        add     bx, 4
        jmp     .ml
.unk0:  pop     si
.unk:   mov     al, AE_UNKNOWN
        jmp     as_err
.found: mov     al, [bx + 2]
        mov     [as_class], al
        mov     al, [bx + 3]
        mov     [as_data], al
        cmp     byte [as_class], C_DB   ; DB / DW: a list
        je      as_c_db
        cmp     byte [as_class], C_DW
        je      as_c_db
        mov     bx, as_op1              ; the operands
        call    as_operand
        jc      as_err
        cmp     byte [bx + O_TYPE], OT_NONE
        je      .ops
        inc     byte [as_nops]
        call    as_skip
        cmp     al, ','
        jne     .ops
        inc     si
        mov     bx, as_op2
        call    as_operand
        jc      as_err
        cmp     byte [bx + O_TYPE], OT_NONE
        je      as_bad_op
        inc     byte [as_nops]
.ops:   call    as_skip
        or      al, al
        jnz     as_bad_op               ; something left over
        call    as_prefixes
        mov     bl, [as_class]
        xor     bh, bh
        shl     bx, 1
        jmp     [as_class_jmp + bx]

as_class_jmp:
        dw      as_c_none, as_c_alu, as_c_test, as_c_xchg, as_c_mov, as_c_ea
        dw      as_c_incdec, as_c_push, as_c_pop, as_c_shift, as_c_grp3
        dw      as_c_ret, as_c_int, as_c_aam, as_c_jcc, as_c_jmp, as_c_call
        dw      as_c_in, as_c_out, as_c_db, as_c_db

as_bad_op:
        mov     al, AE_OPERAND
as_err:
        stc
        pop     bp
        ret
as_ok:
        clc
        pop     bp
        ret

; the prefixes go out first: LOCK / REP, then the segment
as_prefixes:
        mov     al, [as_lock]
        or      al, al
        jz      .r
        call    as_emit
.r:     mov     al, [as_rep]
        or      al, al
        jz      .s
        call    as_emit
.s:     mov     al, [as_sovr]
        or      al, al
        jz      .n
        dec     al
        mov     cl, 3
        shl     al, cl
        add     al, 26h
        call    as_emit
.n:     ret

; ---- classes ----------------------------------------------------------------
as_c_none:
        cmp     byte [as_nops], 0
        jne     as_bad_op
        mov     al, [as_data]
        call    as_emit
        jmp     as_ok

as_c_alu:
        cmp     byte [as_nops], 2
        jne     as_bad_op
        mov     bx, as_op2
        cmp     byte [bx + O_TYPE], OT_IMM
        je      .imm
        call    as_rm_reg               ; AL = direction (0 = E,G / 2 = G,E), AH = w, BX, DI
        jc      as_err
        mov     dl, [as_data]
        mov     cl, 3
        shl     dl, cl
        or      al, dl
        call    as_emit_dir             ; opcode + w, ModR/M
        jmp     as_ok
.imm:   mov     bx, as_op1
        call    as_size_e               ; AL = 1 / 2 (E must be r8 r16 mem)
        jc      as_err
        cmp     al, 2
        je      .w
        mov     ax, [as_op2 + O_VAL]
        call    as_fit_byte
        jc      as_err
        cmp     byte [bx + O_TYPE], OT_R8
        jne     .b80
        cmp     byte [bx + O_REG], 0    ; AL: the short form
        jne     .b80
        mov     al, [as_data]
        mov     cl, 3
        shl     al, cl
        add     al, 4
        call    as_emit
        mov     al, [as_op2 + O_VAL]
        call    as_emit
        jmp     as_ok
.b80:   mov     al, 80h
        call    as_emit
        mov     al, [as_data]
        call    as_modrm
        mov     al, [as_op2 + O_VAL]
        call    as_emit
        jmp     as_ok
.w:     mov     ax, [as_op2 + O_VAL]
        call    as_is_sbyte
        jne     .w16
        mov     al, 83h                 ; a sign-extended byte (as NASM)
        call    as_emit
        mov     al, [as_data]
        call    as_modrm
        mov     al, [as_op2 + O_VAL]
        call    as_emit
        jmp     as_ok
.w16:   cmp     byte [bx + O_TYPE], OT_R16
        jne     .w81
        cmp     byte [bx + O_REG], 0    ; AX: the short form
        jne     .w81
        mov     al, [as_data]
        mov     cl, 3
        shl     al, cl
        add     al, 5
        call    as_emit
        jmp     .iw
.w81:   mov     al, 81h
        call    as_emit
        mov     al, [as_data]
        call    as_modrm
.iw:    mov     ax, [as_op2 + O_VAL]
        call    as_emitw
        jmp     as_ok

as_c_test:
        cmp     byte [as_nops], 2
        jne     as_bad_op
        cmp     byte [as_op2 + O_TYPE], OT_IMM
        je      .imm
        call    as_rm_reg
        jc      as_err
        and     al, 0                   ; TEST has only 84 / 85 (either order)
        add     al, 84h
        call    as_emit_dir
        jmp     as_ok
.imm:   mov     bx, as_op1
        call    as_size_e
        jc      as_err
        mov     dl, al                  ; 1 / 2
        mov     al, [bx + O_TYPE]
        cmp     al, OT_MEM
        je      .f6
        cmp     byte [bx + O_REG], 0    ; AL / AX
        jne     .f6
        mov     al, 0A8h
        cmp     dl, 2
        jne     .a
        inc     al
.a:     call    as_emit
        jmp     .val
.f6:    mov     al, 0F6h
        cmp     dl, 2
        jne     .b
        inc     al
.b:     call    as_emit
        xor     al, al
        push    dx
        call    as_modrm
        pop     dx
.val:   mov     ax, [as_op2 + O_VAL]
        cmp     dl, 2
        je      .vw
        call    as_fit_byte
        jc      as_err
        call    as_emit
        jmp     as_ok
.vw:    call    as_emitw
        jmp     as_ok

as_c_xchg:
        cmp     byte [as_nops], 2
        jne     as_bad_op
        mov     al, [as_op1 + O_TYPE]
        mov     ah, [as_op2 + O_TYPE]
        cmp     ax, (OT_R16 << 8) | OT_R16
        jne     .gen
        mov     al, [as_op1 + O_REG]    ; AX with a 16-bit register: 90 + r
        mov     ah, [as_op2 + O_REG]
        or      al, al
        jz      .ax1
        or      ah, ah
        jnz     .gen
        add     al, 90h
        call    as_emit
        jmp     as_ok
.ax1:   mov     al, 90h
        add     al, ah
        call    as_emit
        jmp     as_ok
.gen:   cmp     byte [as_op1 + O_TYPE], OT_MEM
        je      .mg
        cmp     byte [as_op2 + O_TYPE], OT_MEM
        je      .gm
        ; reg, reg: the reg field = the first (as NASM)
        mov     bx, as_op2
        mov     di, as_op1
        call    as_same_size
        jc      as_err
        jmp     .out
.mg:    mov     bx, as_op1              ; mem, reg
        mov     di, as_op2
        jmp     .chk
.gm:    mov     bx, as_op2              ; reg, mem
        mov     di, as_op1
.chk:   call    as_mem_reg_size
        jc      as_err
.out:   mov     al, 86h
        call    as_w_of_di
        add     al, ah
        call    as_emit
        mov     al, [di + O_REG]
        call    as_modrm
        jmp     as_ok

as_c_mov:
        cmp     byte [as_nops], 2
        jne     as_bad_op
        mov     al, [as_op1 + O_TYPE]
        mov     ah, [as_op2 + O_TYPE]
        cmp     al, OT_SREG
        je      .tosreg
        cmp     ah, OT_SREG
        je      .fromsreg
        cmp     ah, OT_IMM
        je      .imm
        ; accumulator <-> [direct]: A0-A3
        cmp     al, OT_MEM
        je      .m1
        cmp     ah, OT_MEM
        jne     .gen
        mov     bx, as_op2              ; reg, [direct]?
        mov     di, as_op1
        mov     dl, 0A0h
        jmp     .acc
.m1:    mov     bx, as_op1
        mov     di, as_op2
        mov     dl, 0A2h
.acc:   cmp     byte [di + O_TYPE], OT_SREG
        je      .gen
        cmp     byte [di + O_REG], 0
        jne     .gen
        cmp     byte [bx + O_MOD], 0
        jne     .gen
        cmp     byte [bx + O_RM], 6
        jne     .gen
        call    as_mem_reg_size
        jc      as_err
        call    as_w_of_di
        mov     al, dl
        add     al, ah
        call    as_emit
        mov     ax, [bx + O_VAL]
        call    as_emitw
        jmp     as_ok
.gen:   call    as_rm_reg
        jc      as_err
        or      al, 88h
        call    as_emit_dir
        jmp     as_ok
.tosreg:                                ; MOV sreg, r16/mem
        mov     bx, as_op2
        mov     di, as_op1
        mov     dl, 8Eh
        jmp     .sr
.fromsreg:
        mov     bx, as_op1
        mov     di, as_op2
        mov     dl, 8Ch
.sr:    mov     al, [bx + O_TYPE]
        cmp     al, OT_R16
        je      .sok
        cmp     al, OT_MEM
        jne     as_bad_op
        cmp     byte [bx + O_SIZE], 1
        je      as_mix
.sok:   mov     al, dl
        call    as_emit
        mov     al, [di + O_REG]
        call    as_modrm
        jmp     as_ok
.imm:   mov     bx, as_op1
        call    as_size_e
        jc      as_err
        mov     dl, al
        cmp     byte [bx + O_TYPE], OT_MEM
        je      .c6
        mov     al, [bx + O_REG]        ; B0 + r / B8 + r
        add     al, 0B0h
        cmp     dl, 2
        jne     .bi
        add     al, 8
        call    as_emit
        mov     ax, [as_op2 + O_VAL]
        call    as_emitw
        jmp     as_ok
.bi:    call    as_emit
        mov     ax, [as_op2 + O_VAL]
        call    as_fit_byte
        jc      as_err
        call    as_emit
        jmp     as_ok
.c6:    mov     al, 0C6h
        cmp     dl, 2
        jne     .c
        inc     al
.c:     call    as_emit
        xor     al, al
        push    dx
        call    as_modrm
        pop     dx
        mov     ax, [as_op2 + O_VAL]
        cmp     dl, 2
        je      .cw
        call    as_fit_byte
        jc      as_err
        call    as_emit
        jmp     as_ok
.cw:    call    as_emitw
        jmp     as_ok
as_mix:
        mov     al, AE_MIX
        jmp     as_err

as_c_ea:                                ; LEA / LES / LDS r16, mem
        cmp     byte [as_nops], 2
        jne     as_bad_op
        cmp     byte [as_op1 + O_TYPE], OT_R16
        jne     as_bad_op
        cmp     byte [as_op2 + O_TYPE], OT_MEM
        jne     as_bad_op
        mov     al, [as_data]
        call    as_emit
        mov     bx, as_op2
        mov     al, [as_op1 + O_REG]
        call    as_modrm
        jmp     as_ok

as_c_incdec:
        cmp     byte [as_nops], 1
        jne     as_bad_op
        mov     bx, as_op1
        cmp     byte [bx + O_TYPE], OT_R16
        jne     .fe
        mov     al, [as_data]           ; 40 + r / 48 + r
        mov     cl, 3
        shl     al, cl
        add     al, [bx + O_REG]
        add     al, 40h
        call    as_emit
        jmp     as_ok
.fe:    call    as_size_e
        jc      as_err
        add     al, 0FEh - 1
        call    as_emit
        mov     al, [as_data]
        call    as_modrm
        jmp     as_ok

as_c_push:
        mov     dx, (06h << 8) | 50h    ; sreg base, r16 base
        mov     cx, (6 << 8) | 0FFh     ; /6, FF
        jmp     as_pp
as_c_pop:
        mov     dx, (07h << 8) | 58h
        mov     cx, (0 << 8) | 8Fh
as_pp:
        cmp     byte [as_nops], 1
        jne     as_bad_op
        mov     bx, as_op1
        mov     al, [bx + O_TYPE]
        cmp     al, OT_R16
        jne     .s
        mov     al, [bx + O_REG]
        add     al, dl
        call    as_emit
        jmp     as_ok
.s:     cmp     al, OT_SREG
        jne     .m
        mov     al, [bx + O_REG]
        cmp     dl, 58h                 ; POP CS: no
        jne     .s2
        cmp     al, 1
        je      as_no8086
.s2:    push    cx
        mov     cl, 3
        shl     al, cl
        pop     cx
        add     al, dh
        call    as_emit
        jmp     as_ok
.m:     cmp     al, OT_IMM              ; PUSH 1234: 186
        je      as_no8086
        cmp     al, OT_MEM
        jne     as_bad_op
        cmp     byte [bx + O_SIZE], 1
        je      as_mix
        cmp     byte [bx + O_SIZE], 3
        je      as_bad_op
        mov     al, cl
        call    as_emit
        mov     al, ch
        call    as_modrm
        jmp     as_ok
as_no8086:
        mov     al, AE_8086
        jmp     as_err

as_c_shift:
        cmp     byte [as_nops], 2
        jne     as_bad_op
        mov     bx, as_op1
        call    as_size_e
        jc      as_err
        mov     dl, al
        mov     al, 0D0h - 1
        add     al, dl                  ; D0 / D1
        mov     ah, [as_op2 + O_TYPE]
        cmp     ah, OT_IMM
        je      .one
        cmp     ah, OT_R8               ; CL
        jne     as_bad_op
        cmp     byte [as_op2 + O_REG], 1
        jne     as_bad_op
        add     al, 2                   ; D2 / D3
        jmp     .e
.one:   cmp     word [as_op2 + O_VAL], 1
        jne     as_no8086               ; 8086: by 1 or by CL
.e:     call    as_emit
        mov     al, [as_data]
        call    as_modrm
        jmp     as_ok

as_c_grp3:
        cmp     byte [as_nops], 1
        jne     as_bad_op
        mov     bx, as_op1
        call    as_size_e
        jc      as_err
        add     al, 0F6h - 1
        call    as_emit
        mov     al, [as_data]
        call    as_modrm
        jmp     as_ok

as_c_ret:
        mov     al, [as_data]
        cmp     byte [as_nops], 0
        je      .e
        cmp     byte [as_nops], 1
        jne     as_bad_op
        cmp     byte [as_op1 + O_TYPE], OT_IMM
        jne     as_bad_op
        dec     al                      ; C2 / CA
        call    as_emit
        mov     ax, [as_op1 + O_VAL]
        call    as_emitw
        jmp     as_ok
.e:     call    as_emit
        jmp     as_ok

as_c_int:
        cmp     byte [as_nops], 1
        jne     as_bad_op
        cmp     byte [as_op1 + O_TYPE], OT_IMM
        jne     as_bad_op
        mov     ax, [as_op1 + O_VAL]
        or      ah, ah
        jnz     as_big
        push    ax
        mov     al, 0CDh
        call    as_emit
        pop     ax
        call    as_emit
        jmp     as_ok
as_big:
        mov     al, AE_BIG
        jmp     as_err

as_c_aam:
        mov     al, [as_data]
        call    as_emit
        mov     al, 0Ah
        cmp     byte [as_nops], 0
        je      .e
        cmp     byte [as_nops], 1
        jne     as_bad_op
        cmp     byte [as_op1 + O_TYPE], OT_IMM
        jne     as_bad_op
        mov     ax, [as_op1 + O_VAL]
        or      ah, ah
        jnz     as_big
.e:     call    as_emit
        jmp     as_ok

as_c_jcc:
        call    as_target
        jc      as_err
        cmp     byte [as_op1 + O_JMP], 2 ; NEAR: no such thing on the 8086
        je      as_no8086
        mov     al, [as_data]
        call    as_emit
        call    as_rel8
        jc      as_err
        jmp     as_ok

as_c_jmp:
        mov     dx, (4 << 8) | 0EAh     ; /4 (/5 far), far opcode
        mov     cl, 0E9h
        jmp     as_jc
as_c_call:
        mov     dx, (2 << 8) | 9Ah
        mov     cl, 0E8h
as_jc:
        cmp     byte [as_nops], 1
        jne     as_bad_op
        mov     bx, as_op1
        mov     al, [bx + O_TYPE]
        cmp     al, OT_FAR
        je      .far
        cmp     al, OT_IMM
        je      .rel
        cmp     al, OT_R16
        je      .ind
        cmp     al, OT_MEM
        jne     as_bad_op
        cmp     byte [bx + O_SIZE], 1
        je      as_mix
        cmp     byte [bx + O_SIZE], 3
        jne     .ind2
        inc     dh                      ; FAR [mem]: /3, /5
        jmp     .ind2
.ind:   cmp     byte [bx + O_SIZE], 0   ; CALL FAR AX: no
        jne     as_bad_op
.ind2:  mov     al, 0FFh
        call    as_emit
        mov     al, dh
        call    as_modrm
        jmp     as_ok
.far:   mov     al, dl
        call    as_emit
        mov     ax, [bx + O_VAL]
        call    as_emitw
        mov     ax, [bx + O_SEG]
        call    as_emitw
        jmp     as_ok
.rel:   cmp     cl, 0E9h                ; JMP: short when it reaches (unless NEAR)
        jne     .r16
        cmp     byte [bx + O_JMP], 2
        je      .r16
        push    cx
        mov     al, [as_len]
        push    ax
        mov     al, 0EBh
        call    as_emit
        call    as_rel8
        pop     dx
        pop     cx
        jnc     as_ok
        cmp     byte [as_op1 + O_JMP], 1 ; SHORT asked for: too far is an error
        je      as_err
        mov     [as_len], dl            ; back, the near form
.r16:   cmp     byte [bx + O_JMP], 1
        jne     .r16b
        cmp     cl, 0E8h                ; CALL SHORT: no
        je      as_bad_op
.r16b:  mov     al, cl
        call    as_emit
        mov     ax, [bx + O_VAL]
        mov     dl, [as_len]
        xor     dh, dh
        add     dx, 2
        add     dx, [as_off]
        sub     ax, dx
        call    as_emitw
        jmp     as_ok

as_c_in:
        cmp     byte [as_nops], 2
        jne     as_bad_op
        mov     bx, as_op1              ; AL / AX
        mov     di, as_op2              ; port
        mov     dl, 0E4h
        jmp     as_io
as_c_out:
        cmp     byte [as_nops], 2
        jne     as_bad_op
        mov     bx, as_op2
        mov     di, as_op1
        mov     dl, 0E6h
as_io:
        mov     al, [bx + O_TYPE]       ; the accumulator
        cmp     al, OT_R8
        je      .a
        cmp     al, OT_R16
        jne     as_bad_op
        inc     dl
.a:     cmp     byte [bx + O_REG], 0
        jne     as_bad_op
        mov     al, [di + O_TYPE]
        cmp     al, OT_IMM
        je      .ib
        cmp     al, OT_R16              ; DX
        jne     as_bad_op
        cmp     byte [di + O_REG], 2
        jne     as_bad_op
        mov     al, dl
        add     al, 8                   ; EC-EF
        call    as_emit
        jmp     as_ok
.ib:    mov     al, dl
        call    as_emit
        mov     ax, [di + O_VAL]
        or      ah, ah
        jnz     as_big
        call    as_emit
        jmp     as_ok

as_c_db:                                ; DB 41 42 'AB' / DW 1234 5678 (spaces or commas)
.n:     call    as_skip
        or      al, al
        jz      .end
        cmp     al, ','
        jne     .v
        inc     si
        jmp     .n
.v:     cmp     al, "'"
        je      .str
        call    as_number
        jc      as_err
        cmp     byte [as_class], C_DW
        je      .w
        call    as_fit_byte
        jc      as_err
        call    as_emit
        jmp     .n
.w:     call    as_emitw
        jmp     .n
.str:   inc     si
.sl:    lodsb
        or      al, al
        jz      as_bad_op
        cmp     al, "'"
        je      .n
        call    as_emit
        jmp     .sl
.end:   cmp     byte [as_len], 0
        je      as_bad_op
        jmp     as_ok

; ---- helpers for the classes -------------------------------------------------
; as_rm_reg: the 2 operands of a reg/mem + reg instruction (MOV ADD TEST ..).
; Out: BX = the E operand, DI = the G operand, AL = 0 (E first) / 2 (G first),
;      AH = w. CF = 1: AL = error
as_rm_reg:
        mov     al, [as_op1 + O_TYPE]
        mov     ah, [as_op2 + O_TYPE]
        cmp     ah, OT_MEM
        je      .ge                     ; reg, mem
        cmp     ah, OT_R8
        je      .eg
        cmp     ah, OT_R16
        jne     .bad
.eg:    mov     bx, as_op1              ; E = the first, G = the second (as NASM)
        mov     di, as_op2
        cmp     al, OT_MEM
        je      .em
        call    as_same_size
        jc      .r
        xor     al, al
        jmp     .w
.em:    call    as_mem_reg_size
        jc      .r
        xor     al, al
        jmp     .w
.ge:    cmp     al, OT_R8
        je      .ge2
        cmp     al, OT_R16
        jne     .bad
.ge2:   mov     bx, as_op2
        mov     di, as_op1
        call    as_mem_reg_size
        jc      .r
        mov     al, 2
.w:     call    as_w_of_di
        clc
.r:     ret
.bad:   mov     al, AE_OPERAND
        stc
        ret

as_w_of_di:                             ; AH = 1 if DI is a 16-bit register
        xor     ah, ah
        cmp     byte [di + O_TYPE], OT_R16
        jne     .r
        inc     ah
.r:     ret

; opcode = AL | AH(w), then ModR/M (reg = DI's register, E = BX)
as_emit_dir:
        or      al, ah
        call    as_emit
        mov     al, [di + O_REG]
        jmp     as_modrm

; both registers: the same size?  (BX, DI)
as_same_size:
        mov     al, [bx + O_TYPE]
        cmp     al, [di + O_TYPE]
        jne     .mix
        cmp     al, OT_SREG
        je      .bad
        clc
        ret
.mix:   mov     al, AE_MIX
        stc
        ret
.bad:   mov     al, AE_OPERAND
        stc
        ret

; a memory BX with a register DI: a BYTE / WORD word must agree
as_mem_reg_size:
        mov     al, [di + O_TYPE]
        cmp     al, OT_R8
        je      .b
        cmp     al, OT_R16
        jne     .bad
        cmp     byte [bx + O_SIZE], 1
        je      .mix
        cmp     byte [bx + O_SIZE], 3
        je      .bad
        clc
        ret
.b:     cmp     byte [bx + O_SIZE], 2
        jae     .mix
        clc
        ret
.mix:   mov     al, AE_MIX
        stc
        ret
.bad:   mov     al, AE_OPERAND
        stc
        ret

; the size of an E operand (BX): AL = 1 byte / 2 word. CF = 1: AL = error
as_size_e:
        mov     al, [bx + O_TYPE]
        cmp     al, OT_R8
        je      .b
        cmp     al, OT_R16
        je      .w
        cmp     al, OT_MEM
        jne     .bad
        mov     al, [bx + O_SIZE]
        cmp     al, 1
        je      .b
        cmp     al, 2
        je      .w
        or      al, al
        jnz     .bad
        mov     al, AE_SIZE
        stc
        ret
.b:     mov     al, 1
        clc
        ret
.w:     mov     al, 2
        clc
        ret
.bad:   mov     al, AE_OPERAND
        stc
        ret

; AX = a value that must be a byte: 00..FF, or -80..-1 (FF80..FFFF)
as_fit_byte:
        or      ah, ah
        jz      .ok
        cmp     ah, 0FFh
        jne     .big
        test    al, 80h
        jz      .big
.ok:    clc
        ret
.big:   mov     al, AE_BIG
        stc
        ret

; ZF = 1 if AX is a sign-extended byte (-80..+7F)
as_is_sbyte:
        push    ax
        push    dx
        mov     dx, ax
        cbw
        cmp     ax, dx
        pop     dx
        pop     ax
        ret

; a jump target: one operand, a number
as_target:
        cmp     byte [as_nops], 1
        jne     .bad
        cmp     byte [as_op1 + O_TYPE], OT_IMM
        jne     .bad
        clc
        ret
.bad:   mov     al, AE_OPERAND
        stc
        ret

; the 8-bit displacement to [as_op1 + O_VAL], after this byte
as_rel8:
        mov     ax, [as_op1 + O_VAL]
        mov     dl, [as_len]
        xor     dh, dh
        inc     dx
        add     dx, [as_off]
        sub     ax, dx
        call    as_is_sbyte
        jne     .far
        call    as_emit
        clc
        ret
.far:   mov     al, AE_FAR
        stc
        ret

; ModR/M: reg field = AL, E = BX (a register or memory), + its displacement
as_modrm:
        mov     cl, 3
        shl     al, cl
        cmp     byte [bx + O_TYPE], OT_MEM
        je      .m
        or      al, 0C0h
        or      al, [bx + O_REG]
        jmp     as_emit
.m:     mov     ah, [bx + O_MOD]
        mov     cl, 6
        shl     ah, cl
        or      al, ah
        or      al, [bx + O_RM]
        call    as_emit
        mov     ax, [bx + O_VAL]
        mov     dl, [bx + O_MOD]
        cmp     dl, 1
        je      .d8
        cmp     dl, 2
        je      .d16
        or      dl, dl
        jnz     .r
        cmp     byte [bx + O_RM], 6
        jne     .r
.d16:   jmp     as_emitw
.d8:    jmp     as_emit
.r:     ret

as_emit:
        push    bx
        mov     bl, [as_len]
        xor     bh, bh
        mov     [as_buf + bx], al
        inc     byte [as_len]
        pop     bx
        ret
as_emitw:
        call    as_emit
        mov     al, ah
        jmp     as_emit

; ---- reading the line --------------------------------------------------------
; as_operand: BX = the operand to fill. CF = 1: AL = error
as_operand:
.kw:    call    as_skip
        or      al, al
        jz      .none
        cmp     al, ','
        je      .none
        cmp     al, '['
        je      .mem
        cmp     al, "'"
        je      .num
        cmp     al, '+'
        je      .num
        cmp     al, '-'
        je      .num
        push    si
        call    as_getword
        jz      .nw
        push    bx                      ; BYTE WORD FAR SHORT NEAR PTR
        mov     di, as_size_words
.k:     mov     dx, [di]
        or      dx, dx
        jz      .notkw
        mov     bx, dx
        call    as_is
        je      .iskw
        add     di, 3
        jmp     .k
.iskw:  mov     al, [di + 2]
        pop     bx
        pop     dx                      ; (the start of the word)
        cmp     al, 10h
        jb      .size
        cmp     al, 20h
        je      .kw                     ; PTR
        sub     al, 10h                 ; SHORT 1 / NEAR 2
        mov     [bx + O_JMP], al
        jmp     .kw
.size:  mov     [bx + O_SIZE], al
        jmp     .kw
.notkw: pop     bx
        call    as_regword              ; AL = type, AH = number
        jc      .notreg
        cmp     al, OT_SREG
        jne     .reg
        push    ax
        call    as_skip
        cmp     al, ':'                 ; "ES:[BX]"
        pop     ax
        jne     .reg
        inc     si
        inc     ah
        mov     [as_sovr], ah
        pop     dx
        call    as_skip
        cmp     al, '['
        jne     .bad
        jmp     .mem
.reg:   mov     [bx + O_TYPE], al
        mov     [bx + O_REG], ah
        pop     dx
        cmp     byte [bx + O_SIZE], 0   ; "BYTE AL": no
        jne     .bad
        clc
        ret
.notreg:                                ; a number written with letters (B800)
.nw:    pop     si
.num:   call    as_number
        jc      .r
        mov     [bx + O_VAL], ax
        mov     byte [bx + O_TYPE], OT_IMM
        call    as_skip
        cmp     al, ':'                 ; seg:off
        jne     .ok
        inc     si
        mov     ax, [bx + O_VAL]
        mov     [bx + O_SEG], ax
        call    as_skip
        call    as_number
        jc      .r
        mov     [bx + O_VAL], ax
        mov     byte [bx + O_TYPE], OT_FAR
.ok:    clc
.r:     ret
.none:  clc
        ret
.bad:   mov     al, AE_OPERAND
        stc
        ret

; [ (ES:) terms + - ... ]. BX = the operand
.mem:   inc     si
        mov     byte [bx + O_TYPE], OT_MEM
        call    as_skip
        push    si
        call    as_getword
        jz      .m0
        call    as_skip
        cmp     al, ':'
        jne     .m0
        call    as_sregword
        jc      .m0
        inc     si
        inc     al
        mov     [as_sovr], al
        pop     ax
        jmp     .m1
.m0:    pop     si
.m1:    xor     dx, dx                  ; DX = the sum of the numbers
        xor     cx, cx                  ; CL = BX 1, BP 2, SI 4, DI 8
        mov     ch, '+'
.term:  call    as_skip
        cmp     al, '+'
        je      .sg
        cmp     al, '-'
        jne     .t
.sg:    mov     ch, al
        inc     si
        call    as_skip
.t:     push    si
        call    as_getword
        jz      .tn
        push    bx
        mov     bx, as_base_tbl         ; BX BP SI DI
        xor     di, di
.b:     mov     ax, [bx]
        or      ax, ax
        jz      .bnot
        cmp     ax, [as_word]
        jne     .bn
        cmp     byte [as_word + 2], 0
        je      .bfound
.bn:    add     bx, 3
        jmp     .b
.bfound:
        mov     al, [bx + 2]
        pop     bx
        pop     di                      ; (start)
        cmp     ch, '-'
        je      .badm
        test    cl, al
        jnz     .badm
        or      cl, al
        jmp     .next
.bnot:  pop     bx
.tn:    pop     si
        push    cx
        push    dx
        call    as_number
        pop     dx
        pop     cx
        jc      .badm
        cmp     ch, '-'
        jne     .add
        neg     ax
.add:   add     dx, ax
.next:  mov     ch, '+'
        call    as_skip
        cmp     al, ']'
        je      .close
        cmp     al, '+'
        je      .term
        cmp     al, '-'
        je      .term
.badm:  mov     al, AE_MEM
        stc
        ret
.close: inc     si
        mov     [bx + O_VAL], dx
        ; CL -> rm
        mov     di, as_rm_combo
        xor     ah, ah
.c:     mov     al, [di]
        cmp     al, 0FFh
        je      .badm
        cmp     al, cl
        je      .cf
        inc     di
        inc     ah
        jmp     .c
.cf:    or      cl, cl
        jz      .direct
        mov     [bx + O_RM], ah
        mov     byte [bx + O_MOD], 2
        mov     ax, dx
        call    as_is_sbyte
        jne     .ok2
        mov     byte [bx + O_MOD], 1
        or      dx, dx
        jnz     .ok2
        cmp     byte [bx + O_RM], 6     ; [BP] keeps a 0 byte
        je      .ok2
        mov     byte [bx + O_MOD], 0
.ok2:   clc
        ret
.direct:
        mov     byte [bx + O_MOD], 0
        mov     byte [bx + O_RM], 6
        clc
        ret

; a number: hex (41, B800, 0x41, 41h), + / - in front, or 'A'. AX = value
as_number:
        call    as_skip
        xor     dx, dx
        cmp     al, '+'
        je      .s
        cmp     al, '-'
        jne     .n
        inc     dh                      ; minus
.s:     inc     si
        call    as_skip
.n:     cmp     al, "'"
        je      .chr
        cmp     al, '0'                 ; 0x...
        jne     .d
        mov     ah, [si + 1]
        and     ah, 0DFh
        cmp     ah, 'X'
        jne     .d
        add     si, 2
.d:     xor     cx, cx                  ; CX = value, DL = digits
.l:     mov     al, [si]
        call    as_hexdigit
        jc      .end
        inc     dl
        test    ch, 0F0h                ; a 5th digit that is not a leading 0
        jnz     .big
        push    ax
        mov     ax, cx
        mov     cl, 4
        shl     ax, cl
        mov     cx, ax
        pop     ax
        or      cl, al
        inc     si
        jmp     .l
.end:   or      dl, dl
        jz      .bad
        mov     al, [si]
        and     al, 0DFh
        cmp     al, 'H'                 ; 41h
        jne     .e2
        inc     si
.e2:    mov     al, [si]                ; a letter right after: not a number
        call    as_isalnum
        jnc     .bad
        mov     ax, cx
.sign:  or      dh, dh
        jz      .ok
        neg     ax
.ok:    clc
        ret
.chr:   inc     si
        lodsb
        or      al, al
        jz      .bad
        xor     ah, ah
        push    ax
        lodsb
        cmp     al, "'"
        pop     ax
        jne     .bad
        jmp     .sign
.big:   mov     al, AE_BIG
        stc
        ret
.bad:   mov     al, AE_OPERAND
        stc
        ret

as_hexdigit:                            ; AL = a char -> 0..15, CF = 1 if not hex
        cmp     al, '0'
        jb      .no
        cmp     al, '9'
        jbe     .dg
        and     al, 0DFh
        cmp     al, 'A'
        jb      .no
        cmp     al, 'F'
        ja      .no
        sub     al, 'A' - 10
        clc
        ret
.dg:    sub     al, '0'
        clc
        ret
.no:    stc
        ret

as_isalnum:                             ; CF = 0 if AL is a letter, a digit or _
        cmp     al, '_'
        je      .y
        cmp     al, '0'
        jb      .n
        cmp     al, '9'
        jbe     .y
        and     al, 0DFh
        cmp     al, 'A'
        jb      .n
        cmp     al, 'Z'
        ja      .n
.y:     clc
        ret
.n:     stc
        ret

; as_getword: letters and digits at SI -> as_word (upper case, max 8, 0 after).
; ZF = 1 if there was none (SI not moved)
as_getword:
        push    cx
        push    di
        mov     di, as_word
        xor     cx, cx
.l:     mov     al, [si]
        call    as_isalnum
        jc      .e
        cmp     al, 'a'                 ; (as_isalnum made letters upper case)
        inc     si
        cmp     cx, 8
        jae     .l
        mov     [di], al
        inc     di
        inc     cx
        jmp     .l
.e:     mov     byte [di], 0
        pop     di
        or      cx, cx
        pop     cx                      ; (flags stay)
        ret

; ZF = 1 if as_word is the string at BX
as_is:
        push    si
        push    di
        mov     si, bx
        mov     di, as_word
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

; as_word a register? AL = OT_R8 / OT_R16 / OT_SREG, AH = its number. CF = 1: no
as_regword:
        cmp     byte [as_word + 2], 0
        jne     .no
        mov     dx, [as_word]
        mov     di, r8_names
        mov     cx, 8
        call    as_findname
        mov     al, OT_R8
        jnc     .r
        mov     di, r16_names
        mov     cx, 8
        call    as_findname
        mov     al, OT_R16
        jnc     .r
        mov     di, sreg_names
        mov     cx, 4
        call    as_findname
        mov     al, OT_SREG
.r:     ret
.no:    stc
        ret

; as_word a segment register? AL = 0..3. CF = 1: no
as_sregword:
        cmp     byte [as_word + 2], 0
        jne     .no
        push    di
        push    cx
        mov     dx, [as_word]
        mov     di, sreg_names
        mov     cx, 4
        call    as_findname
        pop     cx
        pop     di
        mov     al, ah
        ret
.no:    stc
        ret

; DX = 2 letters, DI = names (2 letters each), CX = how many -> AH = index. CF = 1: none
as_findname:
        xor     ah, ah
.l:     cmp     dx, [di]
        je      .y
        add     di, 2
        inc     ah
        loop    .l
        stc
        ret
.y:     clc
        ret

as_skip:                                ; skip spaces and tabs; AL = the char at SI
        mov     al, [si]
        cmp     al, ' '
        je      .s
        cmp     al, 9
        jne     .r
.s:     inc     si
        jmp     as_skip
.r:     ret

; ---- tables -------------------------------------------------------------------
s_lock_w        db "LOCK", 0
s_repz          db "REPZ", 0
s_repnz         db "REPNZ", 0
s_rep_w         db "REP", 0
s_repe_w        db "REPE", 0
s_repne_w       db "REPNE", 0
as_rep_tbl      dw s_rep_w
                db 0F3h
                dw s_repe_w
                db 0F3h
                dw s_repz
                db 0F3h
                dw s_repne_w
                db 0F2h
                dw s_repnz
                db 0F2h
                dw 0

s_kbyte         db "BYTE", 0
s_kword         db "WORD", 0
s_kfar          db "FAR", 0
s_kshort        db "SHORT", 0
s_knear         db "NEAR", 0
s_kptr          db "PTR", 0
as_size_words   dw s_kbyte
                db 1
                dw s_kword
                db 2
                dw s_kfar
                db 3
                dw s_kshort
                db 11h
                dw s_knear
                db 12h
                dw s_kptr
                db 20h
                dw 0

as_base_tbl     db "BX", 1, "BP", 2, "SI", 4, "DI", 8
                dw 0
; CL (BX 1 BP 2 SI 4 DI 8) for rm 0..7, then "none" = direct
as_rm_combo     db 1+4, 1+8, 2+4, 2+8, 4, 8, 2, 1, 0, 0FFh

; aliases the disassembler does not show
a_jb    db "JB",0
a_jnae  db "JNAE",0
a_jae   db "JAE",0
a_jnb   db "JNB",0
a_je    db "JE",0
a_jne   db "JNE",0
a_jbe   db "JBE",0
a_jnbe  db "JNBE",0
a_jp    db "JP",0
a_jnp   db "JNP",0
a_jnge  db "JNGE",0
a_jge   db "JGE",0
a_jle   db "JLE",0
a_jnle  db "JNLE",0
a_loopz db "LOOPZ",0
a_loopnz db "LOOPNZ",0
a_sal   db "SAL",0
a_xlat  db "XLAT",0
a_retn  db "RETN",0
a_dw    db "DW",0
a_db    db "DB",0

as_mtab:
        MN      m_add, C_ALU, 0
        MN      m_or, C_ALU, 1
        MN      m_adc, C_ALU, 2
        MN      m_sbb, C_ALU, 3
        MN      m_and, C_ALU, 4
        MN      m_sub, C_ALU, 5
        MN      m_xor, C_ALU, 6
        MN      m_cmp, C_ALU, 7
        MN      m_mov, C_MOV, 0
        MN      m_push, C_PUSH, 0
        MN      m_pop, C_POP, 0
        MN      s_inc, C_INCDEC, 0
        MN      s_dec, C_INCDEC, 1
        MN      m_test, C_TEST, 0
        MN      m_xchg, C_XCHG, 0
        MN      m_lea, C_EA, 8Dh
        MN      m_les, C_EA, 0C4h
        MN      m_lds, C_EA, 0C5h
        MN      m_int, C_INT, 0
        MN      m_int3, C_NONE, 0CCh
        MN      m_into, C_NONE, 0CEh
        MN      m_iret, C_NONE, 0CFh
        MN      m_ret, C_RET, 0C3h
        MN      a_retn, C_RET, 0C3h
        MN      m_retf, C_RET, 0CBh
        MN      m_call, C_CALL, 0
        MN      m_jmp, C_JMP, 0
        MN      m_jo, C_JCC, 70h
        MN      m_jno, C_JCC, 71h
        MN      m_jc, C_JCC, 72h
        MN      a_jb, C_JCC, 72h
        MN      a_jnae, C_JCC, 72h
        MN      m_jnc, C_JCC, 73h
        MN      a_jae, C_JCC, 73h
        MN      a_jnb, C_JCC, 73h
        MN      m_jz, C_JCC, 74h
        MN      a_je, C_JCC, 74h
        MN      m_jnz, C_JCC, 75h
        MN      a_jne, C_JCC, 75h
        MN      m_jna, C_JCC, 76h
        MN      a_jbe, C_JCC, 76h
        MN      m_ja, C_JCC, 77h
        MN      a_jnbe, C_JCC, 77h
        MN      m_js, C_JCC, 78h
        MN      m_jns, C_JCC, 79h
        MN      m_jpe, C_JCC, 7Ah
        MN      a_jp, C_JCC, 7Ah
        MN      m_jpo, C_JCC, 7Bh
        MN      a_jnp, C_JCC, 7Bh
        MN      m_jl, C_JCC, 7Ch
        MN      a_jnge, C_JCC, 7Ch
        MN      m_jnl, C_JCC, 7Dh
        MN      a_jge, C_JCC, 7Dh
        MN      m_jng, C_JCC, 7Eh
        MN      a_jle, C_JCC, 7Eh
        MN      m_jg, C_JCC, 7Fh
        MN      a_jnle, C_JCC, 7Fh
        MN      m_loopne, C_JCC, 0E0h
        MN      a_loopnz, C_JCC, 0E0h
        MN      m_loope, C_JCC, 0E1h
        MN      a_loopz, C_JCC, 0E1h
        MN      m_loop, C_JCC, 0E2h
        MN      m_jcxz, C_JCC, 0E3h
        MN      m_rol, C_SHIFT, 0
        MN      m_ror, C_SHIFT, 1
        MN      m_rcl, C_SHIFT, 2
        MN      m_rcr, C_SHIFT, 3
        MN      m_shl, C_SHIFT, 4
        MN      a_sal, C_SHIFT, 4
        MN      m_shr, C_SHIFT, 5
        MN      m_sar, C_SHIFT, 7
        MN      m_not, C_GRP3, 2
        MN      m_neg, C_GRP3, 3
        MN      m_mul, C_GRP3, 4
        MN      m_imul, C_GRP3, 5
        MN      m_div, C_GRP3, 6
        MN      m_idiv, C_GRP3, 7
        MN      m_in, C_IN, 0
        MN      m_out, C_OUT, 0
        MN      m_aam, C_AAM, 0D4h
        MN      m_aad, C_AAM, 0D5h
        MN      m_nop, C_NONE, 90h
        MN      m_daa, C_NONE, 27h
        MN      m_das, C_NONE, 2Fh
        MN      m_aaa, C_NONE, 37h
        MN      m_aas, C_NONE, 3Fh
        MN      m_cbw, C_NONE, 98h
        MN      m_cwd, C_NONE, 99h
        MN      m_wait, C_NONE, 9Bh
        MN      m_pushf, C_NONE, 9Ch
        MN      m_popf, C_NONE, 9Dh
        MN      m_sahf, C_NONE, 9Eh
        MN      m_lahf, C_NONE, 9Fh
        MN      m_movsb, C_NONE, 0A4h
        MN      m_movsw, C_NONE, 0A5h
        MN      m_cmpsb, C_NONE, 0A6h
        MN      m_cmpsw, C_NONE, 0A7h
        MN      m_stosb, C_NONE, 0AAh
        MN      m_stosw, C_NONE, 0ABh
        MN      m_lodsb, C_NONE, 0ACh
        MN      m_lodsw, C_NONE, 0ADh
        MN      m_scasb, C_NONE, 0AEh
        MN      m_scasw, C_NONE, 0AFh
        MN      m_xlatb, C_NONE, 0D7h
        MN      a_xlat, C_NONE, 0D7h
        MN      m_hlt, C_NONE, 0F4h
        MN      m_cmc, C_NONE, 0F5h
        MN      m_clc, C_NONE, 0F8h
        MN      m_stc, C_NONE, 0F9h
        MN      m_cli, C_NONE, 0FAh
        MN      m_sti, C_NONE, 0FBh
        MN      m_cld, C_NONE, 0FCh
        MN      m_std, C_NONE, 0FDh
        MN      a_db, C_DB, 0
        MN      a_dw, C_DW, 0
        dw      0
