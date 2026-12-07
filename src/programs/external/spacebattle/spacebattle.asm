; =============================================================================
; SPACE BATTLE (round 1) for TKx86 - an External Program (P)
; Reference: "GIVERS" by Bugtarou, Micom BASIC Magazine (Maikon BASIC Magazine), March 1989
;   (PC-8001 / mkII / 8801 / SR). The program is written anew for x86; the shapes, the move
;   patterns and the round-1 script are taken from that listing.
;   If the author or rights holder asks, this program will be withdrawn.
;
; Build : nasm -f bin spacebattle.asm -o spacebattle.bin   (cpu 8086, org 0)
;         (g_map.inc, g_glyph.inc, g_chars.bin, g_pats.bin, g_r1.bin in the same folder)
; Run   : TKx86 loads it to 5000:0000, CS = DS = ES = SS = 5000, SP = 0.
;         Esc = back to TKx86 (INT 20h). Ctrl+Break also goes back (TKx86 does it).
; Screen: BIOS mode 01h (40 x 25). 19 chars of the font are redrawn (PC-8001 blocks,
;         triangles, a big dot). TKx86 sets mode 03h again when the program ends.
; Keys  : own INT 09h only (a "pressed" bit per key; the BIOS handler is not called, so the
;         program does Ctrl+Break = INT 1Bh and Ctrl+Alt+Del itself). Arrows = move
;         (2 at once = diagonal), Space = shoot.
; Time  : PIT 0 at 291 Hz (own INT 08h, the BIOS one still runs 18.2 times a second).
;         1 frame = FRAME_TICKS ticks. TKx86 sets the PIT back when the program ends.
; 2026-12-02: the title (no "TKx86 External Program", "Push [Enter] to start", "[Esc] to quit"),
;         "Push [Enter]" at the end, "to quit" on the panel. Space: a press is remembered (kdown),
;         so a short tap shoots too (before, a tap shorter than one frame was missed).
; =============================================================================
cpu 8086
[BITS 16]
[ORG 0]

FRAME_TICKS     equ 10          ; 10 / 291 Hz = 34 ms per frame (the game speed; the original: about 20 ms)
PIT_DIV         equ 4096        ; 1,193,182 / 4096 = 291.3 Hz
CHAIN_N         equ 16          ; every 16th tick the BIOS timer runs (18.2 / s)
VRAM            equ 0xB800

K_UP            equ 0x01
K_DN            equ 0x02
K_LF            equ 0x04
K_RT            equ 0x08
K_SP            equ 0x10
K_ESC           equ 0x20
K_ENT           equ 0x40

NSLOT           equ 35          ; objects (8 bytes each), as in the original (E230-E347)
NSHOT           equ 7           ; shots (4 bytes each): 0-2 ship, 3-4 left unit, 5-6 right unit

; slot bytes
S_T             equ 0           ; type
S_C             equ 1           ; frame counter (moves when it reaches 0)
S_Y             equ 2
S_X             equ 3
S_HP            equ 4           ; hit points (FE = dead, FF = cannot be destroyed)
S_P             equ 5           ; pattern pointer (word) / direction (byte)
S_6             equ 6
S_7             equ 7

%define SH(a)   (shapes + (a) - 0xC400)
%define PT(a)   (pats + (a) - 0xC900)

; =============================================================================
start:
    mov ax, cs
    mov ds, ax
    cld
    mov ax, 0x0001              ; 40 x 25 text
    int 0x10
    mov ah, 0x01                ; no cursor
    mov cx, 0x2607
    int 0x10
    call font_load
    mov ax, VRAM
    mov es, ax                  ; ES = VRAM from now on
    call hook
.title:
    call title
    jc .quit
    call game
    jmp .title
.quit:
    call snd_off
    call unhook
    int 0x20

; ---------------------------------------------------------------- interrupts
hook:
    push es
    xor ax, ax
    mov es, ax
    cli
    mov ax, [es:0x08 * 4]
    mov [old8], ax
    mov ax, [es:0x08 * 4 + 2]
    mov [old8 + 2], ax
    mov ax, [es:0x09 * 4]
    mov [old9], ax
    mov ax, [es:0x09 * 4 + 2]
    mov [old9 + 2], ax
    mov word [es:0x08 * 4], tm_isr
    mov [es:0x08 * 4 + 2], cs
    mov word [es:0x09 * 4], kb_isr
    mov [es:0x09 * 4 + 2], cs
    mov al, 0x36                ; PIT 0, mode 3
    out 0x43, al
    mov ax, PIT_DIV
    out 0x40, al
    mov al, ah
    out 0x40, al
    sti
    pop es
    ret

unhook:
    push es
    xor ax, ax
    mov es, ax
    cli
    mov al, 0x36                ; PIT 0 back to 18.2 / s
    out 0x43, al
    xor al, al
    out 0x40, al
    out 0x40, al
    mov ax, [old8]
    mov [es:0x08 * 4], ax
    mov ax, [old8 + 2]
    mov [es:0x08 * 4 + 2], ax
    mov ax, [old9]
    mov [es:0x09 * 4], ax
    mov ax, [old9 + 2]
    mov [es:0x09 * 4 + 2], ax
    sti
    pop es
    ret

tm_isr:                         ; INT 08h at 291 Hz
    inc word [cs:ticks]
    dec byte [cs:chain]
    jz .bios
    push ax
    mov al, 0x20
    out 0x20, al
    pop ax
    iret
.bios:
    mov byte [cs:chain], CHAIN_N
    jmp far [cs:old8]

kb_isr:                         ; INT 09h: the keyboard is read here only (no BIOS handler:
    push ax                     ;   on the Acer the byte after E0 was taken by the BIOS)
    push bx
    in al, 0x60
    cmp al, 0xE0                ; prefix of the arrow keys: nothing to do
    je .eoi
    mov ah, al
    and al, 0x7F
    mov bl, 1                   ; Ctrl / Alt: kept for Ctrl+Break and Ctrl+Alt+Del
    cmp al, 0x1D
    je .mod
    mov bl, 2
    cmp al, 0x38
    je .mod
    test ah, 0x80
    jnz .k
    cmp al, 0x46                ; Ctrl+Break: back to TKx86 (its INT 1Bh sends the EOI)
    jne .del
    test byte [cs:kmod], 1
    jz .k
    in al, 0x61
    and al, 0xFC
    out 0x61, al
    pop bx
    pop ax
    int 0x1B
.del:
    cmp al, 0x53                ; Ctrl+Alt+Del: restart
    jne .k
    cmp byte [cs:kmod], 3
    jne .k
    jmp 0xFFFF:0x0000
.mod:
    test ah, 0x80
    jnz .mr
    or [cs:kmod], bl
    jmp .eoi
