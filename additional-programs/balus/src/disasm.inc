;=====================================================================
;  disasm.inc - BALUS: the disassembler (machine code -> one line)
;
;  In : [dis_seg]:[dis_ptr] = the first byte of the instruction
;  Out: dis_txt = the line (upper case, 0 at the end), AX = its length
;       in bytes, [dis_ptr] moved past it, [dis_kind] (DK_...) and
;       [dis_tgt] / [dis_tgs] (where a jump / call goes, if known).
;  8086 only. Anything else (186+ codes, FPU, the undocumented aliases)
;  is shown as "DB xx" (1 byte), as ndisasm does for most of them.
;  Numbers are hex without "h": bytes 2 digits, words 4. Signed
;  displacements and sign-extended bytes are shown as +xx / -xx.
;  DS = ES = BALUS. Keeps BP.
;=====================================================================

; --- kinds (for t / g: what the instruction does with the flow)
DK_PLAIN        equ 0
DK_INT          equ 1           ; INT n / INT3 / INTO: run through at once
DK_JMP          equ 2           ; JMP / Jcc / LOOP / JCXZ
DK_CALL         equ 3
DK_RET          equ 4           ; RET / RETF / IRET
DK_BAD          equ 5           ; DB xx
DK_SS           equ 6           ; MOV SS,.. / POP SS: the next one goes with it

; --- forms of the operands
F_NONE          equ 0
F_EbGb          equ 1
F_EvGv          equ 2
F_GbEb          equ 3
F_GvEv          equ 4
F_ALIb          equ 5
F_AXIv          equ 6
F_SEG           equ 7           ; ES CS SS DS from bits 3-4 of the opcode
F_R16           equ 8           ; AX..DI from bits 0-2
F_REL8          equ 9
F_REL16         equ 10
F_GRP1          equ 11          ; 80 81 83
F_EwSw          equ 12          ; 8C
F_SwEw          equ 13          ; 8E
F_GvM           equ 14          ; LEA LES LDS: memory only
F_POPE          equ 15          ; 8F /0
F_AXR16         equ 16          ; 91-97 XCHG AX,r16
F_FAR           equ 17          ; 9A EA  seg:off
F_ALM           equ 18          ; A0
F_AXM           equ 19          ; A1
F_MAL           equ 20          ; A2
F_MAX           equ 21          ; A3
F_STR           equ 22          ; string instructions
F_R8IB          equ 23          ; B0-B7
F_R16IV         equ 24          ; B8-BF
F_IW            equ 25          ; RET / RETF n
F_IB            equ 26          ; INT n
F_MOVEI         equ 27          ; C6 C7 /0
F_GRP2          equ 28          ; D0-D3 shifts and rotates
F_AAM           equ 29          ; D4 D5
F_INIB          equ 30          ; E4 E5
F_OUTIB         equ 31          ; E6 E7
F_INDX          equ 32          ; EC ED
F_OUTDX         equ 33          ; EE EF
F_GRP3          equ 34          ; F6 F7
F_GRP4          equ 35          ; FE
F_GRP5          equ 36          ; FF
F_PFX           equ 37          ; a prefix (handled before the table)
F_BAD           equ 38

%macro OPC 2                    ; mnemonic label, form
        dw      %1
        db      %2
%endmacro

dis_seg         dw 0
dis_ptr         dw 0
dis_start       dw 0            ; the offset of the instruction
dis_len         db 0
dis_kind        db 0
dis_tgt         dw 0            ; a jump / call target (offset)
dis_tgs         dw 0            ;   and its segment (far)
dis_tgok        db 0            ; 1 = dis_tgt known, 2 = far (dis_tgs too)
dis_sovr        db 0            ; segment override + 1 (0 = none)
dis_rep         db 0            ; 0, 0F2h, 0F3h
dis_lock        db 0
dis_op          db 0
dis_form        db 0
dis_mod         db 0
dis_reg         db 0
dis_rm          db 0
dis_disp        dw 0
dis_w           db 0            ; 1 = word size
dis_mnem        dw 0
dis_txt         times 48 db 0

; ---------------------------------------------------------------------
dis_one:
        push    bp
        mov     ax, [dis_ptr]
        mov     [dis_start], ax
        xor     ax, ax
        mov     [dis_len], al
        mov     [dis_kind], al
        mov     [dis_tgok], al
        mov     [dis_sovr], al
        mov     [dis_rep], al
        mov     [dis_lock], al
        mov     di, dis_txt
.pfx:
        cmp     byte [dis_len], 6       ; a run of prefixes: show them one by one
        jae     .bad1
        call    dis_fetch
        mov     [dis_op], al
        cmp     al, 26h
        je      .seg
        cmp     al, 2Eh
        je      .seg
        cmp     al, 36h
        je      .seg
        cmp     al, 3Eh
        je      .seg
        cmp     al, 0F0h
        je      .lock
        cmp     al, 0F2h
        je      .rep
        cmp     al, 0F3h
        je      .rep
        jmp     .main
