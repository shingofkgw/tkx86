; =====================================================================
;  KUNG FU FIGHTER  --  an External (P) sample program for TKx86
;
;  Loaded at 5000:0000, CS=DS=ES=SS=5000h, SP=0. Ends with INT 20h.
;  Screen : BIOS 40x25 text mode (01h). Fighters are drawn with
;           "quadrant" characters (2x2 blocks per character).
;  Keys   : Left/Right = walk, Up = jump, Down = crouch,
;           Space = punch, Left Shift = kick, Esc = back to TKx86
;
;  The way the game plays and the fighter pictures are based on
;  "KAKUTOUGI" by MORI, Micom BASIC Magazine, July 1985 (PC-8001).
;  If the author or rights holder asks, this program will be withdrawn.
;
;  Build : nasm -f bin kungfu.asm -o kungfu.bin
;  Tests : -DTESTWIN  (opponent falls with one hit)
;          -DTESTLOSE (player falls with one hit)
;          -DTESTEND  (start from the third opponent; use with -DTESTWIN)
;  2026-12-02: the title and the last screen say "Push [Space]" (as TKx86)
; =====================================================================
        cpu 8086
        org 0

FRAME_TICKS equ 24          ; 1 frame = 24 ticks of 291 Hz = about 0.08 s
PIT_DIV     equ 4096        ; 1193182 / 4096 = 291 Hz
VSEG        equ 0B800h      ; text screen memory

FLOOR_ROW   equ 21          ; row of the floor line
FTOP        equ 13          ; top row of a fighter standing on the floor
MAX_X       equ 32          ; fighter is 8 columns wide (0..32)
MIN_DX      equ 4           ; closest two fighters can stand
REACH       equ 5           ; how far punches and kicks reach (columns)
MAX_ENERGY  equ 10

; ---- key scan codes ----
K_ESC   equ 01h
K_CTRL  equ 1Dh
K_LSHFT equ 2Ah
K_RSHFT equ 36h
K_ALT   equ 38h
K_SPACE equ 39h
K_BREAK equ 46h
K_UP    equ 48h
K_LEFT  equ 4Bh
K_RIGHT equ 4Dh
K_DOWN  equ 50h
K_DEL   equ 53h

; ---- input bits (same for player and CPU) ----
IN_LEFT  equ 1
IN_RIGHT equ 2
IN_UP    equ 4
IN_DOWN  equ 8
IN_PUNCH equ 16
IN_KICK  equ 32

; ---- fighter states ----
ST_IDLE   equ 0
ST_WALK   equ 1
ST_CROUCH equ 2
ST_ATTACK equ 3
ST_JUMP   equ 4
ST_HIT    equ 5
ST_DOWN   equ 6

; ---- attack kinds ----
AT_NONE   equ 0
AT_PUNCH  equ 1
AT_KICK   equ 2
AT_CPUNCH equ 3
AT_SWEEP  equ 4
AT_FKICK  equ 5

ATK_FRAMES equ 3
HIT_FRAMES equ 6
JUMP_LEN   equ 9

; ---- fighter record (one for the player, one for the CPU) ----
F_X      equ 0      ; column of the 8x8 picture (0..32)
F_Y      equ 1      ; height of a jump in rows (0 = on the floor)
F_DIR    equ 2      ; 1 = facing right, 0 = facing left
F_POSE   equ 3      ; sprite number
F_STATE  equ 4
F_TIMER  equ 5
F_ENERGY equ 6
F_COLOR  equ 7
F_JDIR   equ 8      ; jump direction: 0FFh left, 0 up, 1 right
F_JSTEP  equ 9
F_WALK   equ 10     ; frames counted while walking
F_ATK    equ 11     ; attack kind
F_HIT    equ 12     ; 1 = this attack has been checked already
F_SPEED  equ 13     ; frames per step when walking
F_OLDX   equ 14     ; where it was drawn last time
F_OLDTOP equ 15
F_SIZE   equ 16

; =====================================================================
start:
        cld
        ; clear the variables (they are not in the file)
        mov di, bss_start
        mov cx, bss_end - bss_start
        xor al, al
        rep stosb

        ; remember the old INT 08h / 09h
        push es
        xor ax, ax
        mov es, ax
        mov ax, [es:08h*4]
        mov [old08], ax
        mov ax, [es:08h*4+2]
        mov [old08+2], ax
        mov ax, [es:09h*4]
        mov [old09], ax
        mov ax, [es:09h*4+2]
        mov [old09+2], ax
        pop es

        ; 40x25 text mode, our block characters, no cursor
        mov ax, 0001h
        int 10h
        mov ax, 1100h               ; load characters C0h-C9h
        mov bp, glyph_c0
        mov cx, 10
        mov dx, 0C0h
        mov bx, 1000h               ; 16 lines per character, block 0
        int 10h
        mov ax, 1100h               ; load characters DBh-DFh
        mov bp, glyph_db
        mov cx, 5
        mov dx, 0DBh
        mov bx, 1000h
        int 10h
        mov ah, 01h
        mov cx, 2000h
        int 10h

        ; our own timer and keyboard
        cli
        push es
        xor ax, ax
        mov es, ax
        mov word [es:08h*4], timer_isr
        mov [es:08h*4+2], cs
        mov word [es:09h*4], kbd_isr
        mov [es:09h*4+2], cs
        pop es
        mov al, 36h                 ; PIT channel 0, mode 3
        out 43h, al
        mov ax, PIT_DIV
        out 40h, al
        mov al, ah
        out 40h, al
        sti

        mov ax, [ticks]
        mov [seed], ax