.mr:
    not bl
    and [cs:kmod], bl
    jmp .eoi
.k:
    mov bl, K_UP
    cmp al, 0x48
    je .set
    mov bl, K_DN
    cmp al, 0x50
    je .set
    mov bl, K_LF
    cmp al, 0x4B
    je .set
    mov bl, K_RT
    cmp al, 0x4D
    je .set
    mov bl, K_SP
    cmp al, 0x39
    je .set
    mov bl, K_ESC
    cmp al, 0x01
    je .set
    mov bl, K_ENT
    cmp al, 0x1C
    jne .eoi
.set:
    test ah, 0x80
    jnz .rel
    test [cs:keys], bl          ; a new press (not the key repeat while it is held):
    jnz .held                   ;   remembered in kdown until the game takes it
    or [cs:kdown], bl
.held:
    or [cs:keys], bl
    jmp .eoi
.rel:
    not bl
    and [cs:keys], bl
.eoi:
    mov al, 0x20
    out 0x20, al
    pop bx
    pop ax
    iret

kb_drain:                       ; the BIOS key buffer is not used: empty it
    push ax
.l:
    mov ah, 0x01
    int 0x16
    jz .r
    xor ah, ah
    int 0x16
    jmp .l
.r:
    pop ax
    ret

; ---------------------------------------------------------------- time, sound
frame_start:                    ; the next frame begins now
    mov ax, [ticks]
    add ax, FRAME_TICKS
    mov [next_frame], ax
    ret

frame_wait:                     ; wait for the end of this frame
    call kb_drain
    mov ax, [ticks]
    sub ax, [next_frame]
    js frame_wait
    cmp ax, FRAME_TICKS         ; far behind (a beep): no catching up
    jb .ok
    mov ax, [ticks]
    mov [next_frame], ax
.ok:
    add word [next_frame], FRAME_TICKS
    ret

wait_t:                         ; CX = ticks to wait
    mov bx, [ticks]
.l:
    call kb_drain
    mov ax, [ticks]
    sub ax, bx
    cmp ax, cx
    jb .l
    ret

beep:                           ; BL = tone (as the original: bigger = lower, longer). It waits.
    push ax
    push bx
    push cx
    push dx
    xor bh, bh
    add bx, 4
    mov ax, bx
    mov cx, 20
    mul cx                      ; divisor = (B + 4) * 20
    push ax
    mov al, 0xB6
    out 0x43, al
    pop ax
    out 0x42, al
    mov al, ah
    out 0x42, al
    in al, 0x61
    or al, 3
    out 0x61, al
    mov cx, bx                  ; length = (B + 4) / 2 + 1 ticks
    shr cx, 1
    inc cx
    call wait_t
    call snd_off
    pop dx
    pop cx
    pop bx
    pop ax
    ret

snd_off:
    push ax
    in al, 0x61
    and al, 0xFC
    out 0x61, al
    pop ax
    ret

rnd_next:                       ; rnd = 0-255, new each frame
    mov ax, [seed]
    mov dx, 25173
    mul dx
    add ax, 13849
    mov [seed], ax
    mov [rnd], ah
    ret

; ---------------------------------------------------------------- screen
font_load:                      ; the 19 own chars (ES:BP = 16 bytes each)
    push es
    push cs
    pop es
    mov si, glyphs
.l:
    lodsb
    or al, al
    jz .d
    mov dl, al
    xor dh, dh
    mov bp, si
    push si
    mov ax, 0x1100
    mov bx, 0x1000
    mov cx, 1
    int 0x10
    pop si
    add si, 16
    jmp .l
.d:
    pop es
    ret

cls:
    xor di, di
    mov ax, 0x0720
    mov cx, 40 * 25
    rep stosw
    ret

cell:                           ; DH = row, DL = col (signed), AL = PC-8001 code, AH = colour
    cmp dh, 24                  ; outside the screen (or the panel): nothing
    ja .r
    cmp dl, 28
    ja .r
    push ax
    push bx
    push di
    mov bx, pc_map
    xlat
    mov bx, ax
    mov al, 40
    mul dh
    add al, dl
    adc ah, 0
    shl ax, 1
    mov di, ax
    mov [es:di], bx
    pop di
    pop bx
    pop ax
.r:
    ret

shp_draw:                       ; SI = shape, DH = y, DL = x, AH = colour
    push bp
    xor bp, bp
    jmp shp_op
shp_erase:                      ; SI = shape (only its size), DH = y, DL = x
    push bp
    mov bp, 1
shp_op:
    push ax
    push bx
    push cx
    push dx
    push si
    mov cl, [si]                ; rows
    mov ch, [si + 1]            ; columns
    add si, 2
    or bp, bp
    jz .r
    mov ah, 0x07
.r:
    push dx
    mov bl, ch
.c:
    lodsb
    or bp, bp
    jz .p
    mov al, ' '
.p:
    call cell
    inc dl
    dec bl
    jnz .c
    pop dx
    inc dh
    dec cl
    jnz .r
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    pop bp
    ret

puts:                           ; SI = text (CP437, 0 at the end), DH = row, DL = col, AH = colour
    push ax
    push di
    push ax
    mov al, 40
    mul dh
    add al, dl
    adc ah, 0
    shl ax, 1
    mov di, ax
    pop ax
.l:
    lodsb
    or al, al
    jz .e
    stosw
    jmp .l
.e:
    pop di
    pop ax
    ret

col_of:                         ; AL = PC-8001 attribute -> AH = VGA colour
    push bx
    mov bl, al
    mov cl, 5
    shr bl, cl
    xor bh, bh
    mov ah, [pc_col + bx]
    pop bx
    ret

; ---------------------------------------------------------------- title
title:                          ; CF = 1: Esc
    call cls
    mov si, s_logo
    mov dx, (7 << 8) | 8
    mov ah, 0x0C
    call puts
    mov byte [tl_i], 1
.step:
    mov al, 31                  ; LEFT$(text, i) at col 31 - i, row 12 (at the end: col 9, centred)
    sub al, [tl_i]
    mov dl, al
    mov dh, 12
    mov si, s_prog
    mov cl, [tl_i]
    xor ch, ch
    mov di, tl_buf
.cp:
    lodsb
    mov [di], al
    inc di
    loop .cp
    mov byte [di], 0
    mov si, tl_buf
    mov ah, 0x0F
    call puts
    mov bl, 4                   ; BEEP 1 : BEEP 0
    call beep
    mov cx, 12
    call wait_t
    test byte [keys], K_ESC
    jnz .esc
    inc byte [tl_i]
    cmp byte [tl_i], 22
    jbe .step
    mov si, s_hit               ; "Push [Enter] to start": row 18, centred, yellow
    mov dx, (18 << 8) | 9
    mov ah, 0x0E
    call puts
    mov si, s_esc               ; "[Esc] to quit": row 20, centred
    mov dx, (20 << 8) | 13
    mov ah, 0x07
    call puts