.seg:
        cmp     byte [dis_sovr], 0      ; a 2nd override: stop here, show the 1st alone
        jne     .back1
        mov     cl, 3
        shr     al, cl
        and     al, 3
        inc     al
        mov     [dis_sovr], al
        jmp     .pfx
.lock:
        cmp     byte [dis_lock], 0
        jne     .back1
        mov     [dis_lock], al
        jmp     .pfx
.rep:
        cmp     byte [dis_rep], 0
        jne     .back1
        mov     [dis_rep], al
        jmp     .pfx
.back1:                                 ; the prefix byte again: next time
        dec     word [dis_ptr]
        dec     byte [dis_len]
        jmp     .alone
.bad1:
        dec     word [dis_ptr]
        dec     byte [dis_len]
.alone:                                 ; only prefixes: the first one alone ("ES:", "REP")
        mov     ax, [dis_start]
        mov     [dis_ptr], ax
        mov     byte [dis_len], 0
        call    dis_fetch
        mov     di, dis_txt
        mov     si, s_lock
        cmp     al, 0F0h
        je      .ap
        mov     si, s_repne
        cmp     al, 0F2h
        je      .ap
        mov     si, s_rep
        cmp     al, 0F3h
        je      .ap
        mov     cl, 3                   ; a segment: "ES:"
        shr     al, cl
        and     al, 3
        call    dis_sreg
        mov     al, ':'
        call    dis_putc
        jmp     dis_end
.ap:    call    dis_puts
        dec     di                      ; without the space at the end
        jmp     dis_end
.main:
        mov     bl, al
        xor     bh, bh
        mov     si, bx
        shl     si, 1
        add     si, bx                  ; * 3
        add     si, op_tbl
        mov     ax, [si]
        mov     [dis_mnem], ax
        mov     al, [si + 2]
        mov     [dis_form], al
        mov     al, [dis_op]
        and     al, 1
        mov     [dis_w], al
        mov     bl, [dis_form]
        cmp     bl, F_PFX               ; (prefixes never come here)
        jae     dis_badfirst
        xor     bh, bh
        shl     bx, 1
        jmp     [form_jmp + bx]

; the bytes taken so far are not an 8086 instruction: show the first byte
dis_badfirst:
        mov     ax, [dis_start]
        mov     [dis_ptr], ax
        mov     byte [dis_len], 0
        call    dis_fetch
dis_bad:                                ; AL = the byte
        mov     di, dis_txt
        push    ax
        mov     si, s_db
        call    dis_puts
        pop     ax
        call    dis_hex2
        mov     byte [dis_kind], DK_BAD
        mov     byte [dis_tgok], 0
        jmp     dis_end

form_jmp:
        dw      f_none, f_ebgb, f_evgv, f_gbeb, f_gvev, f_alib, f_axiv, f_seg
        dw      f_r16, f_rel8, f_rel16, f_grp1, f_ewsw, f_swew, f_gvm, f_pope
        dw      f_axr16, f_far, f_alm, f_axm, f_mal, f_max, f_str, f_r8ib
        dw      f_r16iv, f_iw, f_ib, f_movei, f_grp2, f_aam, f_inib, f_outib
        dw      f_indx, f_outdx, f_grp3, f_grp4, f_grp5

; ---- the start of a line: prefixes, then the mnemonic and a space
; dis_head: the mnemonic at [dis_mnem]; dis_head_si: SI = the mnemonic
dis_head:
        mov     si, [dis_mnem]
dis_head_si:
        push    si
        cmp     byte [dis_lock], 0
        je      .r
        mov     si, s_lock
        call    dis_puts
.r:     mov     al, [dis_rep]
        or      al, al
        jz      .s
        mov     si, s_rep
        cmp     al, 0F3h
        jne     .rn
        mov     al, [dis_op]            ; F3 + CMPS / SCAS = REPE
        and     al, 0F6h
        cmp     al, 0A6h
        jne     .rp
        mov     si, s_repe
        jmp     .rp
.rn:    mov     si, s_repne
.rp:    call    dis_puts
.s:     pop     si
        jmp     dis_puts

; a segment override that no memory operand took: "ES: " in front
dis_sovr_front:                         ; keeps SI (the mnemonic)
        mov     al, [dis_sovr]
        or      al, al
        jz      .n
        push    si
        dec     al
        call    dis_sreg
        pop     si
        mov     al, ':'
        call    dis_putc
        mov     al, ' '
        call    dis_putc
        mov     byte [dis_sovr], 0