; ---------------------------------------------------------------------
title:
        call draw_background
        call draw_title
.wait:  call check_esc
        mov bx, K_SPACE
        call take_key
        jnc .wait
        mov ax, [ticks]             ; the time the key was hit = random seed
        xor [seed], ax
        mov byte [round], 0
%ifdef TESTEND                      ; test: start from the third opponent
        mov byte [round], 2
%endif

round_start:
        call draw_background
        call init_round
        call draw_energy
        call render
        mov si, msg_round
        call show_round_msg
        call clear_keys

game_loop:
        call wait_frame
        call check_esc
        call read_player
        call cpu_think
        mov bx, player
        mov dl, [p_in]
        mov di, enemy
        call update_fighter
        mov bx, enemy
        mov dl, [c_in]
        mov di, player
        call update_fighter
        call keep_apart
        mov bx, player
        mov di, enemy
        call check_hit
        mov bx, enemy
        mov di, player
        call check_hit
        call render
        cmp byte [player+F_STATE], ST_DOWN
        je lost
        cmp byte [enemy+F_STATE], ST_DOWN
        je won
        jmp game_loop

won:
        mov cx, 10
        call wait_frames
        mov si, snd_win
        call play_sound
        mov si, msg_win
        mov al, 0Fh
        mov dh, 9
        call print_center
        mov cx, 28
        call wait_frames
        inc byte [round]
        cmp byte [round], 3
        jb round_start
        jmp ending

lost:
        mov cx, 10
        call wait_frames
        mov si, snd_lost
        call play_sound
        mov si, msg_lost
        mov al, 0Fh
        mov dh, 9
        call print_center
        mov cx, 28
        call wait_frames
        jmp round_start             ; same opponent again

ending:
        ; the CPU fighter leaves, the player is happy
        call restore_bg_text
        mov bx, enemy
        call erase_fighter
        mov bx, player
        call erase_fighter
        mov byte [player+F_POSE], SP_WIN
        mov byte [player+F_Y], 0
        mov byte [enemy+F_X], 0FFh    ; 0FFh = not on screen
        call render
        mov si, snd_end
        call play_sound
        mov cx, 2
.hop:   push cx
        mov cx, 4
        call wait_frames
        mov byte [player+F_Y], 1
        call render
        mov cx, 3
        call wait_frames
        mov byte [player+F_Y], 0
        call render
        pop cx
        loop .hop
        mov cx, 6
        call wait_frames
        mov si, msg_master
        mov al, 0Eh
        mov dh, 8
        call print_center
        mov si, msg_hit
        mov al, 07h
        mov dh, 10
        call print_center
        call clear_keys
.wkey:  call check_esc
        mov bx, K_SPACE
        call take_key
        jnc .wkey
        jmp title

; ---------------------------------------------------------------------
; Esc: put things back and return to TKx86
quit:
        cli
        mov al, 36h
        out 43h, al
        xor al, al                  ; divisor 0 = the normal 18.2 Hz
        out 40h, al
        out 40h, al
        push es
        xor ax, ax
        mov es, ax
        mov ax, [old08]
        mov [es:08h*4], ax
        mov ax, [old08+2]
        mov [es:08h*4+2], ax
        mov ax, [old09]
        mov [es:09h*4], ax
        mov ax, [old09+2]
        mov [es:09h*4+2], ax
        pop es
        in al, 61h
        and al, 0FCh                ; speaker off
        out 61h, al
        sti
        int 20h

check_esc:                          ; held now, or pressed since the last look
        cmp byte [hits+K_ESC], 0
        jne quit
        cmp byte [keys+K_ESC], 0
        jne quit
        ret

; =====================================================================
;  Round set-up
; =====================================================================
init_round:
        ; level table row for this round
        mov al, [round]
        mov ah, LV_SIZE
        mul ah
        add ax, levels
        mov [lvl], ax
        mov si, ax

        mov bx, player
        call clear_fighter
        mov byte [bx+F_X], 4
        mov byte [bx+F_DIR], 1
        mov byte [bx+F_COLOR], 0Fh
        mov byte [bx+F_SPEED], 1

        mov bx, enemy
        call clear_fighter
        mov byte [bx+F_X], 28
        mov byte [bx+F_DIR], 0
        mov al, [si+LV_COLOR]
        mov [bx+F_COLOR], al
        mov al, [si+LV_SPEED]
        mov [bx+F_SPEED], al

        mov byte [c_intent], 0
        mov byte [c_think], 10
%ifdef TESTWIN                      ; test: the opponent falls with one hit
        mov byte [enemy+F_ENERGY], 1
%endif
%ifdef TESTLOSE                     ; test: the player falls with one hit
        mov byte [player+F_ENERGY], 1
%endif
        ret