.rel:                           ; Enter must be up first
    call kb_drain
    test byte [keys], K_ENT
    jnz .rel
.w:
    call kb_drain
    test byte [keys], K_ESC
    jnz .esc
    test byte [keys], K_ENT
    jz .w
    mov ax, [ticks]
    mov [seed], ax
    clc
    ret
.esc:
    stc
    ret

; ---------------------------------------------------------------- the game
game:
    call cls
    call panel
    mov byte [lives], 8         ; (the original: 3)
    call show_lives
    push es                     ; all the state = 0
    push ds
    pop es
    mov di, st_begin
    mov cx, st_end - st_begin
    xor al, al
    rep stosb
    pop es
    mov word [scr_ptr], r1_script
%ifdef TESTBOSS
    mov word [scr_ptr], r1_script + 0x121
%endif
    mov byte [sd], 4
    mov byte [sdcnt], 4
    call ply_reset
    mov byte [kdown], 0         ; a Space pressed on the title does not shoot
%ifdef TESTOPT
    mov byte [opt_l], 1
    mov byte [opt_r], 2
%endif
    call frame_start
.f:
    test byte [keys], K_ESC
    jz .ne
    jmp esc_out
.ne:
    call fire_chk               ; D78D
    dec byte [sdcnt]            ; the ship moves every sd frames
    jnz .nm
    call ply_move
    call opt_move
    mov al, [sd]
    mov [sdcnt], al
.nm:
    call world                  ; shots, script, objects
    call frame_wait
    cmp byte [dead], 1
    je .died
    cmp byte [dead], 2
    je .clear
    jmp .f
.died:
    call die_boom               ; DF3E
    dec byte [lives]
    call show_lives
    cmp byte [lives], 0
    je .over
    mov byte [sd], 4            ; BASIC 410: speed and units lost, the ship again
    mov byte [sdcnt], 4
    mov byte [opt_l], 0
    mov byte [opt_r], 0
    mov byte [dead], 0
    call ply_reset
    mov byte [inv], 90          ; about 3 s (the original: 80 frames)
    jmp .f
.over:
    mov cx, 120                 ; the world goes on for a while: GAME OVER
.o:
    push cx
    call world
    mov si, s_over
    mov dx, (9 << 8) | 10
    mov ah, 0x0C
    call puts
    call frame_wait
    pop cx
    test byte [keys], K_ESC
    jnz esc_out
    loop .o
    ret
.clear:                         ; the boss is down: explosions, then the message
    call debris
    mov cx, 100
.c:
    push cx
    call world
    call frame_wait
    pop cx
    test byte [keys], K_ESC
    jz .c2
    jmp esc_out
.c2:
    loop .c
    jmp ending

ending:                         ; the field is cleared, the lines come one letter at a time
    mov dh, 0
.cr:
    mov di, 0                   ; rows 0-24, cols 0-28 blank
    mov al, 40
    mul dh
    shl ax, 1
    mov di, ax
    mov cx, 29
    mov ax, 0x0720
    rep stosw
    inc dh
    cmp dh, 25
    jb .cr
    mov cx, 291
    call wait_t
    mov si, end_txt
.line:
    lodsb                       ; row (0FFh = end)
    cmp al, 0xFF
    je .done
    mov dh, al
    lodsb
    mov dl, al                  ; col
    lodsb
    mov bh, al                  ; colour
.ch:
    lodsb
    or al, al
    jz .ln
    push si
    mov [end_c], al
    mov byte [end_c + 1], 0
    mov si, end_c
    mov ah, bh
    call puts
    pop si
    cmp byte [end_c], ' '
    je .sp
    push bx
    mov bl, 4                   ; a click for each letter
    call beep
    pop bx
.sp:
    inc dl
    push bx
    mov cx, 20
    call wait_t                 ; (it uses BX)
    pop bx
    test byte [keys], K_ESC
    jnz esc_out
    jmp .ch
.ln:
    mov cx, 120                 ; a pause after each line
    call wait_t
    jmp .line
.done:
.rel:                           ; Enter: back to the title
    call kb_drain
    test byte [keys], K_ENT
    jnz .rel
.w:
    call kb_drain
    test byte [keys], K_ESC
    jnz esc_out
    test byte [keys], K_ENT
    jz .w
    ret

esc_out:                        ; Esc: straight back to TKx86
    call snd_off
    call unhook
    int 0x20

ply_reset:                      ; GOSUB 600: the ship at x 13, y 21
    mov byte [ply_y], 21
    mov byte [ply_x], 13
    mov byte [optl_x], 13
    mov byte [optr_x], 13
    ret

world:                          ; one frame without the ship's own moves (D01A ..)
    call shots
    call rnd_next               ; D0E0
    call script                 ; D036
    call objects                ; D192
%ifdef TESTBOSS
    mov byte [inv], 200
%endif
    cmp byte [inv], 0           ; DF78
    je .r
    dec byte [inv]
    mov si, SH(0xC400)
    mov dx, [ply_y]
    xchg dh, dl
    mov ah, 0x0C                ; red while it cannot be hit
    call shp_draw
    cmp byte [dead], 2
    je .r
    mov byte [dead], 0
.r:
    ret

; ---------------------------------------------------------------- panel
panel:
    mov si, s_ptop
    mov dx, (0 << 8) | 29
    mov ah, 0x0F
    call puts
    mov dh, 1
.l:
    mov si, s_pmid
    mov dl, 29
    call puts
    inc dh
    cmp dh, 23
    jb .l
    mov si, s_pbot
    call puts
    mov si, s_pname
    mov dx, (3 << 8) | 30
    mov ah, 0x0C
    call puts
    mov si, s_pname2
    mov dh, 4
    call puts
    mov si, s_pby1
    mov dx, (21 << 8) | 30
    mov ah, 0x07
    call puts
    mov si, s_pby2
    mov dh, 22
    call puts
    mov si, s_pq
    mov dx, (14 << 8) | 30
    mov ah, 0x0B
    call puts
    mov si, s_pround
    mov dx, (18 << 8) | 30
    mov ah, 0x0A
    call puts
    ret

show_lives:                     ; ships left (lives - 1) at row 16
    mov di, (16 * 40 + 30) * 2
    mov cx, 8
    mov ax, 0x0720
    rep stosw
    mov di, (16 * 40 + 30) * 2
    mov cl, [lives]
    xor ch, ch
    jcxz .r
    dec cx
    jcxz .r
    mov ax, 0x0E1E
    rep stosw