.n:     ret

dis_sp:                                 ; the space after the mnemonic
        mov     al, ' '
        jmp     dis_putc
dis_comma:
        mov     al, ','
        jmp     dis_putc

; ---- forms ------------------------------------------------------------
f_none:
        call    dis_sovr_front
        call    dis_head
        mov     al, [dis_op]
        cmp     al, 0CCh
        je      .int
        cmp     al, 0CEh
        je      .int
        cmp     al, 0C3h
        je      .ret
        cmp     al, 0CBh
        je      .ret
        cmp     al, 0CFh
        je      .ret
        jmp     dis_end
.int:   mov     byte [dis_kind], DK_INT
        jmp     dis_end
.ret:   mov     byte [dis_kind], DK_RET
        jmp     dis_end

f_ebgb:
f_evgv:
        call    dis_modrm
        call    dis_mem_front           ; an override with a register E: in front
        call    dis_head
        call    dis_sp
        call    dis_E
        call    dis_comma
        call    dis_G
        jmp     dis_end
f_gbeb:
f_gvev:
        call    dis_modrm
        call    dis_mem_front
        call    dis_head
        call    dis_sp
        call    dis_G
        call    dis_comma
        call    dis_E
        jmp     dis_end
f_alib:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        mov     si, s_al
        call    dis_puts
        call    dis_comma
        call    dis_fetch
        call    dis_hex2
        jmp     dis_end
f_axiv:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        mov     si, s_ax
        call    dis_puts
        call    dis_comma
        call    dis_fetchw
        call    dis_hex4
        jmp     dis_end
f_seg:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        mov     al, [dis_op]
        mov     cl, 3
        shr     al, cl
        and     al, 3
        cmp     al, 2                   ; POP SS: the next one goes with it
        jne     .s
        cmp     byte [dis_op], 17h
        jne     .s
        mov     byte [dis_kind], DK_SS
.s:     call    dis_sreg
        jmp     dis_end
f_r16:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        mov     al, [dis_op]
        and     al, 7
        call    dis_r16
        jmp     dis_end
f_axr16:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        mov     si, s_ax
        call    dis_puts
        call    dis_comma
        mov     al, [dis_op]
        and     al, 7
        call    dis_r16
        jmp     dis_end
f_rel8:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        call    dis_fetch
        cbw
        jmp     dis_rel
f_rel16:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        call    dis_fetchw
dis_rel:                                ; AX = the displacement
        add     ax, [dis_ptr]
        mov     [dis_tgt], ax
        mov     byte [dis_tgok], 1
        call    dis_hex4
        mov     byte [dis_kind], DK_JMP
        cmp     byte [dis_op], 0E8h
        jne     dis_end
        mov     byte [dis_kind], DK_CALL
        jmp     dis_end
f_far:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        call    dis_fetchw
        mov     [dis_tgt], ax
        call    dis_fetchw
        mov     [dis_tgs], ax
        call    dis_hex4
        mov     al, ':'
        call    dis_putc
        mov     ax, [dis_tgt]
        call    dis_hex4
        mov     byte [dis_tgok], 2
        mov     byte [dis_kind], DK_JMP
        cmp     byte [dis_op], 9Ah
        jne     dis_end
        mov     byte [dis_kind], DK_CALL
        jmp     dis_end
f_grp1:
        cmp     byte [dis_op], 82h      ; the 8086 alias of 80: not shown
        je      dis_badfirst
        call    dis_modrm
        mov     bl, [dis_reg]
        xor     bh, bh
        shl     bx, 1
        mov     si, [grp1_tbl + bx]
        call    dis_mem_front
        call    dis_head_si
        call    dis_sp
        call    dis_size
        call    dis_E
        call    dis_comma
        cmp     byte [dis_op], 81h
        je      .w
        call    dis_fetch
        cmp     byte [dis_op], 83h
        je      .sx
        call    dis_hex2
        jmp     dis_end
.w:     call    dis_fetchw
        call    dis_hex4
        jmp     dis_end
.sx:    call    dis_shex2
        jmp     dis_end
f_ewsw:
        call    dis_modrm
        cmp     byte [dis_reg], 4
        jae     dis_badfirst
        mov     byte [dis_w], 1
        call    dis_mem_front
        call    dis_head
        call    dis_sp
        call    dis_E
        call    dis_comma
        mov     al, [dis_reg]
        call    dis_sreg
        jmp     dis_end
f_swew:
        call    dis_modrm
        cmp     byte [dis_reg], 4
        jae     dis_badfirst
        cmp     byte [dis_reg], 2       ; MOV SS: the next one goes with it
        jne     .s
        mov     byte [dis_kind], DK_SS
.s:     mov     byte [dis_w], 1
        call    dis_mem_front
        call    dis_head
        call    dis_sp
        mov     al, [dis_reg]
        call    dis_sreg
        call    dis_comma
        call    dis_E
        jmp     dis_end
f_gvm:
        call    dis_modrm
        cmp     byte [dis_mod], 3
        je      dis_badfirst
        mov     byte [dis_w], 1
        call    dis_head
        call    dis_sp
        call    dis_G
        call    dis_comma
        call    dis_E
        jmp     dis_end
f_pope:
        call    dis_modrm
        cmp     byte [dis_reg], 0
        jne     dis_badfirst
        call    dis_mem_front
        call    dis_head
        call    dis_sp
        call    dis_size
        call    dis_E
        jmp     dis_end
f_alm:
f_axm:
        call    dis_head
        call    dis_sp
        call    dis_acc
        call    dis_comma
        call    dis_moffs
        jmp     dis_end
f_mal:
f_max:
        call    dis_head
        call    dis_sp
        call    dis_moffs
        call    dis_comma
        call    dis_acc
        jmp     dis_end
f_str:
        call    dis_sovr_front
        call    dis_head
        jmp     dis_end
f_r8ib:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        mov     al, [dis_op]
        and     al, 7
        call    dis_r8
        call    dis_comma
        call    dis_fetch
        call    dis_hex2
        jmp     dis_end
f_r16iv:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        mov     al, [dis_op]
        and     al, 7
        call    dis_r16
        call    dis_comma
        call    dis_fetchw
        call    dis_hex4
        jmp     dis_end
f_iw:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        call    dis_fetchw
        call    dis_hex4
        mov     byte [dis_kind], DK_RET
        jmp     dis_end
f_ib:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        call    dis_fetch
        call    dis_hex2
        mov     byte [dis_kind], DK_INT
        jmp     dis_end
f_movei:
        call    dis_modrm
        cmp     byte [dis_reg], 0
        jne     dis_badfirst
        call    dis_mem_front
        call    dis_head
        call    dis_sp
        call    dis_size
        call    dis_E
        call    dis_comma
        cmp     byte [dis_w], 0
        jne     .w
        call    dis_fetch
        call    dis_hex2
        jmp     dis_end
.w:     call    dis_fetchw
        call    dis_hex4
        jmp     dis_end
f_grp2:
        call    dis_modrm
        cmp     byte [dis_reg], 6       ; /6 = the undocumented alias of SHL
        je      dis_badfirst
        mov     bl, [dis_reg]
        xor     bh, bh
        shl     bx, 1
        mov     si, [grp2_tbl + bx]
        call    dis_mem_front
        call    dis_head_si
        call    dis_sp
        call    dis_size
        call    dis_E
        call    dis_comma
        test    byte [dis_op], 2
        jnz     .cl
        mov     al, '1'
        call    dis_putc
        jmp     dis_end
.cl:    mov     si, s_cl
        call    dis_puts
        jmp     dis_end
f_aam:
        call    dis_sovr_front
        call    dis_head
        call    dis_fetch
        cmp     al, 0Ah
        je      dis_end
        push    ax
        call    dis_sp
        pop     ax
        call    dis_hex2
        jmp     dis_end
f_inib:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        call    dis_acc
        call    dis_comma
        call    dis_fetch
        call    dis_hex2
        jmp     dis_end
f_outib:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        call    dis_fetch
        call    dis_hex2
        call    dis_comma
        call    dis_acc
        jmp     dis_end
f_indx:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        call    dis_acc
        call    dis_comma
        mov     si, s_dx
        call    dis_puts
        jmp     dis_end
f_outdx:
        call    dis_sovr_front
        call    dis_head
        call    dis_sp
        mov     si, s_dx
        call    dis_puts
        call    dis_comma
        call    dis_acc
        jmp     dis_end
f_grp3:
        call    dis_modrm
        cmp     byte [dis_reg], 1       ; /1 = the undocumented alias of TEST
        je      dis_badfirst
        mov     bl, [dis_reg]
        xor     bh, bh
        shl     bx, 1
        mov     si, [grp3_tbl + bx]
        call    dis_mem_front
        call    dis_head_si
        call    dis_sp
        call    dis_size
        call    dis_E
        cmp     byte [dis_reg], 0       ; TEST E,imm
        jne     dis_end
        call    dis_comma
        cmp     byte [dis_w], 0
        jne     .w
        call    dis_fetch
        call    dis_hex2
        jmp     dis_end
.w:     call    dis_fetchw
        call    dis_hex4
        jmp     dis_end
f_grp4:
        call    dis_modrm
        cmp     byte [dis_reg], 2
        jae     dis_badfirst
        mov     si, s_inc
        cmp     byte [dis_reg], 0
        je      .h
        mov     si, s_dec
.h:     call    dis_mem_front
        call    dis_head_si
        call    dis_sp
        call    dis_size
        call    dis_E
        jmp     dis_end
f_grp5:
        call    dis_modrm
        mov     bl, [dis_reg]
        cmp     bl, 7
        je      dis_badfirst
        cmp     bl, 3                   ; CALL FAR / JMP FAR: memory only
        je      .m
        cmp     bl, 5
        jne     .ok
.m:     cmp     byte [dis_mod], 3
        je      dis_badfirst
.ok:    xor     bh, bh
        shl     bx, 1
        mov     si, [grp5_tbl + bx]
        call    dis_mem_front
        call    dis_head_si
        call    dis_sp
        mov     bl, [dis_reg]
        cmp     bl, 2
        jb      .sz                     ; INC / DEC: WORD
        cmp     bl, 6
        je      .sz                     ; PUSH: WORD
        mov     byte [dis_kind], DK_CALL
        cmp     bl, 4
        jb      .k
        mov     byte [dis_kind], DK_JMP
.k:     test    bl, 1                   ; 3 / 5 = FAR
        jz      .e
        mov     si, s_far
        call    dis_puts
        jmp     .e
.sz:    call    dis_size
.e:     call    dis_E
        jmp     dis_end

; ---- the end: 0 after the text, AX = the length
dis_end:
        mov     byte [di], 0
        mov     al, [dis_len]
        xor     ah, ah
        pop     bp
        ret

; ---- operand helpers ----------------------------------------------------
; dis_modrm: fetch the ModR/M byte and the displacement
dis_modrm:
        call    dis_fetch
        mov     ah, al
        and     al, 7
        mov     [dis_rm], al
        mov     al, ah
        mov     cl, 3
        shr     al, cl
        and     al, 7
        mov     [dis_reg], al
        mov     al, ah
        mov     cl, 6
        shr     al, cl
        mov     [dis_mod], al
        mov     word [dis_disp], 0
        cmp     al, 1
        je      .d8
        cmp     al, 2
        je      .d16
        or      al, al
        jnz     .r
        cmp     byte [dis_rm], 6        ; mod 0, rm 6: [disp16]
        jne     .r
.d16:   call    dis_fetchw
        mov     [dis_disp], ax
.r:     ret
.d8:    call    dis_fetch
        cbw
        mov     [dis_disp], ax
        ret

; an override that the E operand cannot take (it is a register): in front
dis_mem_front:
        cmp     byte [dis_mod], 3
        jne     .r
        call    dis_sovr_front
.r:     ret

; "BYTE " / "WORD " before a memory E
dis_size:
        cmp     byte [dis_mod], 3
        je      .r
        mov     si, s_byte
        cmp     byte [dis_w], 0
        je      .p
        mov     si, s_word
.p:     call    dis_puts
.r:     ret

dis_G:
        mov     al, [dis_reg]
        jmp     dis_reg_w
dis_E:
        cmp     byte [dis_mod], 3
        jne     dis_mem
        mov     al, [dis_rm]
dis_reg_w:
        cmp     byte [dis_w], 0
        jne     dis_r16
        jmp     dis_r8

dis_mem:
        mov     al, '['
        call    dis_putc
        call    dis_sovr_in
        cmp     byte [dis_mod], 0
        jne     .base
        cmp     byte [dis_rm], 6
        jne     .base
        mov     ax, [dis_disp]          ; [disp16]
        call    dis_hex4
        jmp     .close
.base:  mov     bl, [dis_rm]
        xor     bh, bh
        shl     bx, 1
        mov     si, [rm_tbl + bx]
        call    dis_puts
        mov     al, [dis_mod]
        or      al, al
        jz      .close
        mov     ax, [dis_disp]
        cmp     byte [dis_mod], 1
        je      .d8
        or      ax, ax                  ; disp16: signed as ndisasm
        jns     .p16
        push    ax
        mov     al, '-'
        call    dis_putc
        pop     ax
        neg     ax
        call    dis_hex4
        jmp     .close
.p16:   push    ax
        mov     al, '+'
        call    dis_putc
        pop     ax
        call    dis_hex4
        jmp     .close
.d8:    call    dis_shex2
.close: mov     al, ']'
        jmp     dis_putc

dis_sovr_in:                            ; "ES:" inside the brackets
        mov     al, [dis_sovr]
        or      al, al
        jz      .n
        dec     al
        call    dis_sreg
        mov     al, ':'
        call    dis_putc
        mov     byte [dis_sovr], 0
.n:     ret

dis_moffs:                              ; A0-A3: [ES:1234]
        call    dis_fetchw
        mov     [dis_disp], ax
        mov     al, '['
        call    dis_putc
        call    dis_sovr_in
        mov     ax, [dis_disp]
        call    dis_hex4
        mov     al, ']'
        jmp     dis_putc

dis_acc:
        mov     si, s_al
        cmp     byte [dis_w], 0
        je      .p
        mov     si, s_ax
.p:     jmp     dis_puts

dis_r8:                                 ; AL = 0..7
        mov     si, r8_names
        jmp     dis_name2
dis_r16:
        mov     si, r16_names
        jmp     dis_name2
dis_sreg:
        mov     si, sreg_names
dis_name2:
        xor     ah, ah
        shl     ax, 1
        add     si, ax
        mov     al, [si]
        call    dis_putc
        mov     al, [si + 1]
        jmp     dis_putc

; ---- bytes in -----------------------------------------------------------
dis_fetch:                              ; AL = the next byte
        push    ds
        push    si
        mov     si, [dis_ptr]
        mov     ds, [dis_seg]
        mov     al, [si]
        pop     si
        pop     ds
        inc     word [dis_ptr]
        inc     byte [dis_len]
        ret
dis_fetchw:
        call    dis_fetch
        mov     ah, al
        call    dis_fetch
        xchg    al, ah
        ret

; ---- text out -------------------------------------------------------------
dis_putc:
        mov     [di], al
        inc     di
        ret
dis_puts:                               ; SI = text, 0 at the end
        lodsb
        or      al, al
        jz      .r
        call    dis_putc
        jmp     dis_puts
.r:     ret
dis_hex4:
        push    ax
        mov     al, ah
        call    dis_hex2
        pop     ax
dis_hex2:
        push    ax
        push    cx
        mov     ah, al
        mov     cl, 4
        shr     al, cl
        call    .n
        mov     al, ah
        and     al, 0Fh
        call    .n
        pop     cx
        pop     ax
        ret
.n:     add     al, '0'
        cmp     al, '9'
        jbe     .p
        add     al, 7
.p:     jmp     dis_putc
dis_shex2:                              ; AL = a signed byte: +xx / -xx
        or      al, al
        jns     .p
        neg     al
        push    ax
        mov     al, '-'
        jmp     .s
.p:     push    ax
        mov     al, '+'
.s:     call    dis_putc
        pop     ax
        jmp     dis_hex2

; ---- names ------------------------------------------------------------------
r8_names        db "ALCLDLBLAHCHDHBH"
r16_names       db "AXCXDXBXSPBPSIDI"
sreg_names      db "ESCSSSDS"
s_al            db "AL", 0
s_ax            db "AX", 0
s_cl            db "CL", 0
s_dx            db "DX", 0
s_db            db "DB ", 0
s_byte          db "BYTE ", 0
s_word          db "WORD ", 0
s_far           db "FAR ", 0
s_lock          db "LOCK ", 0
s_rep           db "REP ", 0
s_repe          db "REPE ", 0
s_repne         db "REPNE ", 0

rm_tbl          dw rm0, rm1, rm2, rm3, rm4, rm5, rm6, rm7
rm0             db "BX+SI", 0
rm1             db "BX+DI", 0
rm2             db "BP+SI", 0
rm3             db "BP+DI", 0
rm4             db "SI", 0
rm5             db "DI", 0
rm6             db "BP", 0
rm7             db "BX", 0

grp1_tbl        dw m_add, m_or, m_adc, m_sbb, m_and, m_sub, m_xor, m_cmp
grp2_tbl        dw m_rol, m_ror, m_rcl, m_rcr, m_shl, m_shr, 0, m_sar
grp3_tbl        dw m_test, 0, m_not, m_neg, m_mul, m_imul, m_div, m_idiv
grp5_tbl        dw s_inc, s_dec, m_call, m_call, m_jmp, m_jmp, m_push, 0
s_inc           db "INC", 0
s_dec           db "DEC", 0

; the mnemonics (each is also a word the assembler looks up)
mnem_list:
m_add   db "ADD",0
m_or    db "OR",0
m_adc   db "ADC",0
m_sbb   db "SBB",0
m_and   db "AND",0
m_sub   db "SUB",0
m_xor   db "XOR",0
m_cmp   db "CMP",0
m_push  db "PUSH",0
m_pop   db "POP",0
m_daa   db "DAA",0
m_das   db "DAS",0
m_aaa   db "AAA",0
m_aas   db "AAS",0
m_jo    db "JO",0
m_jno   db "JNO",0
m_jc    db "JC",0
m_jnc   db "JNC",0
m_jz    db "JZ",0
m_jnz   db "JNZ",0
m_jna   db "JNA",0
m_ja    db "JA",0
m_js    db "JS",0
m_jns   db "JNS",0
m_jpe   db "JPE",0
m_jpo   db "JPO",0
m_jl    db "JL",0
m_jnl   db "JNL",0
m_jng   db "JNG",0
m_jg    db "JG",0
m_test  db "TEST",0
m_xchg  db "XCHG",0
m_mov   db "MOV",0
m_lea   db "LEA",0
m_nop   db "NOP",0
m_cbw   db "CBW",0
m_cwd   db "CWD",0
m_call  db "CALL",0
m_wait  db "WAIT",0
m_pushf db "PUSHF",0
m_popf  db "POPF",0
m_sahf  db "SAHF",0
m_lahf  db "LAHF",0
m_movsb db "MOVSB",0
m_movsw db "MOVSW",0
m_cmpsb db "CMPSB",0
m_cmpsw db "CMPSW",0
m_stosb db "STOSB",0
m_stosw db "STOSW",0
m_lodsb db "LODSB",0
m_lodsw db "LODSW",0
m_scasb db "SCASB",0
m_scasw db "SCASW",0
m_ret   db "RET",0
m_retf  db "RETF",0
m_les   db "LES",0
m_lds   db "LDS",0
m_int3  db "INT3",0
m_int   db "INT",0
m_into  db "INTO",0
m_iret  db "IRET",0
m_rol   db "ROL",0
m_ror   db "ROR",0
m_rcl   db "RCL",0
m_rcr   db "RCR",0
m_shl   db "SHL",0
m_shr   db "SHR",0
m_sar   db "SAR",0
m_aam   db "AAM",0
m_aad   db "AAD",0
m_xlatb db "XLATB",0
m_loopne db "LOOPNE",0
m_loope db "LOOPE",0
m_loop  db "LOOP",0
m_jcxz  db "JCXZ",0
m_in    db "IN",0
m_out   db "OUT",0
m_jmp   db "JMP",0
m_hlt   db "HLT",0
m_cmc   db "CMC",0
m_not   db "NOT",0
m_neg   db "NEG",0
m_mul   db "MUL",0
m_imul  db "IMUL",0
m_div   db "DIV",0
m_idiv  db "IDIV",0
m_clc   db "CLC",0
m_stc   db "STC",0
m_cli   db "CLI",0
m_sti   db "STI",0
m_cld   db "CLD",0
m_std   db "STD",0
m_none  db 0

; ---- the opcode table: mnemonic, form (256 x 3 bytes) --------------------
%macro ALU 1                    ; 6 ALU forms of one operation
        OPC     %1, F_EbGb
        OPC     %1, F_EvGv
        OPC     %1, F_GbEb
        OPC     %1, F_GvEv
        OPC     %1, F_ALIb
        OPC     %1, F_AXIv
%endmacro
%macro ROW8 2
%rep 8
        OPC     %1, %2
%endrep
%endmacro

op_tbl:
        ALU     m_add                   ; 00
        OPC     m_push, F_SEG
        OPC     m_pop, F_SEG
        ALU     m_or                    ; 08
        OPC     m_push, F_SEG
        OPC     m_none, F_BAD           ; 0F (POP CS on the 8086 only)
        ALU     m_adc                   ; 10
        OPC     m_push, F_SEG
        OPC     m_pop, F_SEG
        ALU     m_sbb                   ; 18
        OPC     m_push, F_SEG
        OPC     m_pop, F_SEG
        ALU     m_and                   ; 20
        OPC     m_none, F_PFX           ; 26 ES:
        OPC     m_daa, F_NONE
        ALU     m_sub                   ; 28
        OPC     m_none, F_PFX           ; 2E CS:
        OPC     m_das, F_NONE
        ALU     m_xor                   ; 30
        OPC     m_none, F_PFX           ; 36 SS:
        OPC     m_aaa, F_NONE
        ALU     m_cmp                   ; 38
        OPC     m_none, F_PFX           ; 3E DS:
        OPC     m_aas, F_NONE
        ROW8    s_inc, F_R16            ; 40
        ROW8    s_dec, F_R16            ; 48
        ROW8    m_push, F_R16           ; 50
        ROW8    m_pop, F_R16            ; 58
%rep 16
        OPC     m_none, F_BAD           ; 60-6F: 186+
%endrep
        OPC     m_jo, F_REL8            ; 70
        OPC     m_jno, F_REL8
        OPC     m_jc, F_REL8
        OPC     m_jnc, F_REL8
        OPC     m_jz, F_REL8
        OPC     m_jnz, F_REL8
        OPC     m_jna, F_REL8
        OPC     m_ja, F_REL8
        OPC     m_js, F_REL8
        OPC     m_jns, F_REL8
        OPC     m_jpe, F_REL8
        OPC     m_jpo, F_REL8
        OPC     m_jl, F_REL8
        OPC     m_jnl, F_REL8
        OPC     m_jng, F_REL8
        OPC     m_jg, F_REL8
        OPC     m_none, F_GRP1          ; 80
        OPC     m_none, F_GRP1
        OPC     m_none, F_GRP1          ; 82: shown as DB
        OPC     m_none, F_GRP1
        OPC     m_test, F_EbGb
        OPC     m_test, F_EvGv
        OPC     m_xchg, F_GbEb          ; (written AL,[BX] as ndisasm / NASM)
        OPC     m_xchg, F_GvEv
        OPC     m_mov, F_EbGb           ; 88
        OPC     m_mov, F_EvGv
        OPC     m_mov, F_GbEb
        OPC     m_mov, F_GvEv
        OPC     m_mov, F_EwSw
        OPC     m_lea, F_GvM
        OPC     m_mov, F_SwEw
        OPC     m_pop, F_POPE
        OPC     m_nop, F_NONE           ; 90
%rep 7
        OPC     m_xchg, F_AXR16
%endrep
        OPC     m_cbw, F_NONE           ; 98
        OPC     m_cwd, F_NONE
        OPC     m_call, F_FAR
        OPC     m_wait, F_NONE
        OPC     m_pushf, F_NONE
        OPC     m_popf, F_NONE
        OPC     m_sahf, F_NONE
        OPC     m_lahf, F_NONE
        OPC     m_mov, F_ALM            ; A0
        OPC     m_mov, F_AXM
        OPC     m_mov, F_MAL
        OPC     m_mov, F_MAX
        OPC     m_movsb, F_STR
        OPC     m_movsw, F_STR
        OPC     m_cmpsb, F_STR
        OPC     m_cmpsw, F_STR
        OPC     m_test, F_ALIb          ; A8
        OPC     m_test, F_AXIv
        OPC     m_stosb, F_STR
        OPC     m_stosw, F_STR
        OPC     m_lodsb, F_STR
        OPC     m_lodsw, F_STR
        OPC     m_scasb, F_STR
        OPC     m_scasw, F_STR
        ROW8    m_mov, F_R8IB           ; B0
        ROW8    m_mov, F_R16IV          ; B8
        OPC     m_none, F_BAD           ; C0 (186)
        OPC     m_none, F_BAD           ; C1 (186)
        OPC     m_ret, F_IW
        OPC     m_ret, F_NONE
        OPC     m_les, F_GvM
        OPC     m_lds, F_GvM
        OPC     m_mov, F_MOVEI
        OPC     m_mov, F_MOVEI
        OPC     m_none, F_BAD           ; C8 (186)
        OPC     m_none, F_BAD           ; C9 (186)
        OPC     m_retf, F_IW
        OPC     m_retf, F_NONE
        OPC     m_int3, F_NONE
        OPC     m_int, F_IB
        OPC     m_into, F_NONE
        OPC     m_iret, F_NONE
        OPC     m_none, F_GRP2          ; D0
        OPC     m_none, F_GRP2
        OPC     m_none, F_GRP2
        OPC     m_none, F_GRP2
        OPC     m_aam, F_AAM
        OPC     m_aad, F_AAM
        OPC     m_none, F_BAD           ; D6
        OPC     m_xlatb, F_NONE
%rep 8
        OPC     m_none, F_BAD           ; D8-DF (the FPU)
%endrep
        OPC     m_loopne, F_REL8        ; E0
        OPC     m_loope, F_REL8
        OPC     m_loop, F_REL8
        OPC     m_jcxz, F_REL8
        OPC     m_in, F_INIB
        OPC     m_in, F_INIB
        OPC     m_out, F_OUTIB
        OPC     m_out, F_OUTIB
        OPC     m_call, F_REL16         ; E8
        OPC     m_jmp, F_REL16
        OPC     m_jmp, F_FAR
        OPC     m_jmp, F_REL8
        OPC     m_in, F_INDX
        OPC     m_in, F_INDX
        OPC     m_out, F_OUTDX
        OPC     m_out, F_OUTDX
        OPC     m_none, F_PFX           ; F0 LOCK
        OPC     m_none, F_BAD           ; F1
        OPC     m_none, F_PFX           ; F2 REPNE
        OPC     m_none, F_PFX           ; F3 REP
        OPC     m_hlt, F_NONE
        OPC     m_cmc, F_NONE
        OPC     m_none, F_GRP3
        OPC     m_none, F_GRP3
        OPC     m_clc, F_NONE           ; F8
        OPC     m_stc, F_NONE
        OPC     m_cli, F_NONE
        OPC     m_sti, F_NONE
        OPC     m_cld, F_NONE
        OPC     m_std, F_NONE
        OPC     m_none, F_GRP4
        OPC     m_none, F_GRP5
op_tbl_end:
%if op_tbl_end - op_tbl != 768
%error "op_tbl is not 256 entries"
%endif