; bx = fighter: everything back to "standing, full energy"
clear_fighter:
        push di
        push cx
        mov di, bx
        mov cx, F_SIZE
        xor al, al
        rep stosb
        pop cx
        pop di
        mov byte [bx+F_ENERGY], MAX_ENERGY
        mov byte [bx+F_POSE], SP_STAND
        mov byte [bx+F_OLDX], 0FFh
        ret

show_round_msg:                     ; "ROUND n" for a moment
        mov al, [round]
        add al, '1'
        mov [msg_round_n], al
        mov si, msg_round
        mov al, 0Fh
        mov dh, 9
        call print_center
        mov cx, 16
        call wait_frames
        call restore_bg_text
        ret

; =====================================================================
;  Player and CPU input
; =====================================================================
read_player:
        xor dl, dl
        cmp byte [keys+K_LEFT], 0
        je .r1
        or dl, IN_LEFT
.r1:    cmp byte [keys+K_RIGHT], 0
        je .r2
        or dl, IN_RIGHT
.r2:    cmp byte [keys+K_UP], 0
        je .r3
        or dl, IN_UP
.r3:    cmp byte [keys+K_DOWN], 0
        je .r4
        or dl, IN_DOWN
.r4:    mov bx, K_SPACE             ; punch: only when newly pressed
        call take_key
        jnc .r5
        or dl, IN_PUNCH
.r5:    mov bx, K_LSHFT             ; kick: only when newly pressed
        call take_key
        jnc .r6
        or dl, IN_KICK
.r6:    mov [p_in], dl
        ret

; The CPU "thinks" every few frames and decides what to do.
cpu_think:
        mov si, [lvl]
        mov bx, enemy
        mov byte [c_in], 0
        mov al, [bx+F_STATE]
        cmp al, ST_JUMP
        jne .notjump
        ; in the air: kick when close
        call dist
        cmp al, REACH
        ja .ret
        mov byte [c_in], IN_KICK
.ret:   ret
.notjump:
        cmp al, ST_ATTACK
        jae .ret                    ; attacking, hit or down: nothing to decide

        ; a quick opponent may crouch under the player's attack
        mov al, [si+LV_DODGE]
        or al, al
        jz .nododge
        cmp byte [player+F_STATE], ST_ATTACK
        jne .nododge
        cmp byte [player+F_TIMER], ATK_FRAMES
        jne .nododge
        call dist
        cmp al, REACH
        ja .nododge
        call rand100
        cmp al, [si+LV_DODGE]
        jae .nododge
        mov byte [c_intent], IN_DOWN
        mov byte [c_think], 4
.nododge:
        dec byte [c_think]
        jz .decide
        mov al, [c_intent]          ; keep doing the same thing
        mov [c_in], al
        ret
.decide:
        mov al, [si+LV_THINK]
        mov [c_think], al
        mov byte [c_intent], 0
        call dist
        cmp al, REACH
        jbe .near
        ; far: walk toward the player, sometimes jump
        call toward
        mov [c_intent], al
        mov [c_in], al
        cmp byte [si+LV_JUMP], 0
        je .r
        call rand100
        cmp al, 10
        jae .r
        mov al, [c_in]
        or al, IN_UP
        mov [c_in], al
.r:     ret
.near:
        call rand100
        cmp al, [si+LV_ATK]
        jb .attack
        sub al, [si+LV_ATK]
        cmp al, 15
        jae .r
        call toward                 ; step back
        xor al, IN_LEFT+IN_RIGHT
        mov [c_intent], al
        mov [c_in], al
        ret
.attack:
        ; low attacks against a crouching player, if this opponent knows them
        mov al, [si+LV_MOVES]
        test al, 0Ch
        jz .any
        cmp byte [player+F_STATE], ST_CROUCH
        jne .any
        and al, 0Ch
        jmp .pick
.any:   mov al, [si+LV_MOVES]
.pick:  mov ch, al                  ; ch = allowed moves
.try:   call rand100
        and al, 3
        mov cl, al
        mov al, 1
        shl al, cl
        test al, ch
        jz .try
        xor bh, bh
        mov bl, cl
        mov al, [attack_in+bx]
        mov [c_in], al
        ret

; al = the input bit that walks the CPU toward the player
toward:
        mov al, [player+F_X]
        cmp al, [enemy+F_X]
        mov al, IN_LEFT
        jb .t
        mov al, IN_RIGHT
.t:     ret

; al = distance between the two fighters (columns)
dist:
        mov al, [player+F_X]
        sub al, [enemy+F_X]
        jnc .d
        neg al
.d:     ret

; al = random number 0..99
rand100:
        push dx
        mov ax, [seed]
        mov dx, 25173
        mul dx
        add ax, 13849
        mov [seed], ax
        mov al, ah
        xor ah, ah
        mov dl, 100
        div dl
        mov al, ah
        pop dx
        ret

; =====================================================================
;  One frame of one fighter.  bx = fighter, di = opponent, dl = input
; =====================================================================
update_fighter:
        mov al, [bx+F_STATE]
        cmp al, ST_ATTACK
        je .attack
        cmp al, ST_HIT
        je .hit
        cmp al, ST_DOWN
        je .done
        cmp al, ST_JUMP
        je .jump
        jmp .ground