.r:
    ret

; ---------------------------------------------------------------- the ship
fire_chk:                       ; D78D / D660: Space pressed (once per press)
    test byte [kdown], K_SP     ; pressed since the last look (a short tap too)
    jz .r
    and byte [kdown], 0xFF ^ K_SP
    mov si, shot_tbl            ; the ship: 3 shots at most
    mov cx, 3
.f:
    cmp byte [si], 0
    je .got
    add si, 4
    loop .f
    jmp .opt
.got:
    mov byte [si], 1
    mov al, [ply_y]
    mov [si + 1], al
    mov al, [ply_x]
    mov [si + 2], al
.opt:
    mov al, [opt_l]             ; the units shoot too (D6FB)
    mov si, shot_tbl + 3 * 4
    mov dx, [optl_y]
    call opt_fire
    mov al, [opt_r]
    mov si, shot_tbl + 5 * 4
    mov dx, [optr_y]
    call opt_fire
.r:
    ret

opt_fire:                       ; AL = unit kind (0 none, 1 MAB, 2 MAL), SI = its 2 shots, DL = y, DH = x
    or al, al
    jz .r
    mov bl, al
    mov cl, 3                   ; MAB: 2 shots, MAL: 1
    sub cl, al
    xor ch, ch
.l:
    cmp byte [si], 0
    je .got
    add si, 4
    loop .l
.r:
    ret
.got:
    inc bl
    mov [si], bl                ; 2 = MAB, 3 = MAL (head)
    mov [si + 1], dl
    mov [si + 2], dh
    mov [si + 3], dl            ; MAL: the tail
    ret

ply_move:                       ; D100: arrows, then the ship is drawn (light blue)
    mov dh, [ply_y]
    mov dl, [ply_x]
    mov bx, dx
    mov al, [keys]
    test al, K_LF
    jz .n1
    cmp dl, 1
    je .n1
    dec dl
.n1:
    test al, K_RT
    jz .n2
    cmp dl, 25
    je .n2
    inc dl
.n2:
    test al, K_UP
    jz .n3
    cmp dh, 5
    je .n3
    dec dh
.n3:
    test al, K_DN
    jz .n4
    cmp dh, 21
    je .n4
    inc dh
.n4:
    mov si, SH(0xC400)
    cmp dx, bx
    je .draw
    push dx
    mov dx, bx
    call shp_erase
    pop dx
    mov [ply_y], dh
    mov [ply_x], dl
.draw:
    mov ah, 0x0B
    jmp shp_draw

opt_move:                       ; D680: the units beside the ship (left x-3, right x+4, y+1)
    mov al, [opt_l]
    mov bx, optl_y
    mov cl, -3
    call .one
    mov al, [opt_r]
    mov bx, optr_y
    mov cl, 4
.one:
    or al, al
    jz .r
    mov si, SH(0xC40B)          ; MAB: white
    mov ah, 0x0F
    cmp al, 1
    je .s
    mov si, SH(0xC411)          ; MAL: blue
    mov ah, 0x09
.s:
    mov dh, [bx]
    mov dl, [bx + 1]
    call shp_erase
    mov dh, [ply_y]
    inc dh
    mov dl, [ply_x]
    add dl, cl
    cmp dl, 1
    jge .a
    mov dl, 1
.a:
    cmp dl, 26
    jle .b
    mov dl, 26
.b:
    mov [bx], dh
    mov [bx + 1], dl
    jmp shp_draw
.r:
    ret

; ---------------------------------------------------------------- shots
shots:                          ; the 7 shots move every frame
    mov si, shot_tbl
    mov cx, NSHOT
.l:
    push cx
    push si
    mov al, [si]
    or al, al
    jz .n
    cmp al, 1
    je .s1
    cmp al, 2
    je .s2
    cmp al, 3
    je .s3
    call shot_tail
    jmp .n
.s1:
    mov bx, SH(0xC422)          ; twin shot, white, power 1
    mov ah, 0x0F
    mov cl, 1
    call shot_fly
    jmp .n
.s2:
    mov bx, SH(0xC427)          ; MAB, yellow, power 3
    mov ah, 0x0E
    mov cl, 3
    call shot_fly
    jmp .n
.s3:
    call shot_head
.n:
    pop si
    pop cx
    add si, 4
    loop .l
    ret

shot_fly:                       ; SI = shot, BX = shape, AH = colour, CL = power
    mov [sf_shp], bx
    mov [sf_col], ah
    mov [sf_pw], cl
    mov dh, [si + 1]
    mov dl, [si + 2]
    push si
    mov si, bx
    call shp_erase
    pop si
    sub dh, 2                   ; 2 rows a frame
    jns .in
    mov byte [si], 0            ; out at the top
    ret
.in:
    mov [si + 1], dh
    mov al, dh                  ; rows y .. y+1
    mov ah, dh
    inc ah
    mov bl, dl                  ; columns x .. x+2 (MAB: x .. x+1)
    mov bh, dl
    add bh, 2
    cmp byte [si], 2
    jne .h
    dec bh
.h:
    mov cl, [sf_pw]
    mov ch, 0                   ; stops at the first hit
    call hit_scan
    cmp byte [si], 0
    je .r
    mov dh, [si + 1]
    mov dl, [si + 2]
    push si
    mov si, [sf_shp]
    mov ah, [sf_col]
    call shp_draw
    pop si
.r:
    ret

shot_head:                      ; MAL head: the beam grows 2 rows a frame (red), then the tail goes
    mov dh, [si + 1]
    mov dl, [si + 2]
    sub dh, 2
    js .top
    mov [si + 1], dh
    push si
    mov si, SH(0xC42D)
    mov ah, 0x0C
    call shp_draw
    pop si
    jmp shot_beamhit
.top:
    mov byte [si], 4            ; the head is at the top: the tail now
    jmp shot_beamhit

shot_tail:                      ; MAL tail: the beam goes away from below, 2 rows a frame
    mov dh, [si + 3]
    sub dh, 2
    cmp dh, [si + 1]
    jl .end
    mov [si + 3], dh
    mov dl, [si + 2]
    push si
    mov si, SH(0xC42D)
    call shp_erase
    pop si
    jmp shot_beamhit
.end:
    mov byte [si], 0
    ret

shot_beamhit:                   ; the whole beam: rows head .. tail+1, columns x .. x+1
    mov al, [si + 1]
    mov ah, [si + 3]
    inc ah
    mov bl, [si + 2]
    mov bh, bl
    inc bh
    mov cl, 1
    mov ch, 1                   ; goes through
    jmp hit_scan

hit_scan:                       ; SI = shot. AL..AH rows, BL..BH columns, CL = power, CH = 1: goes through
    push si                     ; D79A: the first 20 objects
    mov [hs_shot], si
    mov [hs_r0], ax
    mov [hs_c0], bx
    mov [hs_pw], cx
    mov si, slots
    mov cx, 20
.l:
    push cx
    mov al, [si + S_T]
    or al, al
    jz .n
    cmp byte [si + S_HP], 0xFE
    je .n
    mov dx, 0x0303              ; 3 x 3
    cmp al, 0x0D                ; a rock: 5 x 5
    jne .t0
    mov dx, 0x0505
    jmp .box
.t0:
    cmp al, 0x0F                ; the boss: 7 rows x 12
    jne .t
    mov dx, 0x070C
    jmp .box
.t:
    cmp al, 9                   ; bullets, explosions, items: no
    jae .n
.box:
    mov al, [si + S_Y]          ; rows: r0 <= y+h-1 and r1 >= y
    mov ah, al
    add ah, dh
    dec ah
    cmp [hs_r0], ah
    jg .n
    cmp [hs_r1], al
    jl .n
    mov al, [si + S_X]
    mov ah, al
    add ah, dl
    dec ah
    cmp [hs_c0], ah
    jg .n
    cmp [hs_c1], al
    jl .n
    call hs_hit
    cmp byte [hs_go], 0
    jne .n
    pop cx
    jmp .r                      ; a normal shot: one hit only
.n:
    pop cx
    add si, 8
    loop .l
.r:
    pop si
    ret

hs_hit:                         ; SI = the object that was hit
    cmp byte [si + S_T], 0x0F
    jne .nb
    jmp hs_boss
.nb:
    mov di, [hs_shot]
    cmp byte [hs_go], 0
    jne .k
    mov byte [di], 0            ; the shot is gone (MAL goes on)
.k:
    mov al, [si + S_HP]
    cmp al, 0xFF
    je .r                       ; a rock
    sub al, [hs_pw]
    mov [si + S_HP], al
    cmp al, 1
    jb .kill
    cmp al, 0xFE
    jae .kill
    mov bl, 2                   ; hit, not yet down
    jmp beep
.kill:
    jmp kill
.r:
    ret

hs_boss:                        ; DCBA: any shot on the boss is gone; only its centre counts
    mov di, [hs_shot]
    mov byte [di], 0
    mov al, [si + S_Y]          ; the centre: rows y+5 .. y+6, columns x+5 .. x+6
    add al, 5
    mov ah, al
    inc ah
    cmp [hs_r0], ah
    jg .miss
    cmp [hs_r1], al
    jl .miss
    mov al, [si + S_X]
    add al, 5
    mov ah, al
    inc ah
    cmp [hs_c0], ah
    jg .miss
    cmp [hs_c1], al
    jl .miss
    mov dh, [si + S_Y]          ; the centre was hit: the boss turns red for a moment
    mov dl, [si + S_X]
    push si
    mov si, SH(0xC549)
    mov ah, 0x0C
    call shp_draw
    pop si
    mov al, [si + S_HP]
    cmp al, 0xFF
    je .r                       ; still coming down
    sub al, [hs_pw]
    mov [si + S_HP], al
    cmp al, 1
    jb .kill
    cmp al, 0xFE
    jae .kill
    mov bl, 2
    jmp beep
.miss:
    mov bl, 6                   ; it hit the armour
    jmp beep
.kill:
    mov byte [si + S_HP], 0xFE
    mov dh, [si + S_Y]
    mov dl, [si + S_X]
    mov [boss_y], dh
    mov [boss_x], dl
    push si
    mov si, SH(0xC549)
    call shp_erase
    pop si
    mov byte [si + S_T], 0x0B
    mov byte [si + S_C], 2
    mov byte [si + S_P], 4
    mov byte [dead], 2          ; DD13: the round is clear
.r:
    ret

debris:                         ; BASIC 120: explosions over the place of the boss (10 x 4)
    mov si, slots + 10 * 8
    mov cx, 22
.l:
    cmp byte [si], 0
    jne .n
    push cx
    call rnd_next
    mov al, [rnd]
    and al, 3
    add al, [boss_y]
    mov [si + S_Y], al
    call rnd_next
    mov al, [rnd]
    xor ah, ah
    mov bl, 10
    div bl
    add ah, [boss_x]
    mov [si + S_X], ah
    mov byte [si + S_T], 0x0B
    mov byte [si + S_C], 2
    mov byte [si + S_HP], 0xFE
    mov byte [si + S_P], 4
    pop cx
.n:
    add si, 8
    loop .l
    ret

kill:                           ; SI = object: gone (D87E). A capsule (type 8) becomes an item
    mov byte [si + S_HP], 0xFE
    mov dh, [si + S_Y]
    mov dl, [si + S_X]
    push si
    mov si, SH(0xC48E)          ; 3 x 3
    call shp_erase
    pop si
    mov byte [si + S_C], 2
    cmp byte [si + S_T], 8
    je .item
    mov byte [si + S_T], 0x0B   ; explosion
    mov byte [si + S_P], 4
    ret
.item:
    mov byte [si + S_T], 0x0C
    mov al, [si + S_6]
    mov [si + S_7], al          ; the kind
    mov word [si + S_P], PT(0xCA02)
    ret

; ---------------------------------------------------------------- script (D060)
script:
    call .one
.fe:
    mov si, [scr_ptr]
    cmp byte [si], 0xFE         ; FE: the next one in the same frame
    jne .r
    inc word [scr_ptr]
    call .one
    jmp .fe
.r:
    ret
.one:
    mov si, [scr_ptr]
    cmp byte [si], 0xFF
    je .r
    cmp byte [wait_n], 0
    je .go
    dec byte [wait_n]
    ret
.go:
    mov al, [si]
    cmp al, 0x0B                ; 0B = the boss (it has its own object, no free one needed)
    jae .boss
    mov di, slots               ; a free object among the first 18
    mov cx, 18
.f:
    cmp byte [di], 0
    je .free
    add di, 8
    loop .f
    ret                         ; all in use: try again next frame
.free:
    or al, al
    jnz .sp
    mov al, [si + 1]            ; 00 n: wait n frames
    mov [wait_n], al
    add word [scr_ptr], 2
    ret
.sp:
    mov bl, al
    xor bh, bh
    shl bx, 1
    jmp [spawn_tbl + bx - 2]
.boss:
    jne .skip                   ; (0C- : not in round 1)
    mov di, slots + 18 * 8      ; DC5D: object 18, x 9, y -16, down, cannot be hit yet
    mov byte [di + S_T], 0x0F
    mov byte [di + S_C], 4
    mov byte [di + S_Y], -16
    mov byte [di + S_X], 9
    mov byte [di + S_HP], 0xFF
    mov byte [di + S_P], 5
    mov byte [di + S_6], 0x0E
    mov byte [di + S_7], 0
.skip:
    inc word [scr_ptr]
    ret

spawn_tbl:
    dw sp1, sp2, sp_skip2, sp4, sp_skip3, sp_skip1, sp7, sp8, sp9, sp_skip3

; DI = the free object, SI = the script. Each one moves scr_ptr.
sp_skip1:
    inc word [scr_ptr]
    ret
sp_skip2:
    add word [scr_ptr], 2
    ret
sp_skip3:
    add word [scr_ptr], 3
    ret

sp1:                            ; 01 x: zigzag (pattern 1; from the right: its second half)
    mov al, [si + 1]
    mov byte [di + S_T], 1
    mov byte [di + S_C], 3
    mov byte [di + S_Y], 0
    mov [di + S_X], al
    mov byte [di + S_HP], 1
    mov word [di + S_P], PT(0xC900)
    cmp al, 15
    jb .k
    mov word [di + S_P], PT(0xC915)
.k:
    add word [scr_ptr], 2
    ret

sp2:                            ; 02 x b: an arc (pattern 2 / 3); b = 1: shoots once
    mov al, [si + 1]
    mov byte [di + S_T], 2
    mov byte [di + S_C], 2
    mov byte [di + S_Y], 0
    mov [di + S_X], al
    mov byte [di + S_HP], 1
    mov word [di + S_P], PT(0xC92D)
    cmp al, 15
    jb .k
    mov word [di + S_P], PT(0xC95A)
.k:
    mov al, [si + 2]
    mov [di + S_7], al
    add word [scr_ptr], 3
    ret

sp4:                            ; 04 x: from the bottom, up
    mov al, [si + 1]
    mov byte [di + S_T], 4
    mov byte [di + S_C], 2
    mov byte [di + S_Y], 25
    mov [di + S_X], al
    mov byte [di + S_HP], 1
    mov byte [di + S_P], 1
    add word [scr_ptr], 2
    ret

sp7:                            ; 07 x: slow, down, shoots now and then
    mov al, [si + 1]
    mov byte [di + S_T], 7
    mov byte [di + S_C], 8
    mov byte [di + S_Y], 0
    mov [di + S_X], al
    mov byte [di + S_HP], 4
    mov byte [di + S_P], 5
    add word [scr_ptr], 2
    ret

sp8:                            ; 08 x k: the capsule (PUP); k = the item inside
    mov al, [si + 1]
    mov byte [di + S_T], 8
    mov byte [di + S_C], 8
    mov byte [di + S_Y], 0
    mov [di + S_X], al
    mov byte [di + S_HP], 1
    mov byte [di + S_P], 5
    mov al, [si + 2]
    mov [di + S_6], al
    add word [scr_ptr], 3
    ret

sp9:                            ; 09 x s: a rock (5 x 5), down every s frames, cannot be shot
    mov al, [si + 1]
    mov byte [di + S_T], 0x0D
    mov byte [di + S_Y], -5
    mov [di + S_X], al
    mov byte [di + S_HP], 0xFF
    mov byte [di + S_P], 5
    mov byte [di + S_6], 1
    mov al, [si + 2]
    mov [di + S_7], al
    mov [di + S_C], al
    add word [scr_ptr], 3
    ret

; ---------------------------------------------------------------- objects (D192)
objects:
    mov si, slots
    mov cx, NSLOT
.l:
    push cx
    push si
    mov al, [si + S_T]
    or al, al
    jz .n
    call obj_one
.n:
    pop si
    pop cx
    add si, 8
    loop .l
    ret

obj_one:                        ; SI = object, AL = type
    cmp al, 0x0B
    jne .nx
    jmp ob_boom
.nx:
    cmp al, 0x0A                ; the boss beam moves every frame
    jne .ny
    jmp ob_beam
.ny:
    dec byte [si + S_C]
    jz .act
    jmp ob_touch                ; not its turn: only the touch test
.act:
    cmp al, 1
    je ob1
    cmp al, 2
    je ob2
    cmp al, 4
    je ob4
    cmp al, 7
    je ob7
    cmp al, 8
    je ob8
    cmp al, 9
    je ob9
    cmp al, 0x0C
    je ob_item
    cmp al, 0x0D
    je ob_rock
    cmp al, 0x0F
    jne .no
    jmp ob_boss
.no:
    mov byte [si + S_T], 0      ; (not in round 1)
    ret

ob1:
    mov byte [si + S_C], 3
    mov bx, SH(0xC433)
    mov ah, 0x0A                ; green
    jmp pat_go

ob2:
    mov byte [si + S_C], 2
    mov bx, SH(0xC43E)
    mov ah, 0x0D                ; magenta
    call pat_go
    jc .r
    cmp byte [si + S_7], 1      ; shoots once, at the ship's height
    jne .r
    mov al, [si + S_Y]
    cmp al, [ply_y]
    jb .r
    mov byte [si + S_7], 0
    jmp aim_fire
.r:
    ret

ob4:
    mov byte [si + S_C], 2
    mov bx, SH(0xC454)
    mov ah, 0x0C                ; red
    mov byte [bmode], 1
    call dir_go
    jc .r
    cmp byte [si + S_Y], 1      ; at the top: down to the middle
    jne .r
    mov byte [si + S_P], 4
    cmp byte [si + S_X], 14
    jb .r
    mov byte [si + S_P], 6
.r:
    ret

ob7:
    mov byte [si + S_C], 8
    mov bx, SH(0xC475)
    mov ah, 0x0C
    mov byte [bmode], 0
    call dir_go
    jc .r
    cmp byte [rnd], 6
    jae .r
    jmp aim_fire
.r:
    ret

ob8:
    mov byte [si + S_C], 8
    mov bx, SH(0xC417)
    mov ah, 0x0B                ; light blue
    mov byte [bmode], 0
    jmp dir_go

ob9:                            ; an enemy bullet
    mov al, [si + S_HP]
    mov [si + S_C], al
    mov bx, SH(0xC486)
    mov ah, 0x0A
    mov byte [bmode], 2
    jmp dir_go

ob_item:
    mov byte [si + S_C], 3
    mov bx, SH(0xC480)          ; 0 = speed (light blue)
    mov ah, 0x0B
    mov al, [si + S_7]
    cmp al, 1
    jb .g
    mov bx, SH(0xC40B)          ; 1 = MAB (white)
    mov ah, 0x0F
    je .g
    mov bx, SH(0xC411)          ; 2 = MAL (blue)
    mov ah, 0x09
.g:
    jmp pat_go

ob_rock:
    mov al, [si + S_7]
    mov [si + S_C], al
    mov bx, SH(0xC4BA)          ; it turns: 2 pictures
    cmp byte [si + S_6], 2
    jne .p
    mov bx, SH(0xC4D5)
.p:
    mov al, [si + S_6]
    and al, 1
    inc al
    mov [si + S_6], al
    mov ah, 0x0C
    mov byte [bmode], 1
    jmp dir_go

ob_boss:                        ; DBC2: the boss (7 x 12), one step every 4 frames
    mov byte [si + S_C], 4
    mov word [cur_shp], SH(0xC549)
    mov byte [cur_col], 0x0A    ; green
    cmp byte [si + S_Y], 0
    jl .desc
    mov al, [si + S_X]          ; left and right between x 1 and 16
    cmp al, 1
    jne .a
    mov byte [si + S_P], 3
.a:
    cmp al, 16
    jne .b
    mov byte [si + S_P], 7
.b:
    mov byte [bmode], 0
    call obj_erase
    mov al, [si + S_P]
    call step_dir
    jc .r
    dec byte [si + S_6]         ; 4 beams every 6 steps
    jnz .r
    mov byte [si + S_6], 6
    mov dx, 0x0503              ; DH = direction, DL = x offset
    call boss_beam
    mov dx, 0x0508
    call boss_beam
    mov dx, 0x0603
    call boss_beam
    mov dx, 0x0408
    jmp boss_beam
.desc:                          ; coming down from above
    mov byte [bmode], 1
    call obj_erase
    mov al, [si + S_P]
    call step_dir
    jc .r
    cmp byte [si + S_Y], 0
    jne .r
    mov byte [si + S_P], 3      ; in place: to the right, and now it can be hit (32)
    mov byte [si + S_HP], 0x10  ; (the original: 32)
%ifdef TESTBOSS
    mov byte [si + S_HP], 3
%endif
.r:
    ret

boss_beam:                      ; DC2B: SI = boss, DL = x offset, DH = direction
    mov di, slots + 20 * 8
    mov cx, 12
.f:
    cmp byte [di], 0
    je .got
    add di, 8
    loop .f
    ret
.got:
    mov byte [di + S_T], 0x0A
    mov al, [si + S_X]
    add al, dl
    mov [di + S_X], al
    mov byte [di + S_Y], 6
    mov [di + S_P], dh
    ret

ob_beam:                        ; D4D0: a beam (1 x 3), every frame
    mov bx, SH(0xC489)
    mov ah, 0x09                ; blue
    mov byte [bmode], 2
    jmp dir_go

ob_boom:                        ; explosion: 4 pictures, one every 2 frames (D590)
    dec byte [si + S_C]
    jz .a
    ret
.a:
    mov byte [si + S_C], 2
    mov dh, [si + S_Y]
    mov dl, [si + S_X]
    mov al, [si + S_P]
    or al, al
    jnz .d
    push si
    mov si, SH(0xC48E)
    call shp_erase
    pop si
    mov byte [si + S_T], 0
    ret
.d:
    mov bx, SH(0xC48E)
    cmp al, 4
    jae .s
    mov bx, SH(0xC499)
    cmp al, 3
    je .s
    mov bx, SH(0xC4A4)
    cmp al, 2
    je .s
    mov bx, SH(0xC4AF)
.s:
    dec byte [si + S_P]
    push si
    mov si, bx
    mov ah, 0x0E
    call shp_draw
    pop si
    ret

; move by the pattern (pointer at S_P), draw. CF = 1: it left the screen (gone)
pat_go:
    mov [cur_shp], bx
    mov [cur_col], ah
    mov byte [bmode], 0
    call obj_erase
    mov di, [si + S_P]
    mov al, [di]
    cmp al, 0x0F                ; F: go on at the address after it
    jne .d
    mov di, [di + 1]
    sub di, 0xC900
    add di, pats
    mov al, [di]
.d:
    inc di
    mov [si + S_P], di
    jmp step_dir

; move by the direction at S_P, draw. CF = 1: gone
dir_go:
    mov [cur_shp], bx
    mov [cur_col], ah
    call obj_erase
    mov al, [si + S_P]
step_dir:                       ; AL = direction 1-8 (1 = up, then clockwise)
    mov dh, [si + S_Y]
    mov dl, [si + S_X]
    xor ah, ah
    mov bx, ax
    shl bx, 1
    add dl, [dir_tbl + bx]
    add dh, [dir_tbl + bx + 1]
    cmp dl, 1                   ; the edges (D24E)
    jl .out
    mov al, 25
    cmp byte [bmode], 2
    jne .x
    mov al, 27
.x:
    cmp dl, al
    jg .out
    mov al, 23                  ; bottom
    mov ah, -1                  ; top
    cmp byte [bmode], 1
    jne .b2
    mov al, 26
    mov ah, -16
.b2:
    cmp byte [bmode], 2
    jne .b3
    mov al, 25
.b3:
    cmp dh, al
    je .out
    cmp dh, ah
    je .out
    mov [si + S_Y], dh
    mov [si + S_X], dl
    push si
    mov si, [cur_shp]
    mov ah, [cur_col]
    call shp_draw
    pop si
    call ob_touch
    clc
    ret
.out:
    mov byte [si + S_T], 0
    stc
    ret

obj_erase:                      ; SI = object, cur_shp = its shape
    mov dh, [si + S_Y]
    mov dl, [si + S_X]
    push si
    mov si, [cur_shp]
    call shp_erase
    pop si
    ret

ob_touch:                       ; D300: does it touch the ship? (the ship is 3 x 3)
    mov al, [si + S_T]
    or al, al
    jz .r
    mov cx, 0x0303
    cmp al, 9
    jne .a
    mov cx, 0x0101
.a:
    cmp al, 0x0C
    jne .b
    mov cx, 0x0202
.b:
    cmp al, 0x0D
    jne .b1
    mov cx, 0x0505
.b1:
    cmp al, 0x0A
    jne .b2
    mov cx, 0x0301              ; 1 wide, 3 high
.b2:
    cmp al, 0x0F
    jne .c
    mov cx, 0x070C              ; 12 wide, 7 high
.c:
    mov al, [ply_x]             ; ship x - its x: -2 .. w-1
    sub al, [si + S_X]
    cmp al, -2
    jl .r
    cmp al, cl
    jge .r
    mov al, [ply_y]
    sub al, [si + S_Y]
    cmp al, -2
    jl .r
    cmp al, ch
    jge .r
    cmp byte [si + S_T], 0x0C
    je get_item
    cmp byte [dead], 0
    jne .r
    mov byte [dead], 1
.r:
    ret

get_item:                       ; DA3B
    mov dh, [si + S_Y]
    mov dl, [si + S_X]
    push si
    mov si, SH(0xC40B)
    call shp_erase
    pop si
    mov byte [si + S_T], 0
    mov al, [si + S_7]
    or al, al
    jnz .unit
    cmp byte [sd], 2            ; speed up (3 steps: 4 -> 3 -> 2 -> 1)
    jb .r
    dec byte [sd]
    mov al, [sd]
    mov [sdcnt], al
    mov bl, 0x30
    jmp beep
.unit:                          ; a unit: left, right, left ...
    mov bx, opt_l
    cmp byte [opt_side], 1
    jne .s
    mov bx, opt_r
.s:
    mov [bx], al
    xor byte [opt_side], 1
    mov bl, 0x7F
    call beep
    mov bl, 0x43
    jmp beep
.r:
    ret

aim_fire:                       ; D52C: a bullet from SI, toward the ship (8 ways)
    mov di, slots + 20 * 8      ; bullets: objects 20-31
    mov cx, 12
.f:
    cmp byte [di], 0
    je .got
    add di, 8
    loop .f
    ret
.got:
    mov byte [di + S_T], 9
    mov byte [di + S_C], 5
    mov byte [di + S_HP], 5     ; frames per step
    mov dh, [si + S_Y]
    inc dh
    mov dl, [si + S_X]
    inc dl
    mov [di + S_Y], dh
    mov [di + S_X], dl
    mov bl, 3                   ; x: right 3 / left 7 / near: 3 with up 1 down 5
    mov bh, 2                   ; (BH = step for "below", CL = step for "above")
    mov cl, -2
    mov al, [ply_x]
    sub al, dl
    jl .lf
    cmp al, 2
    jb .y
    mov bh, 1                   ; right
    mov cl, -1
    jmp .y
.lf:
    cmp al, -3
    jge .y
    mov bl, 7                   ; left
    mov bh, -1
    mov cl, 1
.y:
    mov al, [ply_y]
    sub al, dh
    jl .up
    cmp al, 2
    jb .set
    add bl, bh
    jmp .set
.up:
    cmp al, -3
    jge .set
    add bl, cl
.set:
    mov [di + S_P], bl
    ret

die_boom:                       ; DF3E: the ship (and its units) explode
    mov di, slots + 32 * 8
    mov dh, [ply_y]
    mov dl, [ply_x]
    call .one
    cmp byte [opt_l], 0
    je .r1
    mov dx, [optl_y]
    xchg dh, dl
    call .one
.r1:
    cmp byte [opt_r], 0
    je .r
    mov dx, [optr_y]
    xchg dh, dl
    dec dl
.one:
    mov byte [di + S_T], 0x0B
    mov byte [di + S_C], 2
    mov [di + S_Y], dh
    mov [di + S_X], dl
    mov byte [di + S_HP], 0xFE
    mov byte [di + S_P], 4
    add di, 8
.r:
    ret

; ---------------------------------------------------------------- data
dir_tbl:                        ; dx, dy for direction 0-8
    db 0, 0,   0, -1,   1, -1,   1, 0,   1, 1,   0, 1,   -1, 1,   -1, 0,   -1, -1

pc_col:                         ; PC-8001 colour 0-7 -> VGA
    db 0x07, 0x09, 0x0C, 0x0D, 0x0A, 0x0B, 0x0E, 0x0F

pc_map:                         ; PC-8001 char -> CP437 (own chars in C7h-DEh and 01h)
%include "g_map.inc"

glyphs:                         ; code, 16 rows
%include "g_glyph.inc"

s_logo          db "S P A C E   B A T T L E", 0
s_prog          db "Arrow:move  Space:shot", 0     ; 22 chars (it slides in)
s_hit           db "Push [Enter] to start", 0
s_esc           db "[Esc] to quit", 0
s_over          db "GAME OVER", 0
end_txt:                        ; row, col, colour, text (in the field: cols 0-28)
    db 5, 4, 0x0F, "THE ENEMY MOTHERSHIP", 0
    db 7, 4, 0x0F, "HAS BEEN DESTROYED.", 0
    db 10, 5, 0x0F, "PEACE HAS RETURNED", 0
    db 12, 5, 0x0F, "TO THE GALAXY.", 0
    db 16, 9, 0x0E, "MISSION COMPLETE", 0
    db 18, 11, 0x0E, "THE  END", 0
    db 22, 8, 0x07, "Push [Enter]", 0
    db 0xFF
end_c           db 0, 0
s_ptop          db 0xDA, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xBF, 0
s_pmid          db 0xB3, "        ", 0xB3, 0
s_pbot          db 0xC0, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xD9, 0
s_pname         db " SPACE", 0
s_pname2        db " BATTLE", 0
s_pby1          db "[Esc]", 0
s_pby2          db " to quit", 0
s_pq            db "SHIPS", 0
s_pround        db "ROUND 1", 0

shapes:         incbin "g_chars.bin"        ; the shapes (as at &HC400)
pats:           incbin "g_pats.bin"         ; the move patterns (as at &HC900)
r1_script:      incbin "g_r1.bin"           ; the round 1 script (as at &HCB00)

old8            dd 0
old9            dd 0
ticks           dw 0
chain           db CHAIN_N
keys            db 0
kdown           db 0            ; keys pressed (new presses), taken by the game
kmod            db 0            ; 1 = Ctrl, 2 = Alt
next_frame      dw 0
seed            dw 1
rnd             db 0
tl_i            db 0
tl_buf          times 24 db 0
lives           db 0
cur_shp         dw 0
cur_col         db 0
bmode           db 0            ; edges: 0 normal, 1 wide (from below, rocks), 2 bullet
sf_shp          dw 0
sf_col          db 0
sf_pw           db 0
hs_shot         dw 0
hs_r0           db 0
hs_r1           db 0
hs_c0           db 0
hs_c1           db 0
hs_pw           db 0
hs_go           db 0
boss_y          db 0
boss_x          db 0

st_begin:                       ; the game state (all 0 at the start)
ply_y           db 0
ply_x           db 0
optl_y          db 0            ; left unit: y, x (E212)
optl_x          db 0
optr_y          db 0            ; right unit (E214)
optr_x          db 0
opt_l           db 0            ; E20C: 0 none, 1 MAB, 2 MAL
opt_r           db 0            ; E20D
opt_side        db 0            ; E21F
sd              db 0            ; E202: the ship moves every sd frames
sdcnt           db 0            ; E203
inv             db 0            ; E224: frames it cannot be hit
dead            db 0            ; E209: 1 hit, 2 round clear
scr_ptr         dw 0            ; E21B
wait_n          db 0            ; E21D
shot_tbl        times NSHOT * 4 db 0
slots           times NSLOT * 8 db 0
st_end:
