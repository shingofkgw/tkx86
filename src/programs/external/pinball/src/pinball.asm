; ============================================================
;  PINBALL ver.1  -  TKx86 program (P)
;
;  Inspired by "Pinball" for the Commodore PET (1980),
;  credited on its title screen to "AAT - DON Productions".
;  コードと台の配置は、すべて TKx86 用に新しく作ったもの。
;
;  組み立て : nasm -f bin pinball.asm -o tkx86p.bin
;
;  操作 : Space=発射  Z(または←)=左フリッパー  /(または→)=右フリッパー
;         Esc=TKx86へ戻る
;
;  しくみ:
;   ・40字モード。台は「字の地図」(map)。球は1字ずつ動く
;   ・球の向きは6つ (上下と、ななめ4つ)。重さや加速はない
;   ・何かに当たると、空いている向きから乱数で1つ選ぶ
;   ・フリッパーを上げた直後に球が近くにあれば、必ず上へ打ち返す
;   ・どの字に当たったかで、点数が決まる
; ============================================================

cpu 8086
bits 16
org 0

        jmp start

; ---------------- 調整用の数字 (1/60秒が単位) ----------------
STEP_TICKS   equ 5         ; 球が1字進む時間 (5 なら 1秒に12字)
LAUNCH_TICKS equ 2         ; 発射して上を回るあいだの速さ
HIT_TICKS    equ 12        ; フリッパーを上げてから、打ち返せる時間
MIN_UP       equ 8         ; フリッパーが上がっている最短の時間
FLASH_TICKS  equ 9         ; 当たった所が光る時間
MSG_TICKS    equ 120       ; 右の知らせが出ている時間
BALLS        equ 3

P_SLING      equ 10        ; 点数
P_BUMPER     equ 100
P_LANE       equ 200
P_TARGET     equ 500
P_JEWEL      equ 1000
P_BANK       equ 3000
P_TKX86      equ 5000

; ---------------- 決まり ----------------
K_ESC        equ 01h
K_SPACE      equ 39h
K_Z          equ 2Ch
K_SLASH      equ 35h
K_LEFT       equ 4Bh
K_RIGHT      equ 4Dh

NORM         equ 02h       ; 黒地に緑
INV          equ 20h       ; 緑地に黒
FRAME        equ 1193182/60

; 自作の字 (C0h〜DFh は、となりの字とつながる)
G_TL         equ 0C1h      ; 丸い角
G_TR         equ 0C2h
G_BL         equ 0C3h
G_BR         equ 0C5h
G_BH         equ 0C6h      ; バンパーの横線
G_BV         equ 0C7h      ; バンパーの縦線
G_BC         equ 0CAh      ; バンパーの中心
G_BALL       equ 0D0h
G_BS         equ 0D1h      ; \ (つながる)
G_SL         equ 0D2h      ; / (つながる)
C_TARGET     equ 0FEh      ; ■
C_JEWEL      equ 04h       ; ◆
C_GATE       equ 0B3h
C_KICK       equ 1Eh       ; ▲ (左右の道の底。1回だけ打ち上げてくれる)
C_LOW        equ 0DCh      ; 下半分
C_HIGH       equ 0DFh      ; 上半分

LANE_X       equ 22        ; 発射の通路
GATE_X       equ 21
DRAIN_Y      equ 23

ST_READY     equ 0
ST_LAUNCH    equ 1         ; 通路を上がる
ST_ORBIT     equ 2         ; 台の上を左へ回る
ST_PLAY      equ 3
ST_OVER      equ 4

; ============================================================
;  はじまり
; ============================================================
start:
        cld
        push cs
        pop ds
        push cs
        pop es
        mov di, vars_start
        mov cx, vars_end - vars_start
        xor al, al
        rep stosb

        push es
        xor ax, ax
        mov es, ax
        mov ax, [es:046Ch]          ; 乱数のたね
        mov [seed], ax
        cli                         ; キーボードを借りる
        mov ax, [es:9*4]
        mov [old9], ax
        mov ax, [es:9*4+2]
        mov [old9+2], ax
        mov word [es:9*4], kbd_isr
        mov [es:9*4+2], cs
        sti
        pop es

        mov al, 34h                 ; PIT 0番を「数え方2」に
        out 43h, al
        xor al, al
        out 40h, al
        out 40h, al
        call read_pit
        mov [pit_last], ax

        mov ax, 0001h               ; 40字モード
        int 10h
        mov ah, 01h                 ; カーソルを消す
        mov cx, 2000h
        int 10h
        mov ax, 1010h               ; 2番の色を、緑の画面らしい色に
        mov bx, 2
        mov dh, 14
        mov ch, 60
        mov cl, 24
        int 10h
        call load_font

new_game:
        xor ax, ax
        mov [score], ax
        mov [score+2], ax
        mov byte [ball_no], 1
        call build_table
new_ball:
        call open_gate
        mov bx, 2*256 + 22          ; ▲ は球ごとに戻る
        call set_kick
        mov bx, 20*256 + 22
        call set_kick
        mov byte [bx_], LANE_X
        mov byte [by_], 22
        mov byte [state], ST_READY
        call show_panel
        call draw_ball
        mov byte [hits+K_SPACE], 0

; ============================================================
;  毎回のくり返し (1/60秒)
; ============================================================
main_loop:
        call wait_tick
        call flippers
        call effects
        mov al, [state]
        cmp al, ST_READY
        je .ready
        cmp al, ST_OVER
        je .over
        dec byte [step]
        jnz main_loop
        mov al, [state]
        cmp al, ST_LAUNCH
        je .launch
        cmp al, ST_ORBIT
        je .orbit
        mov byte [step], STEP_TICKS
        call move_ball
        cmp byte [by_], DRAIN_Y
        jb main_loop
        jmp drained

.ready: cmp byte [hits+K_SPACE], 0
        je main_loop
        mov byte [hits+K_SPACE], 0
        mov si, s_blank15
        mov bx, 25*256 + 12
        call put_z
        mov byte [state], ST_LAUNCH
        mov byte [step], LAUNCH_TICKS
        mov ax, 3000
        mov cl, 4
        call snd_on
        jmp main_loop

.over:  cmp byte [hits+K_SPACE], 0
        je main_loop
        mov byte [hits+K_SPACE], 0
        jmp new_game

.launch:                            ; 通路をまっすぐ上へ
        mov byte [step], LAUNCH_TICKS
        call erase_ball
        dec byte [by_]
        cmp byte [by_], 1
        jne .ld
        mov byte [state], ST_ORBIT
        mov bl, 18                  ; どこまで回るかは運しだい
        call rand_mod
        add al, 2
        mov [orbit], al             ; 2〜19字
.ld:    call draw_ball
        jmp main_loop

.orbit:                             ; 台の上を左へ
        mov byte [step], LAUNCH_TICKS
        call erase_ball
        dec byte [bx_]
        call draw_ball
        dec byte [orbit]
        jz .drop
        jmp main_loop
.drop:  call close_gate
        mov byte [dirx], 0
        mov byte [diry], 1
        mov byte [state], ST_PLAY
        mov byte [step], STEP_TICKS
        jmp main_loop

; ------------------------------------------------------------
;  球が落ちた
; ------------------------------------------------------------
drained:
        mov dx, 2400                ; だんだん低い音
.s:     mov ax, dx
        mov cl, 0FFh
        push dx
        call snd_on
        call wait_tick
        pop dx
        add dx, 160
        cmp dx, 6000
        jb .s
        call snd_off
        call erase_ball
        inc byte [ball_no]
        cmp byte [ball_no], BALLS
        ja .end
        jmp new_ball
.end:   mov byte [state], ST_OVER
        mov ax, [score]             ; 最高点
        mov dx, [score+2]
        cmp dx, [high+2]
        ja .h
        jb .n
        cmp ax, [high]
        jbe .n
.h:     mov [high], ax
        mov [high+2], dx
.n:     mov byte [msg_t], 0
        call show_panel
        mov byte [hits+K_SPACE], 0
        jmp main_loop

; ============================================================
;  おわり: 借りたものを返して TKx86 へ
; ============================================================
quit:
        call snd_off
        mov al, 36h
        out 43h, al
        xor al, al
        out 40h, al
        out 40h, al
        cli
        push es
        xor ax, ax
        mov es, ax
        mov ax, [old9]
        mov [es:9*4], ax
        mov ax, [old9+2]
        mov [es:9*4+2], ax
        pop es
        sti
        mov ax, 0003h
        int 10h
        int 20h

; ============================================================
;  球を1字動かす
; ============================================================
move_ball:
        call erase_ball
        mov dl, [dirx]
        mov dh, [diry]
        call can_go
        jnc .go
        call hit                    ; 当たった: 点数・音
        cmp byte [kick], 0          ; ▲ なら、まっすぐ上へ
        je .rnd
        mov byte [kick], 0
        mov dx, 0FF00h
        jmp .new
.rnd:
        mov cx, 48                  ; 空いている向きを、乱数でさがす
.try:   push cx
        mov bl, 6
        call rand_mod
        xor ah, ah
        shl ax, 1
        mov si, ax
        mov dx, [dirs+si]
        call can_go
        pop cx
        jnc .new
        loop .try
        jmp draw_ball               ; どこへも行けない (次の回にまたさがす)
.new:   mov [dirx], dl
        mov [diry], dh
.go:    add [bx_], dl
        add [by_], dh
        call lane
        jmp draw_ball

; can_go: DL,DH の向きへ進めるか。CF=1 なら当たる ([hitpos]=当たる所)
can_go:
        mov bh, [bx_]
        mov bl, [by_]
        add bh, dl
        add bl, dh
        mov [hitpos], bx
        call is_solid
        jc .no
        cmp dl, 0                   ; まっすぐなら、それでよい
        je .yes
        mov bh, [bx_]               ; ななめ: 両どなりがふさがっていたら通れない
        add bh, dl
        mov bl, [by_]
        call is_solid
        jnc .yes
        mov bh, [bx_]
        mov bl, [by_]
        add bl, dh
        call is_solid
        jnc .yes
        mov [hitpos], bx
.no:    stc
        ret
.yes:   clc
        ret

; is_solid: (BH,BL) に物があるか。CF=1 ある。AL=その字
is_solid:
        call map_addr
        mov al, [map+di]
        cmp al, ' '
        je .free
        cmp bl, 4                   ; 4行目の文字 (T K X 8 6) は通りぬける
        jne .solid
        cmp al, '0'
        jb .solid
        cmp al, 'Z'
        jbe .free
.solid: stc
        ret
.free:  clc
        ret

; ------------------------------------------------------------
;  hit: [hitpos] の物に当たった
; ------------------------------------------------------------
hit:
        mov bx, [hitpos]
        call map_addr
        mov al, [map+di]
        cmp al, C_TARGET
        je .target
        cmp al, C_JEWEL
        je .jewel
        cmp al, C_KICK
        je .kick
        cmp al, G_BS
        je .sling
        cmp al, G_SL
        je .sling
        cmp al, G_TL
        jb .wall
        cmp al, G_BC
        ja .wall
        cmp al, 0C4h                ; ─ と ╚ ╔ は、ただの壁
        je .wall
        cmp al, 0C8h
        je .wall
        cmp al, 0C9h
        je .wall

        ; ---- バンパー ----
        xor si, si                  ; 左=0 中=1 右=2
        cmp bh, 9
        jb .b
        inc si
        cmp bh, 14
        jb .b
        inc si
.b:     mov byte [flash+si], FLASH_TICKS
        mov ah, INV
        call paint_bumper
        mov ax, P_BUMPER
        call add_score
        mov ax, 1500
        mov cl, 4
        jmp snd_on

.jewel: mov byte [flash+3], FLASH_TICKS
        mov ah, INV
        call set_cell
        mov ax, P_JEWEL
        call add_score
        mov ax, 700
        mov cl, 8
        jmp snd_on

.sling: mov ax, P_SLING
        call add_score
        mov ax, 2600
        mov cl, 2
        jmp snd_on

.kick:  mov al, ' '                 ; ▲ は1回で消える
        mov ah, NORM
        call set_cell
        mov byte [kick], 1
        mov ax, 1800
        mov cl, 10
        jmp snd_on

.wall:  mov ax, 5000
        mov cl, 1
        jmp snd_on

.target:                            ; ■ は消える。3つ消したらボーナス
        mov al, ' '
        mov ah, NORM
        call set_cell
        xor si, si
        cmp bh, 10
        jb .t
        inc si
.t:     push si
        mov ax, P_TARGET
        call add_score
        pop si
        inc byte [downs+si]
        cmp byte [downs+si], 3
        jne .t1
        mov ax, P_BANK
        call add_score
        mov si, s_bank
        call message
        mov ax, 900
        mov cl, 14
        jmp snd_on
.t1:    mov ax, 1100
        mov cl, 5
        jmp snd_on

; ------------------------------------------------------------
;  lane: 上の通り道 (T K X 8 6)。5つそろえるとボーナス
; ------------------------------------------------------------
lane:
        cmp byte [by_], 4
        jne .r
        mov al, [bx_]
        sub al, 2
        xor ah, ah
        mov cl, 2
        shr ax, cl
        cmp ax, 4
        ja .r
        mov si, ax
        cmp byte [lit+si], 0
        jne .r
        mov byte [lit+si], 1
        mov ah, INV
        call paint_letter
        mov ax, P_LANE
        call add_score
        mov ax, 1300
        mov cl, 4
        call snd_on
        xor si, si
        mov cx, 5
.c:     cmp byte [lit+si], 0
        je .r
        inc si
        loop .c
        mov ax, P_TKX86
        call add_score
        mov si, s_tkx
        call message
        mov byte [lit_t], 60        ; 1秒後に消灯して、また最初から
        mov ax, 800
        mov cl, 24
        call snd_on
.r:     ret

paint_letter:                       ; SI=何番目 AH=色
        mov bx, si
        shl bx, 1
        shl bx, 1
        add bl, 3
        mov bh, bl
        mov bl, 4
        mov al, [letters+si]
        jmp set_cell

; ------------------------------------------------------------
;  effects: 光の消灯、■ の立て直し、知らせの片づけ
; ------------------------------------------------------------
effects:
        xor si, si
.f:     cmp byte [flash+si], 0
        je .n
        dec byte [flash+si]
        jnz .n
        mov ah, NORM
        cmp si, 3
        je .j
        push si
        call paint_bumper
        pop si
        jmp .n
.j:     mov bx, 11*256 + 16
        mov al, C_JEWEL
        call set_cell
.n:     inc si
        cmp si, 4
        jb .f

        cmp byte [lit_t], 0
        je .b0
        dec byte [lit_t]
        jnz .b0
        xor si, si
.l:     mov byte [lit+si], 0
        mov ah, NORM
        push si
        call paint_letter
        pop si
        inc si
        cmp si, 5
        jb .l

.b0:    cmp byte [downs], 3         ; 球がその列にいない時に立て直す
        jne .b1
        cmp byte [bx_], 2
        je .b1
        mov byte [downs], 0
        mov bh, 2
        call raise_bank
.b1:    cmp byte [downs+1], 3
        jne .m
        cmp byte [bx_], 20
        je .m
        mov byte [downs+1], 0
        mov bh, 20
        call raise_bank

.m:     cmp byte [msg_t], 0
        je .r
        dec byte [msg_t]
        jnz .r
        mov si, s_blank15
        mov bx, 25*256 + 12
        jmp put_z
.r:     ret

raise_bank:                         ; BH=列
        mov bl, 12
.l:     mov al, C_TARGET
        mov ah, NORM
        call set_cell
        inc bl
        cmp bl, 15
        jb .l
        mov bl, 22                  ; 同じ側の ▲ も戻る
set_kick:
        mov al, C_KICK
        mov ah, NORM
        jmp set_cell

paint_bumper:                       ; SI=何番目 AH=色
        shl si, 1
        mov bx, [bump_pos+si]
        mov si, bumper
        mov dx, 3
.r:     mov cx, 3
.c:     mov al, [si]
        inc si
        call set_cell
        inc bh
        loop .c
        sub bh, 3
        inc bl
        dec dx
        jnz .r
        ret

; ============================================================
;  フリッパー  (SI=0 左 / 1 右)
; ============================================================
flippers:
        mov al, [keys+K_Z]
        or al, [keys+K_LEFT]
        mov ah, [hits+K_Z]
        or ah, [hits+K_LEFT]
        mov byte [hits+K_Z], 0
        mov byte [hits+K_LEFT], 0
        xor si, si
        call .one
        mov al, [keys+K_SLASH]
        or al, [keys+K_RIGHT]
        mov ah, [hits+K_SLASH]
        or ah, [hits+K_RIGHT]
        mov byte [hits+K_SLASH], 0
        mov byte [hits+K_RIGHT], 0
        mov si, 1

.one:   cmp byte [up+si], 0
        jne .isup
        or ah, ah                   ; 下がっていて、押されたら上げる
        jz .r
        mov byte [up+si], 1
        mov byte [up_t+si], 0
        call paint_flip
        mov ax, 4200
        mov cl, 1
        call snd_on
        jmp .strike
.isup:  cmp byte [up_t+si], 255
        je .u
        inc byte [up_t+si]
.u:     or al, al
        jnz .strike
        cmp byte [up_t+si], MIN_UP
        jb .strike
        mov byte [up+si], 0         ; はなしたら下げる
        call paint_flip
        cmp byte [state], ST_PLAY   ; 下げた所に球があれば、上にのせる
        jne .r
        mov bh, [bx_]
        mov bl, [by_]
        call is_solid
        jnc .d
        dec byte [by_]
.d:     jmp draw_ball
.r:     ret

.strike:                            ; 上げた直後なら、近くの球を打ち返す
        cmp byte [state], ST_PLAY
        jne .r
        cmp byte [up_t+si], HIT_TICKS
        ja .r
        cmp byte [diry], 0          ; 落ちてくる球だけ
        jl .r
        mov al, [bx_]
        or si, si
        jz .l
        mov ah, 22                  ; 右は左と鏡うつし
        sub ah, al
        mov al, ah
.l:     sub al, 6                   ; 0〜3 = 根もとから先
        cmp al, 3
        ja .r
        xor ah, ah
        mov di, ax
        mov al, [by_]
        mov ah, [up_row+di]         ; 上がったフリッパーの行
        sub ah, 3
        cmp al, ah                  ; その3行上から、
        jb .r
        cmp al, [down_row+di]       ; 下がった時の行まで
        ja .r
        push ax
        call erase_ball
        pop ax
        add ah, 2                   ; フリッパーより下なら、すぐ上へ
        cmp al, ah
        jbe .ok
        mov [by_], ah
.ok:    mov al, [aim+di]
        or si, si
        jz .a
        neg al
.a:     mov [dirx], al
        mov byte [diry], -1
        mov byte [step], STEP_TICKS
        call draw_ball
        mov ax, 2000
        mov cl, 4
        jmp snd_on

; paint_flip: フリッパー SI を、今の向きで地図と画面に描く
paint_flip:
        push si
        mov di, si
        mov cl, 4                   ; 左右で 16 バイトずつ
        shl di, cl
        mov bp, di
        push bp
        add bp, flip_down           ; まず両方の形を消す
        mov dl, 0
        call .shape
        pop bp
        push bp
        add bp, flip_up
        call .shape
        pop bp
        mov dl, 1
        cmp byte [up+si], 0
        jne .u
        add bp, flip_down
        jmp .d
.u:     add bp, flip_up
.d:     call .shape
        pop si
        ret
.shape: mov cx, 4                   ; DL=0 消す / 1 描く
.l:     mov bx, [ds:bp]
        mov al, ' '
        or dl, dl
        jz .e
        mov al, [ds:bp+2]
.e:     mov ah, NORM
        call set_cell
        add bp, 3
        loop .l
        ret

; ============================================================
;  台と右の表示を作る
; ============================================================
build_table:
        mov byte [downs], 0
        mov byte [downs+1], 0
        mov byte [lit_t], 0
        mov word [lit], 0
        mov word [lit+2], 0
        mov byte [lit+4], 0
        mov word [flash], 0
        mov word [flash+2], 0
        mov byte [up], 0
        mov byte [up+1], 0
        mov si, table
        xor bx, bx
.r:     xor bh, bh
.c:     mov al, ' '
        cmp bh, 24
        jae .p
        mov al, [si]
        inc si
.p:     mov ah, NORM
        call set_cell
        inc bh
        cmp bh, 40
        jb .c
        inc bl
        cmp bl, 25
        jb .r
        xor si, si
        call paint_flip
        mov si, 1
        call paint_flip
        xor si, si
.b:     push si
        mov ah, NORM
        call paint_bumper
        pop si
        inc si
        cmp si, 3
        jb .b
        mov di, panel               ; 右の決まった文字
.t:     mov bx, [di]
        or bx, bx
        jz .e
        lea si, [di+2]
        call put_z
        inc si                      ; put_z は 0 の所で止まる
        mov di, si
        jmp .t
.e:     mov si, s_title             ; 題は反転で
        mov bx, 25*256 + 1
        mov ah, INV
        jmp put_za

show_panel:                         ; 点・最高点・残り・案内
        call show_score
        mov ax, [high]
        mov dx, [high+2]
        mov bx, 32*256 + 5
        call put_num
        mov bx, 32*256 + 7          ; いま何球目か
        mov al, [ball_no]
        cmp al, BALLS
        jbe .n
        mov al, BALLS
.n:     add al, '0'
        mov ah, NORM
        call set_cell
        mov si, s_start
        cmp byte [state], ST_OVER
        jne .s
        mov si, s_over
        mov bx, 25*256 + 10
        mov ah, INV
        call put_za
        mov si, s_again
        jmp .p
.s:     push si
        mov si, s_blank15
        mov bx, 25*256 + 10
        call put_z
        pop si
.p:     mov bx, 25*256 + 12
        jmp put_z

show_score:
        mov ax, [score]
        mov dx, [score+2]
        mov bx, 32*256 + 3
        jmp put_num

message:                            ; SI=文。右に2秒出す
        mov byte [msg_t], MSG_TICKS
        mov bx, 25*256 + 12
        jmp put_z

add_score:                          ; AX を足す
        add [score], ax
        adc word [score+2], 0
        push bx
        push si
        call show_score
        pop si
        pop bx
        ret

open_gate:
        mov al, ' '
        jmp gate
close_gate:
        mov al, C_GATE
gate:   mov ah, NORM
        mov bx, GATE_X*256 + 1
.l:     call set_cell
        inc bl
        cmp bl, 4
        jb .l
        ret

; ============================================================
;  字を書く
; ============================================================
map_addr:                           ; (BH=列,BL=行) → DI=何番目の字か
        push ax
        mov al, 40
        mul bl
        add al, bh
        adc ah, 0
        mov di, ax
        pop ax
        ret

set_cell:                           ; AL=字 AH=色 を地図と画面に。DI 以外は変えない
        call map_addr
        mov [map+di], al
        mov [attr+di], ah
        jmp poke_cell
poke_cell:                          ; 画面だけ
        push es
        push ax
        mov ax, 0B800h
        mov es, ax
        pop ax
        shl di, 1
        mov [es:di], ax
        pop es
        ret

draw_ball:
        push ax
        push bx
        push di
        mov bh, [bx_]
        mov bl, [by_]
        call map_addr
        mov ah, [attr+di]           ; 光っている文字の上では、色も合わせる
        mov al, G_BALL
        call poke_cell
        pop di
        pop bx
        pop ax
        ret

erase_ball:
        push ax
        push bx
        push di
        mov bh, [bx_]
        mov bl, [by_]
        call map_addr
        mov al, [map+di]
        mov ah, [attr+di]
        call poke_cell
        pop di
        pop bx
        pop ax
        ret

put_z:  mov ah, NORM                ; SI=0 で終わる文 を (BH,BL) から
put_za: mov al, [si]
        or al, al
        jz .e
        push di
        call set_cell
        pop di
        inc si
        inc bh
        jmp put_za
.e:     ret

put_num:                            ; DX:AX を右づめ7桁で (BH,BL) から
        push bx
        mov di, numbuf+7
        mov byte [di], 0
.d:     push ax                     ; 32ビット ÷10
        mov ax, dx
        xor dx, dx
        mov cx, 10
        div cx
        mov bx, ax
        pop ax
        div cx
        add dl, '0'
        dec di
        mov [di], dl
        mov dx, bx
        mov cx, ax
        or cx, dx
        jnz .d
.s:     cmp di, numbuf
        je .p
        dec di
        mov byte [di], ' '
        jmp .s
.p:     pop bx
        mov si, numbuf
        jmp put_z

; ============================================================
;  乱数
; ============================================================
rand_mod:                           ; AL = 0〜BL-1 (DX はこわさない)
        push dx
        mov ax, [seed]
        mov dx, 25173
        mul dx
        add ax, 13849
        mov [seed], ax
        mov al, ah
        xor ah, ah
        div bl
        mov al, ah
        pop dx
        ret

; ============================================================
;  時間と音
; ============================================================
wait_tick:
.w:     call read_pit
        mov bx, [pit_last]
        mov [pit_last], ax
        sub bx, ax
        add [pit_acc], bx
        jnc .c
        mov word [pit_acc], 0FFFFh
.c:     cmp word [pit_acc], FRAME
        jb .w
        sub word [pit_acc], FRAME
        cmp word [pit_acc], FRAME
        jb .ok
        mov word [pit_acc], 0
.ok:    cmp byte [hits+K_ESC], 0
        je .s
        mov sp, 0                   ; どこから来ても、はじめのスタックに戻す
        jmp quit
.s:     inc word [seed]             ; 遊ぶ人の間合いでも、乱数が変わる
        cmp byte [snd_len], 0
        je .r
        dec byte [snd_len]
        jnz .r
        call snd_off
.r:     ret

read_pit:
        cli
        xor al, al
        out 43h, al
        in al, 40h
        mov ah, al
        in al, 40h
        xchg al, ah
        sti
        nop                         ; ここでキーの割り込みを確実に受け取る
        nop
        ret

snd_on:                             ; AX=割る数 CL=長さ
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
        mov [snd_len], cl
        ret

snd_off:
        in al, 61h
        and al, 0FCh
        out 61h, al
        mov byte [snd_len], 0
        ret