.attack:
        dec byte [bx+F_TIMER]
        jnz .done
        mov byte [bx+F_ATK], AT_NONE
        mov byte [bx+F_STATE], ST_IDLE
        mov byte [bx+F_POSE], SP_STAND
.done:  ret

.hit:   ; pushed back for a moment
        cmp byte [bx+F_TIMER], HIT_FRAMES-2
        jb .h1
        call step_back
.h1:    dec byte [bx+F_TIMER]
        jnz .done
        mov byte [bx+F_STATE], ST_IDLE
        mov byte [bx+F_POSE], SP_STAND
        ret

.jump:
        mov al, [bx+F_X]
        add al, [bx+F_JDIR]
        cmp al, MAX_X
        ja .j1                      ; would leave the screen: stay
        mov [bx+F_X], al
.j1:    inc byte [bx+F_JSTEP]
        mov al, [bx+F_JSTEP]
        cmp al, JUMP_LEN
        jb .j2
        mov byte [bx+F_Y], 0        ; landed
        mov byte [bx+F_STATE], ST_IDLE
        mov byte [bx+F_POSE], SP_STAND
        mov byte [bx+F_ATK], AT_NONE
        ret
.j2:    push bx
        mov bl, al
        xor bh, bh
        mov al, [jump_tab+bx]
        pop bx
        mov [bx+F_Y], al
        cmp byte [bx+F_ATK], AT_NONE
        jne .done
        test dl, IN_PUNCH+IN_KICK
        jz .done
        mov byte [bx+F_ATK], AT_FKICK    ; kick in the air
        mov byte [bx+F_HIT], 0
        mov byte [bx+F_POSE], SP_KICK
        ret

.ground:
        ; always face the opponent
        mov al, [di+F_X]
        cmp al, [bx+F_X]
        je .g0
        mov byte [bx+F_DIR], 1
        ja .g0
        mov byte [bx+F_DIR], 0
.g0:
        test dl, IN_DOWN
        jz .stand
        mov al, AT_CPUNCH
        mov ah, SP_CPUNCH
        test dl, IN_PUNCH
        jnz .start_attack
        mov al, AT_SWEEP
        mov ah, SP_SWEEP
        test dl, IN_KICK
        jnz .start_attack
        mov byte [bx+F_STATE], ST_CROUCH
        mov byte [bx+F_POSE], SP_CROUCH
        ret
.stand:
        mov al, AT_PUNCH
        mov ah, SP_PUNCH
        test dl, IN_PUNCH
        jnz .start_attack
        mov al, AT_KICK
        mov ah, SP_KICK
        test dl, IN_KICK
        jnz .start_attack
        test dl, IN_UP
        jnz .start_jump
        test dl, IN_LEFT+IN_RIGHT
        jnz .walk
        mov byte [bx+F_STATE], ST_IDLE
        mov byte [bx+F_POSE], SP_STAND
        ret

.start_attack:
        mov [bx+F_ATK], al
        mov [bx+F_POSE], ah
        mov byte [bx+F_STATE], ST_ATTACK
        mov byte [bx+F_TIMER], ATK_FRAMES
        mov byte [bx+F_HIT], 0
        ret

.start_jump:
        mov byte [bx+F_STATE], ST_JUMP
        mov byte [bx+F_JSTEP], 0
        mov byte [bx+F_Y], 0
        mov byte [bx+F_ATK], AT_NONE
        mov byte [bx+F_POSE], SP_WALKA
        mov byte [bx+F_JDIR], 0
        test dl, IN_LEFT
        jz .sj1
        mov byte [bx+F_JDIR], 0FFh
.sj1:   test dl, IN_RIGHT
        jz .sj2
        mov byte [bx+F_JDIR], 1
.sj2:   ret

.walk:
        mov byte [bx+F_STATE], ST_WALK
        inc byte [bx+F_WALK]
        mov al, [bx+F_WALK]
        cmp al, [bx+F_SPEED]
        jb .w9
        mov byte [bx+F_WALK], 0
        ; swap the two walking pictures
        mov al, SP_WALKA
        cmp byte [bx+F_POSE], SP_WALKA
        jne .w1
        mov al, SP_WALKB
.w1:    mov [bx+F_POSE], al
        ; new column
        mov al, [bx+F_X]
        test dl, IN_LEFT
        jz .w2
        or al, al
        jz .w9
        dec al
        jmp .w3
.w2:    cmp al, MAX_X
        jae .w9
        inc al
.w3:    ; do not walk into the opponent standing on the floor
        cmp byte [di+F_Y], 0
        jne .w4
        mov ah, al
        sub ah, [di+F_X]
        jnc .w5
        neg ah
.w5:    cmp ah, MIN_DX
        jae .w4
        ; only stop if this step brings us closer
        push ax
        mov ah, [bx+F_X]
        sub ah, [di+F_X]
        jnc .w6
        neg ah
.w6:    mov cl, ah
        pop ax
        mov ah, al
        sub ah, [di+F_X]
        jnc .w7
        neg ah
.w7:    cmp ah, cl
        jb .w9
.w4:    mov [bx+F_X], al
.w9:    ret

; move one column away from the opponent (bx = fighter, di = opponent)
step_back:
        mov al, [bx+F_X]
        cmp al, [di+F_X]
        jb .left
        cmp al, MAX_X
        jae .r
        inc byte [bx+F_X]
.r:     ret
.left:  or al, al
        jz .r
        dec byte [bx+F_X]
        ret

; ---------------------------------------------------------------------
; After both moved: two fighters on the floor must not overlap.
keep_apart:
        mov cx, 40
.again: cmp byte [player+F_Y], 0
        jne .ok
        cmp byte [enemy+F_Y], 0
        jne .ok
        mov al, [player+F_X]
        mov ah, [enemy+F_X]
        mov si, player              ; si = the one on the left
        mov di, enemy
        cmp al, ah
        jb .sorted
        ja .swap
        ; same column: decide by facing
        cmp byte [player+F_DIR], 1
        je .sorted
.swap:  xchg si, di
        xchg al, ah
.sorted:
        sub ah, al
        cmp ah, MIN_DX
        jae .ok
        cmp byte [si+F_X], 0
        je .pushr
        dec byte [si+F_X]
        jmp .next
.pushr: inc byte [di+F_X]
.next:  loop .again
.ok:    ret

; =====================================================================
;  Did the attack of bx hit di?
; =====================================================================
check_hit:
        mov al, [bx+F_ATK]
        cmp al, AT_NONE
        je .no
        cmp byte [bx+F_HIT], 0
        jne .no
        cmp al, AT_FKICK
        je .fk
        mov byte [bx+F_HIT], 1      ; a floor attack is checked only once
        jmp .t1
.fk:    ; a flying kick is checked every frame until it lands
.t1:    mov ah, [di+F_STATE]
        cmp ah, ST_HIT
        je .no
        cmp ah, ST_DOWN
        je .no
        ; the opponent must be in front, within reach
        mov ah, [di+F_X]
        cmp byte [bx+F_DIR], 1
        jne .facel
        sub ah, [bx+F_X]
        jbe .no
        jmp .reach
.facel: mov ah, [bx+F_X]
        sub ah, [di+F_X]
        jbe .no
.reach: cmp ah, REACH
        ja .no
        ; height
        call is_low                 ; cf = opponent is crouching
        mov cl, 0
        adc cl, 0                   ; cl = 1 if crouching
        mov ch, [di+F_Y]
        mov al, [bx+F_ATK]
        cmp al, AT_PUNCH
        jne .h2
        or cl, cl                   ; a punch goes over a crouching opponent
        jnz .no
        cmp ch, 2
        ja .no
        jmp .hit
.h2:    cmp al, AT_KICK
        jne .h3
        cmp ch, 3
        ja .no
        jmp .hit
.h3:    cmp al, AT_FKICK
        jne .h4
        or cl, cl
        jnz .no
        cmp ch, 3
        ja .no
        mov byte [bx+F_HIT], 1
        jmp .hit
.h4:    or ch, ch                   ; low attacks: only on the floor
        jnz .no
.hit:
        ; damage: 1, double for a low attack, double again if crouching
        mov al, 1
        mov ah, [bx+F_ATK]
        cmp ah, AT_CPUNCH
        je .dbl
        cmp ah, AT_SWEEP
        jne .d1
.dbl:   shl al, 1
.d1:    or cl, cl
        jz .d2
        shl al, 1
.d2:    mov ah, [di+F_ENERGY]
        sub ah, al
        jnc .d3
        xor ah, ah
.d3:    mov [di+F_ENERGY], ah
        mov byte [di+F_ATK], AT_NONE
        mov byte [di+F_Y], 0
        or ah, ah
        jz .down
        mov byte [di+F_STATE], ST_HIT
        mov byte [di+F_TIMER], HIT_FRAMES
        mov byte [di+F_POSE], SP_HIT
        mov si, snd_hit
        call play_sound
        call draw_energy
.no:    ret
.down:  mov byte [di+F_STATE], ST_DOWN
        mov byte [di+F_POSE], SP_DOWN
        mov si, snd_down
        call play_sound
        call draw_energy
        ret

; cf = 1 if fighter di is low (crouching or doing a low attack)
is_low:
        cmp byte [di+F_STATE], ST_CROUCH
        je .yes
        cmp byte [di+F_STATE], ST_ATTACK
        jne .nol
        cmp byte [di+F_ATK], AT_CPUNCH
        je .yes
        cmp byte [di+F_ATK], AT_SWEEP
        je .yes
.nol:   clc
        ret
.yes:   stc
        ret

; =====================================================================
;  Drawing
; =====================================================================
; draw both fighters (CPU first, player on top)
render:
        call wait_retrace
        mov bx, enemy
        call erase_fighter
        mov bx, player
        call erase_fighter
        mov bx, enemy
        call draw_fighter
        mov bx, player
        call draw_fighter
        ret

; put back the background where fighter bx was drawn
erase_fighter:
        mov al, [bx+F_OLDX]
        cmp al, 0FFh
        je .r
        push es
        mov ax, VSEG
        mov es, ax
        mov al, [bx+F_OLDTOP]
        mov ah, [bx+F_OLDX]
        call cell_offset            ; di = offset of the top-left cell
        mov dx, 8                   ; 8 rows
.row:   mov cx, 8
        mov si, di
        add si, bgbuf
.col:   mov ax, [si]
        mov [es:di], ax
        add si, 2
        add di, 2
        loop .col
        add di, 80-16
        dec dx
        jnz .row
        pop es
        mov byte [bx+F_OLDX], 0FFh
.r:     ret

; draw fighter bx: 4 rows of 8 PC-8001 cells -> 8 rows of 8 characters
draw_fighter:
        mov al, [bx+F_X]
        cmp al, 0FFh
        je .r0
        push es
        mov ax, VSEG
        mov es, ax
        mov al, FTOP
        sub al, [bx+F_Y]
        mov [bx+F_OLDTOP], al
        mov ah, [bx+F_X]
        mov [bx+F_OLDX], ah
        call cell_offset
        mov [dp_scr], di
        mov al, [bx+F_POSE]
        mov ah, 32
        mul ah
        add ax, sprites
        mov si, ax                  ; si = sprite data
        mov ah, [bx+F_COLOR]        ; attribute: colour on black
        mov [dp_attr], ah
        mov byte [dp_row], 4
.row:   mov cx, 0                   ; cell column 0..7
.col:   push si
        ; facing left: read the row backwards and mirror each cell
        cmp byte [bx+F_DIR], 1
        je .right
        mov ax, 7
        sub ax, cx
        add si, ax
        mov al, [si]
        push bx
        mov bx, mirror_tab
        xlat
        pop bx
        jmp .got
.right: add si, cx
        mov al, [si]
.got:   pop si
        ; upper character
        push bx
        mov dl, al
        mov bx, top_chr
        xlat
        mov ah, [dp_attr]
        mov di, cx
        shl di, 1
        add di, [dp_scr]
        or al, al
        jz .e1
        mov [es:di], ax
.e1:    ; lower character (next screen row)
        mov al, dl
        mov bx, bot_chr
        xlat
        or al, al
        jz .e2
        mov [es:di+80], ax
.e2:    pop bx
        inc cx
        cmp cx, 8
        jb .col
        add si, 8
        add word [dp_scr], 160      ; two screen rows down
        dec byte [dp_row]
        jnz .row
        pop es
.r0:    ret

; al = row, ah = column  ->  di = offset in the screen (and in bgbuf)
cell_offset:
        push ax
        push dx
        mov dl, ah
        mov ah, 40
        mul ah
        xor dh, dh
        add ax, dx
        shl ax, 1
        mov di, ax
        pop dx
        pop ax
        ret

; wait for the start of the vertical retrace (less flicker)
wait_retrace:
        mov dx, 3DAh
.w1:    in al, dx
        test al, 8
        jnz .w1
.w2:    in al, dx
        test al, 8
        jz .w2
        ret

; ---------------------------------------------------------------------
; Background: roof, lanterns, floor of bricks.  Built in bgbuf, then
; copied to the screen.
draw_background:
        push es
        mov ax, ds
        mov es, ax
        mov di, bgbuf               ; all black
        mov cx, 1000
        mov ax, 0720h
        rep stosw
        mov di, bgbuf + 1*80        ; row 1: roof edge
        mov ax, 03DCh               ; lower half block, cyan
        mov cx, 40
        rep stosw
        mov di, bgbuf + 2*80        ; row 2: roof tiles
        mov ax, 0BEFh               ; n-shapes, light cyan
        mov cx, 40
        rep stosw
        mov di, bgbuf + 3*80        ; row 3: eaves
        mov cx, 10
.eave:  mov ax, 03CFh
        stosw
        mov ax, 03CDh
        stosw
        stosw
        stosw
        loop .eave
        ; two lanterns
        mov di, bgbuf + 4*80 + 7*2
        call lantern
        mov di, bgbuf + 4*80 + 32*2
        call lantern
        ; floor
        mov di, bgbuf + FLOOR_ROW*80
        mov ax, 47CDh               ; double line, grey on dark red
        mov cx, 40
        rep stosw
        mov dx, 3                   ; 3 rows of bricks
        mov bx, 0CACBh              ; first row starts with the T-down
.brick: mov cx, 20
.b1:    mov al, bl
        mov ah, 47h
        stosw
        mov al, bh
        stosw
        loop .b1
        xchg bl, bh                 ; next row: shifted by one
        dec dx
        jnz .brick
        pop es
        ; copy to the screen
        push es
        mov ax, VSEG
        mov es, ax
        mov si, bgbuf
        xor di, di
        mov cx, 1000
        rep movsw
        pop es
        ret

lantern:                            ; di = top (string), in bgbuf
        mov ax, 08B3h               ; string
        mov [di], ax
        mov ax, 0CDEh               ; body: right half, block, left half
        mov [di+80-2], ax
        mov ax, 0CDBh
        mov [di+80], ax
        mov ax, 0CDDh
        mov [di+80+2], ax
        mov ax, 0EDFh               ; yellow bottom
        mov [di+160], ax
        ret

; put the background back on rows 7-12 (where messages are written)
restore_bg_text:
        push es
        mov ax, VSEG
        mov es, ax
        mov si, bgbuf + 7*80
        mov di, 7*80
        mov cx, 6*40
        rep movsw
        pop es
        ret

; energy bars on row 0
draw_energy:
        push es
        push bx
        mov ax, VSEG
        mov es, ax
        xor di, di
        mov cx, 40
        mov ax, 0020h
        rep stosw
        mov di, 1*2
        mov si, txt_you
        mov ah, 0Fh
        call put_str
        mov di, 5*2
        mov cl, [player+F_ENERGY]
        mov ah, 0Fh
        call put_bar
        mov al, [round]             ; round number in the middle
        add al, '1'
        mov [txt_rnd_n], al
        mov di, 16*2
        mov si, txt_rnd
        mov ah, 07h
        call put_str
        mov di, 25*2
        mov cl, [enemy+F_ENERGY]
        mov ah, [enemy+F_COLOR]
        call put_bar
        mov di, 36*2
        mov si, txt_cpu
        mov ah, [enemy+F_COLOR]
        call put_str
        pop bx
        pop es
        ret

put_bar:                            ; cl = energy, ah = colour, es:di
        mov ch, MAX_ENERGY
.b:     mov al, 0FEh                ; small square
        or cl, cl
        jnz .on
        mov ax, 08FAh               ; used up: grey dot
.on:    stosw
        or cl, cl
        jz .n
        dec cl
.n:     dec ch
        jnz .b
        ret

put_str:                            ; si = text (0 at the end), ah = colour
.l:     lodsb
        or al, al
        jz .r
        stosw
        jmp .l
.r:     ret

; si = text, al = colour, dh = row: write it in the middle of the row
print_center:
        push es
        push ax
        mov ax, VSEG
        mov es, ax
        mov bx, si                  ; length
        xor cx, cx
.len:   cmp byte [bx], 0
        je .gotlen
        inc bx
        inc cx
        jmp .len
.gotlen:
        mov al, 40
        sub al, cl
        shr al, 1
        mov ah, al
        mov al, dh
        call cell_offset
        pop ax
        mov ah, al
        call put_str
        pop es
        ret

draw_title:
        mov si, msg_title
        mov al, 0Eh
        mov dh, 8
        call print_center
        mov si, msg_keys1
        mov al, 07h
        mov dh, 11
        call print_center
        mov si, msg_keys2
        mov al, 07h
        mov dh, 13
        call print_center
        mov si, msg_start
        mov al, 0Fh
        mov dh, 16
        call print_center
        mov si, msg_esc
        mov al, 08h
        mov dh, 18
        call print_center
        ret

; =====================================================================
;  Time
; =====================================================================
wait_frame:
.w:     mov ax, [ticks]
        sub ax, [last_frame]
        cmp ax, FRAME_TICKS
        jb .w
        add [last_frame], ax
        ret

wait_frames:                        ; cx = number of frames
        push cx
        call wait_frame
        call check_esc
        pop cx
        loop wait_frames
        ret

; =====================================================================
;  Keys
; =====================================================================
; bx = scan code.  cf = 1 if the key was pressed since last time.
take_key:
        cli
        cmp byte [hits+bx], 0
        mov byte [hits+bx], 0
        sti
        je .no
        stc
        ret
.no:    clc
        ret

clear_keys:
        push es
        mov ax, ds
        mov es, ax
        mov di, hits
        mov cx, 128
        xor al, al
        cli
        rep stosb
        sti
        pop es
        ret

; INT 09h: our own keyboard handler.  It does not pass keys on to the
; BIOS (on some PCs the BIOS would read the second byte of a cursor key
; before we can).
kbd_isr:
        push ax
        push bx
        push ds
        mov ax, cs
        mov ds, ax
        in al, 60h
        cmp al, 0E0h
        jne .notpre
        mov byte [e0], 1
        jmp .eoi
.notpre:
        mov bl, al
        and bx, 7Fh
        cmp byte [e0], 0
        mov byte [e0], 0
        je .normal
        ; after E0: ignore the "fake shift" some keyboards send
        cmp bl, K_LSHFT
        je .eoi
        cmp bl, K_RSHFT
        je .eoi
.normal:
        test al, 80h
        jnz .up
        cmp byte [keys+bx], 0       ; newly pressed?
        jne .held
        mov byte [hits+bx], 1
.held:  mov byte [keys+bx], 1
        ; Ctrl+Break -> back to TKx86 (TKx86 sends the EOI)
        cmp bl, K_BREAK
        jne .del
        cmp byte [keys+K_CTRL], 0
        je .eoi
        pop ds
        pop bx
        pop ax
        int 1Bh
        iret
.del:   ; Ctrl+Alt+Del -> restart the PC
        cmp bl, K_DEL
        jne .eoi
        cmp byte [keys+K_CTRL], 0
        je .eoi
        cmp byte [keys+K_ALT], 0
        je .eoi
        xor ax, ax
        mov ds, ax
        mov word [0472h], 1234h
        jmp 0FFFFh:0000h
.up:    mov byte [keys+bx], 0
.eoi:   mov al, 20h
        out 20h, al
        pop ds
        pop bx
        pop ax
        iret

; INT 08h: 291 times a second.  Counts time, plays sounds, and calls
; the BIOS timer 1 time in 16 (so the BIOS clock keeps its speed).
timer_isr:
        push ax
        push ds
        mov ax, cs
        mov ds, ax
        inc word [ticks]
        call sound_tick
        inc byte [chain]
        test byte [chain], 15
        jnz .eoi
        pushf
        call far [old08]            ; the BIOS sends the EOI
        jmp .done
.eoi:   mov al, 20h
        out 20h, al
.done:  pop ds
        pop ax
        iret

; =====================================================================
;  Sound (PC speaker)
;  A sound is a list of: dw divisor (0 = silence), db ticks; ends with dw 0FFFFh
; =====================================================================
play_sound:                         ; si = sound
        cli
        mov [snd_ptr], si
        mov byte [snd_left], 1
        sti
        ret

sound_tick:                         ; called from timer_isr
        cmp word [snd_ptr], 0
        je .r
        dec byte [snd_left]
        jnz .r
        push bx
        mov bx, [snd_ptr]
        mov ax, [bx]
        cmp ax, 0FFFFh
        je .end
        push ax
        mov al, [bx+2]
        mov [snd_left], al
        add word [snd_ptr], 3
        pop ax
        or ax, ax
        jz .quiet
        push ax
        mov al, 0B6h
        out 43h, al
        pop ax
        out 42h, al
        mov al, ah
        out 42h, al
        in al, 61h
        or al, 3
        out 61h, al
        pop bx
.r:     ret
.end:   mov word [snd_ptr], 0
.quiet: in al, 61h
        and al, 0FCh
        out 61h, al
        pop bx
        ret

; =====================================================================
;  Data
; =====================================================================
; jump height (rows) for each frame of a jump
jump_tab    db 0, 2, 4, 5, 6, 6, 5, 4, 2

; CPU input for each attack (bit 0 punch, 1 kick, 2 low punch, 3 sweep)
attack_in   db IN_PUNCH, IN_KICK, IN_DOWN+IN_PUNCH, IN_DOWN+IN_KICK

; the three opponents
LV_COLOR equ 0      ; colour
LV_THINK equ 1      ; frames between decisions (small = quick)
LV_ATK   equ 2      ; chance to attack when close (%)
LV_SPEED equ 3      ; frames per step
LV_MOVES equ 4      ; which attacks it knows
LV_JUMP  equ 5      ; 1 = jumps
LV_DODGE equ 6      ; chance to crouch under a punch (%)
LV_SIZE  equ 7
levels:
        db 0Eh, 8, 25, 2, 01h, 0, 0     ; yellow: slow, punches only
        db 0Ch, 5, 40, 1, 03h, 1, 0     ; red:    punch, kick, jump
        db 09h, 3, 55, 1, 0Fh, 1, 40    ; blue:   everything, dodges

; sounds: divisor = 1193182 / frequency
snd_hit     dw 994
            db 6
            dw 1356
            db 6
            dw 0FFFFh
snd_down    dw 1989
            db 25
            dw 2652
            db 25
            dw 3977
            db 50
            dw 0FFFFh
snd_win     dw 2281
            db 30
            dw 1810
            db 30
            dw 1522
            db 30
            dw 1140
            db 70
            dw 0FFFFh
snd_lost    dw 3044
            db 45
            dw 3616
            db 45
            dw 4554
            db 90
            dw 0FFFFh
snd_end     dw 1522
            db 25
            dw 0
            db 10
            dw 1522
            db 25
            dw 1140
            db 25
            dw 0
            db 10
            dw 1140
            db 25
            dw 760
            db 80
            dw 0FFFFh

msg_title   db 'KUNG FU FIGHTER', 0
msg_keys1   db 1Bh, 1Ah, ' MOVE   ', 18h, ' JUMP   ', 19h, ' CROUCH', 0
msg_keys2   db '[Space] PUNCH   [Left SHIFT] KICK', 0
msg_start   db 'Push [Space] to start', 0
msg_esc     db '[Esc] to quit', 0
msg_round   db 'ROUND '
msg_round_n db '1', 0
msg_win     db 'YOU WIN', 0
msg_lost    db 'YOU LOST', 0
msg_master  db 'YOU ARE THE MASTER.', 0
msg_hit     db 'Push [Space]', 0
txt_you     db 'YOU', 0
txt_cpu     db 'CPU', 0
txt_rnd     db 'ROUND '
txt_rnd_n   db '1', 0

%include "kf_data.inc"

; =====================================================================
;  Variables (not stored in the file; cleared at start)
; =====================================================================
        section .bss
bss_start:
old08       resd 1
old09       resd 1
ticks       resw 1
last_frame  resw 1
chain       resb 1
seed        resw 1
e0          resb 1
keys        resb 128        ; 1 = key is held down
hits        resb 128        ; 1 = key was pressed (cleared when read)
snd_ptr     resw 1
snd_left    resb 1
round       resb 1
lvl         resw 1
p_in        resb 1
c_in        resb 1
c_intent    resb 1
c_think     resb 1
dp_scr      resw 1
dp_attr     resb 1
dp_row      resb 1
player      resb F_SIZE
enemy         resb F_SIZE
bgbuf       resw 1000       ; the background, same layout as the screen
bss_end:
