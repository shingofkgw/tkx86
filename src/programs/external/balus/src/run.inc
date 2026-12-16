;=====================================================================
;  run.inc - BALUS: the program on the table, and going between it and
;  the anatomy room
;
;  BALUS and the program take turns. While BALUS works the interrupt
;  table is BALUS's (= TKx86's at the start); while the program runs it
;  is the program's own (it may hook INT 8 / 9), with INT 1 / 3 / 9 / 10h /
;  1Bh / 20h pointing at BALUS. INT 9 only looks for F7 (stop running) and
;  goes on to the program's own INT 9. INT 10h is watched so that the fonts and
;  colours the program asks the BIOS for can be put back on [F1].
;
;  The screen: the program has page 0 (mode 03h or 01h ...), the room is
;  page 7 of mode 03h. The BIOS variables of the screen (0040:0049-0066)
;  are always the program's: BALUS draws straight into page 7.
;=====================================================================

WSEG            equ 4000h       ; BALUS work memory
W_DISK          equ 0000h       ;   l / w: 64 sectors (4000:0000 - 7FFF)
W_FONT          equ 8000h       ;   the program's chars (256 x 16)
W_FMARK         equ 9000h       ;   which of them it changed (256 bytes)
W_DAC           equ 9100h       ;   the program's colours (768)
W_STDDAC        equ 9400h       ;   BALUS colours (768), then the BIOS's (768)
W_IVT0          equ 9A00h       ;   the interrupt table of BALUS / TKx86 (1 KB)
W_IVTP          equ 9E00h       ;   the program's interrupt table (1 KB)
W_SEC           equ 0A200h      ;   one sector (drawers)
SCAN_F7         equ 41h         ; F7 pressed (the keyboard's own code)
W_STACK         equ 0FFFEh      ;   BALUS stack (4000:A400 - FFFE)
SNAP_SEG        equ 3000h       ; TKx86 as it was when BALUS started (48 KB)
SNAP_SECS       equ 96
TABLE_SEG       equ 5000h
TKX_SEG         equ 1000h

; registers of the program (the order of R_..)
R_AX    equ 0
R_BX    equ 2
R_CX    equ 4
R_DX    equ 6
R_SI    equ 8
R_DI    equ 10
R_BP    equ 12
R_SP    equ 14
R_DS    equ 16
R_ES    equ 18
R_SS    equ 20
R_CS    equ 22
R_IP    equ 24
R_FL    equ 26
r_regs:
r_ax    dw 0
r_bx    dw 0
r_cx    dw 0
r_dx    dw 0
r_si    dw 0
r_di    dw 0
r_bp    dw 0
r_sp    dw 0
r_ds    dw TABLE_SEG
r_es    dw TABLE_SEG
r_ss    dw TABLE_SEG
r_cs    dw TABLE_SEG
r_ip    dw 0
r_fl    dw 0202h
p_regs  times 13 dw 0           ; the values before the last step (yellow = changed)
p_fl    dw 0202h

bal_sp          dw 0            ; BALUS stack while the program runs
stop_why        db 0            ; why control came back (SW_..)
SW_STEP         equ 1
SW_END          equ 2           ; INT 20h
SW_BREAK        equ 3           ; Ctrl+Break
SW_INT3         equ 4           ; an INT3 of the program itself
SW_STOPKEY      equ 5           ; F7 while it runs (from the keyboard interrupt)
bp_on           db 0            ; a breakpoint of BALUS is set
bp_seg          dw 0
bp_off          dw 0
bp_byte         db 0
prog_alive      db 0            ; 1 = the program can go on (t / g)
prog_pic        db 0
bal_pic         db 0
prog_bda        times 30 db 0   ; 0040:0049 - 0066, the program's
prog_gfx        db 0            ; 1 = the program went to a graphics mode
vid_dirty       db 0            ; the program used INT 10h for the screen
bal_moded       db 0            ; BALUS changed the mode to 03h for the room
on_prog         db 0            ; 1 = the program's screen is shown
old10           dd 0

; ---- the interrupt tables ------------------------------------------------------
ivt_save0:                              ; at the start: the table of TKx86 -> W_IVT0
        push    ds
        push    es
        xor     si, si
        mov     ds, si
        mov     ax, WSEG
        mov     es, ax
        mov     di, W_IVT0
        mov     cx, 512
        cld
        rep     movsw
        mov     ax, [10h * 4]           ; the BIOS screen service (for the watch)
        mov     [cs:old10], ax
        mov     ax, [10h * 4 + 2]
        mov     [cs:old10 + 2], ax
        pop     es
        pop     ds
        in      al, 21h
        mov     [bal_pic], al
        mov     [prog_pic], al
        ; the program starts with the same table
        call    ivtp_fresh
        ret

ivtp_fresh:                             ; the program's table = TKx86's
        push    ds
        push    es
        mov     ax, WSEG
        mov     ds, ax
        mov     es, ax
        mov     si, W_IVT0
        mov     di, W_IVTP
        mov     cx, 512
        cld
        rep     movsw
        pop     es
        pop     ds
        ret

ivt_to_prog:                            ; W_IVTP -> the table, BALUS's hooks in it
        push    ds
        push    es
        cli
        mov     ax, WSEG
        mov     ds, ax
        xor     di, di
        mov     es, di
        mov     si, W_IVTP
        mov     cx, 512
        cld
        rep     movsw
        mov     ax, [es:09h * 4]        ; the program's INT 9: F7 goes on there
        mov     [cs:prog_int9], ax
        mov     ax, [es:09h * 4 + 2]
        mov     [cs:prog_int9 + 2], ax
        mov     word [es:09h * 4], int09
        mov     [es:09h * 4 + 2], cs
        mov     word [es:01h * 4], int01
        mov     [es:01h * 4 + 2], cs
        mov     word [es:03h * 4], int03
        mov     [es:03h * 4 + 2], cs
        mov     word [es:10h * 4], int10
        mov     [es:10h * 4 + 2], cs
        mov     word [es:1Bh * 4], int1b
        mov     [es:1Bh * 4 + 2], cs
        mov     word [es:20h * 4], int20
        mov     [es:20h * 4 + 2], cs
        pop     es
        pop     ds
        mov     al, [prog_pic]
        out     21h, al
        ret

ivt_to_balus:                           ; the table -> W_IVTP, W_IVT0 -> the table
        push    ds
        push    es
        cli
        xor     si, si
        mov     ds, si
        mov     ax, WSEG
        mov     es, ax
        mov     di, W_IVTP
        mov     cx, 512
        cld
        rep     movsw
        cmp     word [es:W_IVTP + 09h * 4], int09   ; BALUS's watch there: W_IVTP keeps
        jne     .own                    ; the program's INT 9 from before. Changed by the
        mov     si, cs                  ; program itself (Pong ...): that one stays
        cmp     [es:W_IVTP + 09h * 4 + 2], si
        jne     .own
        mov     si, [cs:prog_int9]
        mov     [es:W_IVTP + 09h * 4], si
        mov     si, [cs:prog_int9 + 2]
        mov     [es:W_IVTP + 09h * 4 + 2], si
.own:
        mov     ds, ax
        xor     di, di
        mov     es, di
        mov     si, W_IVT0
        mov     cx, 512
        rep     movsw
        pop     es
        pop     ds
        in      al, 21h
        mov     [prog_pic], al
        mov     al, [bal_pic]
        out     21h, al
        sti
        ret

; ---- running the program: AL = 0 one step (TF), 1 run (g / to a breakpoint)
prog_go:
        mov     [pg_mode], al
        mov     byte [stop_why], 0
        call    ivt_to_prog
        cli
        mov     [bal_sp], sp
        mov     ss, [r_ss]
        mov     sp, [r_sp]
        mov     ax, [r_fl]
        and     ax, 0FEFFh              ; TF off ..
        cmp     byte [pg_mode], 0
        jne     .f
        or      ax, 0100h               ; .. on for one step
.f:     push    ax
        push    word [r_cs]
        push    word [r_ip]
        mov     ax, [r_ax]
        mov     bx, [r_bx]
        mov     cx, [r_cx]
        mov     dx, [r_dx]
        mov     si, [r_si]
        mov     di, [r_di]
        mov     bp, [r_bp]
        mov     es, [r_es]
        mov     ds, [cs:r_ds]
        iret                            ; -> the program

pg_mode         db 0

; the program stops: save its registers, back to BALUS (the ret of prog_go)
; (the CPU has pushed FLAGS, CS, IP on the program's stack)
%macro STOP_ENTRY 1
        mov     [cs:r_ax], ax
        mov     [cs:r_bx], bx
        mov     [cs:r_cx], cx
        mov     [cs:r_dx], dx
        mov     [cs:r_si], si
        mov     [cs:r_di], di
        mov     [cs:r_bp], bp
        mov     [cs:r_ds], ds
        mov     [cs:r_es], es
        pop     word [cs:r_ip]
        pop     word [cs:r_cs]
        pop     word [cs:r_fl]
        mov     [cs:r_ss], ss
        mov     [cs:r_sp], sp
        mov     byte [cs:stop_why], %1
        jmp     back_to_balus
%endmacro

int01:  STOP_ENTRY SW_STEP

; INT 9 while the program runs: F7 = stop it, every other key goes on as before
int09:
        push    ax
        in      al, 60h
        cmp     al, SCAN_F7
        je      .f7
        pop     ax
        jmp     far [cs:prog_int9]
.f7:    mov     al, 20h                 ; the key is BALUS's: EOI, and stop
        out     20h, al
        pop     ax
        STOP_ENTRY SW_STOPKEY
prog_int9       dd 0
int20:  STOP_ENTRY SW_END
int03:
        mov     [cs:r_ax], ax
        mov     [cs:r_bx], bx
        mov     [cs:r_cx], cx
        mov     [cs:r_dx], dx
        mov     [cs:r_si], si
        mov     [cs:r_di], di
        mov     [cs:r_bp], bp
        mov     [cs:r_ds], ds
        mov     [cs:r_es], es
        pop     word [cs:r_ip]
        pop     word [cs:r_cs]
        pop     word [cs:r_fl]
        mov     [cs:r_ss], ss
        mov     [cs:r_sp], sp
        mov     byte [cs:stop_why], SW_INT3
        cmp     byte [cs:bp_on], 0      ; BALUS's own breakpoint?
        je      back_to_balus
        mov     ax, [cs:r_ip]
        dec     ax
        cmp     ax, [cs:bp_off]
        jne     back_to_balus
        mov     ax, [cs:r_cs]
        cmp     ax, [cs:bp_seg]
        jne     back_to_balus
        dec     word [cs:r_ip]          ; yes: as if it stopped before that byte
        mov     byte [cs:stop_why], SW_STEP
        jmp     back_to_balus
int1b:                                  ; Ctrl+Break: from the keyboard interrupt
        push    ax
        mov     al, 20h                 ; EOI first (as TKx86)
        out     20h, al
        pop     ax
        add     sp, 6                   ; (where it was is somewhere in the BIOS)
        mov     byte [cs:stop_why], SW_BREAK
back_to_balus:
        cli
        and     word [cs:r_fl], 0FEFFh  ; (the TF of the step is BALUS's, not the program's)
        mov     ax, WSEG
        mov     ss, ax
        mov     sp, [cs:bal_sp]
        mov     ax, cs
        mov     ds, ax
        mov     es, ax
        cld
        call    ivt_to_balus
        cmp     byte [bp_on], 0         ; take the breakpoint away
        je      .r
        push    ds
        mov     ds, [bp_seg]
        mov     bx, [cs:bp_off]
        mov     al, [cs:bp_byte]
        mov     [bx], al
        pop     ds
        mov     byte [bp_on], 0
.r:     ret                             ; (from prog_go)

; ---- INT 10h watch: remember the fonts and colours the program sets ---------------
int10:
        pushf
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di
        push    ds
        push    es
        push    bp
        mov     byte [cs:vid_dirty], 1
        or      ah, ah
        jz      .reset                  ; mode set: the BIOS loads its font and colours
        cmp     ah, 11h
        je      .font
        cmp     ax, 1010h
        je      .dac1
        cmp     ax, 1012h
        je      .dacn
        jmp     .out
.reset: call    shadow_reset
        jmp     .out
.font:  cmp     al, 00h
        je      .user
        cmp     al, 10h
        je      .user
        cmp     al, 30h                 ; 1130h: only asks
        jae     .out
        call    shadow_font_reset       ; a ROM font
        jmp     .out
.user:  or      bl, bl                  ; block 0 only
        jnz     .out
        ; ES:BP = CX chars from DX, BH bytes each -> W_FONT
        push    es
        pop     ds
        mov     si, bp
        mov     ax, WSEG
        mov     es, ax
.ul:    jcxz    .out
        cmp     dx, 256
        jae     .out
        mov     di, dx
        mov     byte [es:W_FMARK + di], 1
        push    cx
        mov     cl, 4
        shl     di, cl
        add     di, W_FONT
        mov     cl, bh
        xor     ch, ch
        cmp     cx, 16
        jbe     .c16
        mov     cx, 16
.c16:   push    cx
        rep     movsb
        pop     cx
        neg     cx                      ; the rest of the 16 rows: 0
        add     cx, 16
        xor     al, al
        rep     stosb
        mov     cl, bh                  ; (skip what was more than 16)
        xor     ch, ch
        sub     cx, 16
        jbe     .nx
        add     si, cx
.nx:    pop     cx
        inc     dx
        dec     cx
        jmp     .ul
.dac1:  mov     ax, WSEG                ; BX = register, DH CH CL = R G B
        mov     es, ax
        cmp     bx, 256
        jae     .out
        mov     di, bx
        shl     di, 1
        add     di, bx
        add     di, W_DAC
        mov     al, dh
        stosb
        mov     al, ch
        stosb
        mov     al, cl
        stosb
        jmp     .out
.dacn:  push    es                      ; ES:DX = CX entries from BX
        pop     ds
        mov     si, dx
        mov     ax, WSEG
        mov     es, ax
        mov     di, bx
        shl     di, 1
        add     di, bx
        add     di, W_DAC
        mov     ax, cx
        shl     cx, 1
        add     cx, ax
        cld
        rep     movsb
.out:   pop     bp
        pop     es
        pop     ds
        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        popf
        jmp     far [cs:old10]

shadow_reset:                           ; after a mode set: ROM font, the BIOS colours
        call    shadow_font_reset
        push    ds
        push    es
        mov     ax, WSEG
        mov     ds, ax
        mov     es, ax
        mov     si, W_STDDAC + 768      ; (the BIOS colours are kept after BALUS's)
        mov     di, W_DAC
        mov     cx, 768
        cld
        rep     movsb
        pop     es
        pop     ds
        ret
shadow_font_reset:
        push    es
        push    di
        push    cx
        push    ax
        mov     ax, WSEG
        mov     es, ax
        mov     di, W_FMARK
        mov     cx, 256
        xor     al, al
        cld
        rep     stosb
        pop     ax
        pop     cx
        pop     di
        pop     es
        ret

; ---- the screens -----------------------------------------------------------------
; to the room: page 7 of mode 03h, BALUS's font and colours. The BIOS screen
; variables stay the program's.
screen_to_balus:
        push    es
        mov     ax, 40h                 ; the program's BIOS screen variables
        mov     ds, ax
        mov     si, 49h
        push    cs
        pop     es
        mov     di, prog_bda
        mov     cx, 30
        cld
        rep     movsb
        push    cs
        pop     ds
        mov     al, [prog_bda]          ; its mode
        mov     byte [bal_moded], 0
        mov     byte [prog_gfx], 0
        cmp     al, 2
        je      .m3
        cmp     al, 3
        je      .m3
        cmp     al, 7
        je      .m3                     ; (mono: never on these PCs)
        cmp     al, 1
        jbe     .set
        mov     byte [prog_gfx], 1      ; a graphics mode: its picture cannot stay
.set:   mov     ax, 0083h               ; mode 03h, the memory kept
        int     10h
        mov     byte [bal_moded], 1
        jmp     .pg
.m3:    mov     ax, 1104h               ; the ROM font (the program's may be loaded)
        xor     bl, bl
        int     10h
.pg:    mov     ax, 0507h               ; page 7
        int     10h
        mov     ah, 01h                 ; no hardware cursor
        mov     cx, 2000h
        int     10h
        mov     ax, 1003h               ; no blink (as TKx86)
        xor     bx, bx
        int     10h
        call    bal_font
        mov     ax, 1012h               ; BALUS colours
        xor     bx, bx
        mov     cx, 256
        mov     dx, W_STDDAC
        push    es
        mov     ax, WSEG
        mov     es, ax
        mov     ax, 1012h
        int     10h
        pop     es
        ; the BIOS screen variables back as the program had them
        mov     ax, 40h
        mov     es, ax
        mov     di, 49h
        mov     si, prog_bda
        mov     cx, 30
        cld
        rep     movsb
        pop     es
        mov     byte [on_prog], 0
        mov     byte [vid_dirty], 0
        ret

; to the program's screen: its mode / page, chars, colours, cursor
screen_to_prog:
        cmp     byte [prog_gfx], 0
        jne     .r0                     ; (graphics: nothing to show)
        push    es
        mov     al, [prog_bda]
        cmp     byte [bal_moded], 0
        je      .rom
        or      al, 80h                 ; its mode again, the memory kept
        xor     ah, ah
        int     10h
        jmp     .pg
.rom:   mov     ax, 1104h
        xor     bl, bl
        int     10h
.pg:    mov     al, [prog_bda + 19h]    ; 0062h: its page
        mov     ah, 05h
        int     10h
        ; the chars it changed
        mov     ax, WSEG
        mov     es, ax
        xor     dx, dx
.fl:    mov     bx, dx
        cmp     byte [es:W_FMARK + bx], 0
        je      .fn
        mov     bp, dx
        mov     cl, 4
        shl     bp, cl
        add     bp, W_FONT
        mov     ax, 1100h
        mov     bx, 1000h
        mov     cx, 1
        push    dx
        int     10h
        pop     dx
.fn:    inc     dx
        cmp     dx, 256
        jb      .fl
        mov     ax, 1012h               ; its colours
        xor     bx, bx
        mov     cx, 256
        mov     dx, W_DAC
        int     10h
        mov     ah, 01h                 ; its cursor
        mov     cx, [prog_bda + 17h]    ; 0060h
        int     10h
        mov     ax, 40h                 ; its BIOS screen variables
        mov     es, ax
        mov     di, 49h
        mov     si, prog_bda
        mov     cx, 30
        cld
        rep     movsb
        mov     bh, [prog_bda + 19h]    ; the cursor where it was
        mov     bl, bh
        xor     bh, bh
        shl     bx, 1
        mov     dx, [prog_bda + 7 + bx] ; 0050h + page * 2
        mov     bh, [prog_bda + 19h]
        mov     ah, 02h
        int     10h
        pop     es
        mov     byte [on_prog], 1
.r0:    ret

; BALUS's own chars: the thick frame of TKx86 (C9 CD BB BA C8 BC)
bal_font:
        push    es
        push    cs
        pop     es
        mov     si, bal_font_tbl
.l:     lodsw
        or      ah, ah
        jz      .r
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
        jmp     .l
.r:     pop     es
        ret

bal_font_tbl:
        db      0BAh, 3
        dw      thick_ba
        db      0C8h, 2
        dw      thick_c8
        db      0CDh, 1
        dw      thick_cd
        db      0, 0
thick_ba:       times 16 db 3Ch
thick_bb:       times 6 db 0
                times 3 db 0FCh
                times 7 db 3Ch
thick_bc:       times 6 db 3Ch
                times 3 db 0FCh
                times 7 db 0
thick_c8:       times 6 db 3Ch
                times 3 db 3Fh
                times 7 db 0
thick_c9:       times 6 db 0
                times 3 db 3Fh
                times 7 db 3Ch
thick_cd:       times 6 db 0
                times 3 db 0FFh
                times 7 db 0

; the colours at the start: the BIOS's (kept after BALUS's) and BALUS's (+ TKx86's light blue)
dac_init:
        push    es
        mov     ax, WSEG
        mov     es, ax
        mov     ax, 1017h               ; read all 256
        xor     bx, bx
        mov     cx, 256
        mov     dx, W_STDDAC + 768
        int     10h
        push    ds
        mov     ds, ax
        mov     ax, WSEG
        mov     ds, ax
        mov     si, W_STDDAC + 768
        mov     di, W_STDDAC
        mov     cx, 768
        cld
        rep     movsb
        pop     ds
        mov     di, W_STDDAC + 39h * 3  ; TKx86's light blue (09h)
        mov     al, 8
        stosb
        mov     al, 34
        stosb
        mov     al, 63
        stosb
        pop     es
        ret

; ---- after the program stopped ---------------------------------------------------
; the end of a program: what TKx86 does after one (rd_ret)
cleanup_after:
        cli
        mov     al, 36h                 ; timer 0: 18.2 / s
        out     43h, al
        xor     al, al
        out     40h, al
        out     40h, al
        mov     cx, 8                   ; EOI for every IRQ still in service
.eoi:   mov     al, 0Bh
        out     20h, al
        in      al, 20h
        or      al, al
        jz      .eoid
        mov     al, 20h
        out     20h, al
        loop    .eoi
.eoid:  mov     al, 0Ah
        out     20h, al
        mov     cx, 16                  ; bytes left in the 8042
.kb:    in      al, 64h
        test    al, 1
        jz      .kbd
        in      al, 60h
        loop    .kb
.kbd:   in      al, 61h                 ; the speaker off
        and     al, 0FCh
        out     61h, al
        push    ds
        mov     ax, 40h
        mov     ds, ax
        and     byte [17h], 0F0h        ; Shift Ctrl Alt off
        mov     byte [18h], 0
        and     byte [96h], 0F0h
        mov     ax, [1Ah]               ; key buffer empty
        mov     [1Ch], ax
        and     byte [71h], 7Fh         ; Ctrl+Break flag off
        pop     ds
        sti
        ret