; ============================================================
;  キーボード (INT 9)。keys=押されている間 / hits=新しく押された記録
; ============================================================
kbd_isr:
        push ax
        push bx
        in al, 60h
        cmp al, 0E0h
        je .done
        cmp al, 0E1h
        je .done
        mov bl, al
        and bx, 007Fh
        test al, 80h
        jnz .up
        cmp byte [cs:keys+bx], 0    ; 押しっぱなしのくり返しは数えない
        jne .done
        mov byte [cs:keys+bx], 1
        mov byte [cs:hits+bx], 1
        jmp .done
.up:    mov byte [cs:keys+bx], 0
.done:  mov al, 20h
        out 20h, al
        pop bx
        pop ax
        iret

; ============================================================
;  自作の字を VGA の字の記憶場所へ直接書く
; ============================================================
load_font:
        mov si, fnt_on
        call vga_regs
        push es
        mov ax, 0A000h
        mov es, ax
        mov si, glyphs
        mov dx, NGLYPH
.g:     lodsb
        xor ah, ah
        mov cl, 5
        shl ax, cl
        mov di, ax
        mov cx, 16
        rep movsb
        dec dx
        jnz .g
        pop es
        mov si, fnt_off
vga_regs:                           ; 3C4h へ4つ、3CEh へ3つ
        cli
        mov dx, 3C4h
        mov cx, 4
.a:     lodsw
        out dx, ax
        loop .a
        mov dx, 3CEh
        mov cx, 3
.b:     lodsw
        out dx, ax
        loop .b
        sti
        ret
fnt_on:  dw 0100h, 0402h, 0704h, 0300h, 0204h, 0005h, 0406h
fnt_off: dw 0100h, 0302h, 0304h, 0300h, 0004h, 1005h, 0E06h

; ============================================================
;  表
; ============================================================
dirs:   db -1,-1,  0,-1,  1,-1,  -1,1,  0,1,  1,1      ; 横,縦

bump_pos: dw 5*256+7, 10*256+10, 15*256+7
bumper: db G_TL,G_BH,G_TR, G_BV,G_BC,G_BV, G_BL,G_BH,G_BR
letters: db 'TKX86'

; フリッパー: 行,列,字 ×4 (根もと→先)。左右それぞれ 16 バイト
flip_down: db 21,6,C_HIGH, 21,7,C_LOW, 22,8,C_HIGH, 22,9,C_LOW
           times 4 db 0
           db 21,16,C_HIGH, 21,15,C_LOW, 22,14,C_HIGH, 22,13,C_LOW
           times 4 db 0
flip_up:   db 21,6,C_HIGH, 20,7,C_LOW, 20,8,C_HIGH, 19,9,C_LOW
           times 4 db 0
           db 21,16,C_HIGH, 20,15,C_LOW, 20,14,C_HIGH, 19,13,C_LOW
           times 4 db 0
up_row:   db 21,20,20,19
down_row: db 21,21,22,22
aim:      db 1,1,0,-1               ; 根もとで打つと向こう側へ、先で打つと手前へ

; 台 (24字×25行)。バンパーとフリッパーは後から描く
B       equ C_TARGET
J       equ C_JEWEL
table:
        db ' ',0C9h
        times 21 db 0CDh
        db 0BBh
        %macro BLANK 0
        db ' ',0BAh
        times 21 db ' '
        db 0BAh
        %endmacro
        BLANK                                   ; 1 (右上の GATE は発射後に閉まる)
        BLANK                                   ; 2
        db ' ',0BAh,'   ',0B3h,'   ',0B3h,'   ',0B3h,'   ',0B3h,'     ',0BAh    ; 3
        db ' ',0BAh,' T ',0B3h,' K ',0B3h,' X ',0B3h,' 8 ',0B3h,' 6 ',0B3h,' ',0BAh ; 4
        %macro ROW 0                            ; 発射の通路つきの行
        db ' ',0BAh
        times 19 db ' '
        db 0B3h,' ',0BAh
        %endmacro
        %rep 7
        ROW                                     ; 5〜11
        %endrep
        %rep 3                                  ; 12〜14  ■
        db ' ',0BAh,B
        times 17 db ' '
        db B,0B3h,' ',0BAh
        %endrep
        ROW                                     ; 15
        db ' ',0BAh                             ; 16  ◆
        times 9 db ' '
        db J
        times 9 db ' '
        db 0B3h,' ',0BAh
        %rep 2                                  ; 17〜18  左右は落ちる道
        db ' ',0BAh,' ',0B3h
        times 15 db ' '
        db 0B3h,' ',0B3h,' ',0BAh
        %endrep
        db ' ',0BAh,' ',0B3h,G_BS               ; 19  坂
        times 13 db ' '
        db G_SL,0B3h,' ',0B3h,' ',0BAh
        db ' ',0BAh,' ',0B3h,' ',G_BS           ; 20
        times 11 db ' '
        db G_SL,' ',0B3h,' ',0B3h,' ',0BAh
        db ' ',0BAh,' ',0B3h                    ; 21
        times 15 db ' '
        db 0B3h,' ',0B3h,' ',0BAh
        ROW                                     ; 22
        db ' ',0BAh                             ; 23
        times 19 db ' '
        db 0B3h,0CDh,0BAh
        db ' ',0C8h                             ; 24
        times 19 db 0CDh
        db 0CFh,0CDh,0BCh

%if $-table != 24*25
%error table size
%endif

%macro T 3+                                     ; 行, 列, 文
        db %1,%2,%3,0
%endmacro
panel:
        T 3,25,'SCORE'
        T 5,25,'HIGH'
        T 7,25,'BALL'
        T 7,33,'/3'
        T 14,25,G_BC,'          100'
        T 15,25,C_TARGET,'          500'
        T 16,25,C_JEWEL,'         1000'
        T 17,25,C_TARGET,C_TARGET,C_TARGET,'       3000'
        T 18,25,'TKX86     5000'
        T 20,25,'[Z]  LEFT'
        T 21,25,'[/]  RIGHT'
        T 23,25,'[Esc]  QUIT'
        dw 0
s_title:   db ' PINBALL ',0
s_start:   db '[Space]  START',0
s_again:   db '[Space]  AGAIN',0
s_over:    db ' GAME OVER ',0
s_bank:    db C_TARGET,C_TARGET,C_TARGET,'  +3000   ',0
s_tkx:     db 'TKX86  +5000  ',0
s_blank15: db '               ',0

NGLYPH  equ 11
glyphs: db G_TL, 0,0,0,0,0,0,0, 07h,08h,10h,10h,10h,10h,10h,10h,10h
        db G_TR, 0,0,0,0,0,0,0, 0C0h,20h,10h,10h,10h,10h,10h,10h,10h
        db G_BL, 10h,10h,10h,10h,10h,10h,08h,07h, 0,0,0,0,0,0,0,0
        db G_BR, 10h,10h,10h,10h,10h,10h,20h,0C0h, 0,0,0,0,0,0,0,0
        db G_BH, 0,0,0,0,0,0,0, 0FFh, 0,0,0,0,0,0,0,0
        db G_BV, 10h,10h,10h,10h,10h,10h,10h,10h,10h,10h,10h,10h,10h,10h,10h,10h
        db G_BC, 0,0,0, 18h,3Ch,3Ch,66h,66h,66h,66h,3Ch,3Ch,18h, 0,0,0
        db G_BALL, 0,0, 18h,3Ch,3Ch,7Eh,7Eh,7Eh,7Eh,7Eh,7Eh,3Ch,3Ch,18h, 0,0
        db G_BS, 80h,80h,40h,40h,20h,20h,10h,10h,08h,08h,04h,04h,02h,02h,01h,01h
        db G_SL, 01h,01h,02h,02h,04h,04h,08h,08h,10h,10h,20h,20h,40h,40h,80h,80h
        db C_TARGET, 0,0, 7Eh,7Eh,7Eh,7Eh,7Eh,7Eh,7Eh,7Eh,7Eh,7Eh,7Eh,7Eh, 0,0

; ============================================================
;  変数 (ファイルには入らない)
; ============================================================
section .bss
alignb 2
vars_start:
high:       resw 2                  ; 最高点 (TKx86 に戻ると消える)
old9:       resw 2
seed:       resw 1
pit_last:   resw 1
pit_acc:    resw 1
score:      resw 2
hitpos:     resw 1
kick:       resb 1
state:      resb 1
ball_no:    resb 1
bx_:        resb 1
by_:        resb 1
dirx:       resb 1
diry:       resb 1
step:       resb 1
orbit:      resb 1
snd_len:    resb 1
msg_t:      resb 1
lit_t:      resb 1
lit:        resb 5
downs:      resb 2
flash:      resb 4
up:         resb 2
up_t:       resb 2
numbuf:     resb 8
keys:       resb 128
hits:       resb 128
map:        resb 1000
attr:       resb 1000
vars_end:
