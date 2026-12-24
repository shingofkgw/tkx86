; ============================================================
;  TRAC 10  -  TKx86 External program (P)
;
;  1974年のアタリのアーケードゲーム Gran Trak 10 を文字画面で再現する試み。
;  得点や時間はなく「運転する体験」だけ: 走る・曲がる・ギア・ブレーキ・壁でスピン。
;  コースの点の並びは、アーケードの画面から写したもの。コードはすべてオリジナル。
;
;  組み立て : nasm -f bin -i src/ src/trac10.asm -o bin/tkx86p.bin
;
;  操作 : Space=アクセル  左Shift=ブレーキ  ←→=ハンドル
;         ↑↓=ギア (R・1・2・3)  Esc=TKx86へ戻る
;
;  しくみ:
;   ・80字モードのまま、字の高さを13ドットにして 80×30行 にする
;     (コースの点が、横2字・縦1行ごとに1つ ⇔ 原作の点の並び 80×30)
;   ・コースの点は自作の字 C0h(点) C1h(太い点)
;   ・車は、車が重なる 3×2字 の字の形を毎コマ描き換えて(C8h〜CDh)、1ドット単位で動かす
;   ・自作の字は C0h〜DFh に置く(9ドット目が隣とつながる範囲)
;   ・1コマ = 画面の書き換え1回 (VGA の垂直帰線を待つ。テキストモードで約70回/秒)
;   ・キーボードは自前で読む(INT 9)。BIOS には回さない
; ============================================================

cpu 8086
bits 16
org 0

; ファイルの並び: 先にコード(start から)、そのあとにデータ (section .data)

; ---------------- 調整用の数字 (ここを変えると走り心地が変わる) ----------------
; 速さの単位: 1/256 ドット/コマ   角度: 256 で1回転

TURN         equ 2          ; ハンドルを切っている間、1コマに回る角度 (2 = 1周 約1.8秒)
COAST        equ 6          ; アクセルを離したときの減速 (離すだけでカーブに備えられる)
BRAKE        equ 16         ; ブレーキの減速
ENG_BRAKE    equ 6          ; ギアを下げたときなど、ギアの最高速度を超えているときの減速
SKID_MIN     equ 330        ; これより速いと、ブレーキ+ハンドルで横すべりする (3速だけ)
SKID_FOLLOW  equ 5          ; すべっていないとき、進む向きが車の向きに追いつく速さ
CRASH_TIME   equ 70         ; ぶつかって動けないコマ数 (70 = 約1秒)
HIT_R2       equ 225        ; 車の中心と点の距離の2乗がこれ未満ならぶつかる (半径15)

section .data
;                 R     1     2     3
gear_max:    dw -128,  154,  282,  435     ; ギアごとの最高速度 (R はバック)  1速だけで1周できる速さ
gear_acc:    dw    8,   14,    9,    6     ; ギアごとの加速 (すぐ最高速度に届く)

START_X      equ 364        ; スタート位置 (ドット)  下のレーン、真ん中の少し右
START_Y      equ 344
START_ANG    equ 192        ; 左向き

; ---------------- キーの番号 (スキャンコード) ----------------
K_ESC        equ 01h
K_SPACE      equ 39h
K_LSHFT      equ 2Ah
K_RSHFT      equ 36h
K_UP         equ 48h
K_DOWN       equ 50h
K_LEFT       equ 4Bh
K_RIGHT      equ 4Dh

; ---------------- 画面 ----------------
COLS         equ 80
ROWS         equ 31         ; 30行 + 下のはみ出し1行(いつも空)
CH_H         equ 13         ; 字の高さ (ドット)
C_DOT        equ 0C0h
C_WIDE       equ 0C1h
C_CAR        equ 0C8h       ; C8h〜CDh: 車の重なる 3×2字
AT_DOT       equ 0Fh        ; 明るい白
AT_TEXT      equ 07h        ; 白

%include "track.inc"
%include "car.inc"
%include "trig.inc"

; 字の形 (13行)
glyph_dot:   db 0,0,0,0,0, 18h,18h,18h, 0,0,0,0,0
glyph_wide:  db 0,0,0,0,0, 3Ch,3Ch,3Ch, 0,0,0,0,0

txt_left1:   db "GEAR  ", 0
txt_rev:     db "REVERSE", 0
txt_norev:   db "       ", 0
txt_left2:   db "SPACE:GAS   SHIFT:BRAKE", 0
txt_right1:  db 1Bh, 1Ah, ":STEER   ", 18h, 19h, ":GEAR", 0
txt_right2:  db "ESC:EXIT       TRAC 10", 0
gear_ch:     db "R123"

; ============================================================
section .text
start:
        cld
        push es                     ; 乱数のたね = BIOS の時計
        xor ax, ax
        mov es, ax
        mov ax, [es:046Ch]
        mov [seed], ax

        cli                         ; キーボード(INT 9)を自分のものにする
        mov ax, [es:9*4]
        mov [old9], ax
        mov ax, [es:9*4+2]
        mov [old9+2], ax
        mov word [es:9*4], kbd_isr
        mov [es:9*4+2], cs
        sti
        pop es

        mov ah, 01h                 ; カーソルを消す
        mov cx, 2000h
        int 10h

        call wait_retrace
        call set_13                 ; 字の高さを13ドットに (80×30行)
        call load_font
        call build_bg
        call draw_bg

        mov word [cx_], START_X     ; 車を置く
        mov word [cx_f], 8000h
        mov word [cy_], START_Y
        mov word [cy_f], 8000h
        mov byte [ang], START_ANG
        mov byte [tang], START_ANG
        mov byte [gear], 1
        mov word [speed], 0
        mov byte [old_ok], 0
        call clear_hist
        call draw_gear

; ============================================================
;  毎コマのくり返し
; ============================================================
main_loop:
        call wait_retrace           ; 帰線のあいだに描く
        call draw_car
        cmp byte [hits+K_ESC], 0
        jne quit
        call update
        call snd_tick
        jmp main_loop

quit:
        call snd_off
        cli                         ; キーボードを BIOS に返す
        push es
        xor ax, ax
        mov es, ax
        mov ax, [old9]
        mov [es:9*4], ax
        mov ax, [old9+2]
        mov [es:9*4+2], ax
        pop es
        sti
        mov ax, 0003h               ; 画面を元に戻す (字の形・高さも標準に戻る)
        int 10h
        int 20h                     ; TKx86 へ戻る

; ============================================================
;  動き (1コマぶん)
; ============================================================
update:
        ; ---- ギア (押した瞬間だけ) ----
        cmp byte [hits+K_UP], 0
        je .g1
        mov byte [hits+K_UP], 0
        cmp byte [gear], 3
        jae .g1
        inc byte [gear]
        call draw_gear
.g1:    cmp byte [hits+K_DOWN], 0
        je .g2
        mov byte [hits+K_DOWN], 0
        cmp byte [gear], 0
        je .g2
        dec byte [gear]
        call draw_gear
.g2:
        ; ---- ぶつかった後 ----
        cmp word [crash_t], 0
        je .drive
        dec word [crash_t]
        mov ax, [spin_left]         ; スピン中: だんだんゆっくり回る
        or ax, ax
        jz .steer_only
        mov cl, 3
        shr ax, cl
        cmp ax, 2
        jae .sp1
        mov ax, 2
.sp1:   cmp ax, [spin_left]
        jbe .sp2
        mov ax, [spin_left]
.sp2:   sub [spin_left], ax
        add [ang], al
        mov al, [ang]
        mov [tang], al
        ret
.steer_only:                        ; 回り終わったら、向きだけは変えられる
        call steer
        mov al, [ang]
        mov [tang], al
        ret

.drive:
        call steer

        ; ---- アクセル・惰性 ----
        mov bl, [gear]
        xor bh, bh
        shl bx, 1
        mov dx, [gear_max+bx]       ; DX = 目標の速さ
        mov cx, [gear_acc+bx]       ; CX = 加速
        mov ax, [speed]
        cmp byte [keys+K_SPACE], 0
        jne .gas
        ; アクセルなし: 0 に向かってゆっくり。ギアの最高速度を超えていればエンジンブレーキ
        xor dx, dx
        mov cx, COAST
        mov bl, [gear]
        or bl, bl
        jz .toward                  ; R のときは惰性だけ
        mov bx, [speed]
        or bx, bx
        jle .toward
        xor bh, bh
        mov bl, [gear]
        shl bx, 1
        mov bx, [gear_max+bx]
        cmp [speed], bx
        jle .toward
        mov dx, bx                  ; 最高速度まで、エンジンブレーキで
        mov cx, ENG_BRAKE
        jmp .toward
.gas:   cmp ax, dx                  ; 目標より速いとき(ギアを下げた等)はエンジンブレーキ
        jle .toward
        cmp byte [gear], 0
        je .toward
        mov cx, ENG_BRAKE
.toward:                            ; AX を DX に向けて CX だけ動かす
        call approach
        mov [speed], ax

        ; ---- ブレーキ ----
        cmp byte [keys+K_LSHFT], 0
        je .nob
        xor dx, dx
        mov cx, BRAKE
        call approach
        mov [speed], ax
.nob:
        ; ---- 進む向き (ブレーキ+ハンドルで横すべり) ----
        mov al, 0
        cmp byte [keys+K_LSHFT], 0
        je .follow
        cmp byte [keys+K_LEFT], 0
        jne .maybe
        cmp byte [keys+K_RIGHT], 0
        je .follow
.maybe: mov ax, [speed]
        or ax, ax
        jns .ab
        neg ax
.ab:    cmp ax, SKID_MIN
        ja .move                    ; すべっている: 進む向きは変えない
.follow:
        mov al, [ang]
        sub al, [tang]              ; 向きの差 (-128〜127)
        cmp al, SKID_FOLLOW
        jg .fpos
        cmp al, -SKID_FOLLOW
        jl .fneg
        mov al, [ang]
        mov [tang], al
        jmp .move
.fpos:  add byte [tang], SKID_FOLLOW
        jmp .move
.fneg:  sub byte [tang], SKID_FOLLOW

        ; ---- 動かす ----
.move:  mov bl, [tang]
        xor bh, bh
        mov al, [sin_x+bx]
        cbw
        imul word [speed]           ; DX:AX = 速さ × sin  (1/256×127)
        shl ax, 1
        rcl dx, 1                   ; ×2 → 1/65536 ドット単位
        mov si, [cx_f]
        mov di, [cx_]
        add si, ax
        adc di, dx
        mov [nx_f], si
        mov [nx], di
        mov bl, [tang]
        xor bh, bh
        mov al, [cos_y+bx]
        cbw
        imul word [speed]
        shl ax, 1
        rcl dx, 1
        mov si, [cy_f]
        mov di, [cy_]
        add si, ax
        adc di, dx
        mov [ny_f], si
        mov [ny], di

        mov ax, [nx]
        mov bx, [ny]
        call hit_test
        jc .crash
        mov ax, [nx]
        mov [cx_], ax
        mov ax, [nx_f]
        mov [cx_f], ax
        mov ax, [ny]
        mov [cy_], ax
        mov ax, [ny_f]
        mov [cy_f], ax
        mov bx, [hist_i]            ; 通ってきた場所を覚えておく (16コマぶん)
        mov ax, [cx_]
        mov [hist_x+bx], ax
        mov ax, [cy_]
        mov [hist_y+bx], ax
        add bx, 2
        and bx, 31
        mov [hist_i], bx
        ret

.crash: mov bx, [hist_i]            ; 16コマ前の場所まで戻す (壁から離して、向きを変える余裕を作る)
        mov ax, [hist_x+bx]
        or ax, ax
        jz .c0
        mov [cx_], ax
        mov ax, [hist_y+bx]
        mov [cy_], ax
        mov word [cx_f], 8000h
        mov word [cy_f], 8000h
        call clear_hist
.c0:    call find_escape            ; 抜け出せる向き (AL) を探す
        sub al, [ang]               ; そこまで回る量 + 1回転
        xor ah, ah
        add ax, 256
        mov [spin_left], ax
        mov word [speed], 0
        mov word [crash_t], CRASH_TIME
        mov ax, 7954                ; 150Hz の「ブッ」
        mov cl, 12
        call snd_on
        ret

; ------------------------------------------------------------
;  ぶつかったあと、スピンが止まる向きを決める (AL に返す)
;  ぶつかる前に進んでいた向き(tang)にいちばん近くて、前が空いている向きを選ぶ。
;  かすっただけなら壁に沿った向き、正面衝突なら壁から離れる向きになる
; ------------------------------------------------------------
find_escape:
        mov si, esc_offs
.try:   lodsb
        cmp al, 80h                 ; 表の終わり: 見つからなければ逆向き
        je .back
        add al, [tang]
        mov [fe_a], al
        mov word [fe_d], 8          ; 8・20・32・44ドット先が空いているか
.pr:    call .probe
        jc .try
        add word [fe_d], 12
        cmp word [fe_d], 44
        jbe .pr
        mov al, [fe_a]
        ret
.back:  mov al, [tang]
        add al, 128
        ret
.probe:                             ; fe_a の向きに fe_d 進んだ所がぶつかるなら CF=1
        push si
        mov bl, [fe_a]
        xor bh, bh
        mov al, [sin_x+bx]
        cbw
        imul word [fe_d]
        mov cl, 7
        sar ax, cl
        add ax, [cx_]
        push ax
        mov bl, [fe_a]
        xor bh, bh
        mov al, [cos_y+bx]
        cbw
        imul word [fe_d]
        mov cl, 7
        sar ax, cl
        add ax, [cy_]
        mov bx, ax
        pop ax
        call hit_test
        pop si
        ret

esc_offs:    db 0, 16, -16, 32, -32, 48, -48, 64, -64, 80, -80, 96, -96, 112, -112, 80h

; 通ってきた場所の記録を消す (0 = まだない)
clear_hist:
        push es
        push ds
        pop es
        mov di, hist_x
        mov cx, 32
        xor ax, ax
        rep stosw
        pop es
        mov word [hist_i], 0
        ret

; ハンドル
steer:  cmp byte [keys+K_LEFT], 0
        je .s1
        sub byte [ang], TURN
.s1:    cmp byte [keys+K_RIGHT], 0
        je .s2
        add byte [ang], TURN
.s2:    ret

; AX を DX に向けて最大 CX だけ近づける
approach:
        cmp ax, dx
        je .r
        jg .down
        add ax, cx
        cmp ax, dx
        jle .r
        mov ax, dx
        ret
.down:  sub ax, cx
        cmp ax, dx
        jge .r
        mov ax, dx
.r:     ret

; ------------------------------------------------------------
;  当たり判定: AX=横 BX=縦 (車の中心、ドット)。点に近ければ CF=1
; ------------------------------------------------------------
hit_test:
        mov [ht_x], ax
        mov [ht_y], bx
        mov ax, bx                  ; 調べる行: 中心の行 ±2
        mov cl, CH_H
        div cl                      ; (AX は 0〜400 なので AH=あまり, AL=行)
        xor ah, ah
        sub ax, 2
        jge .r0
        xor ax, ax
.r0:    mov [ht_r], ax
        add ax, 4
        cmp ax, 29
        jle .r1
        mov ax, 29
.r1:    mov [ht_r1], ax
        mov ax, [ht_x]              ; 調べる列: 中心の列 ±2
        mov cl, 3
        shr ax, cl
        sub ax, 2
        jge .c0
        xor ax, ax
.c0:    mov [ht_c0], ax
        add ax, 4
        cmp ax, 79
        jle .c1
        mov ax, 79
.c1:    mov [ht_c1], ax

.row:   mov ax, [ht_r]
        cmp ax, [ht_r1]
        jg .none
        mov dx, COLS
        mul dx
        mov si, ax                  ; SI = 行の先頭
        mov ax, [ht_r]              ; dy = (y - (行×13+6)) × 6/5
        mov cl, CH_H
        mul cl
        add ax, 6
        mov dx, [ht_y]
        sub dx, ax
        mov ax, dx
        mov cx, 6
        imul cx
        mov cx, 5
        idiv cx
        imul ax                     ; dy²
        mov [ht_dy2], ax
        mov bx, [ht_c0]
.col:   cmp bx, [ht_c1]
        jg .nextrow
        cmp byte [track_map+si+bx], 0
        je .nextcol
        mov ax, bx                  ; dx = x - (列×8+4)
        mov cl, 3
        shl ax, cl
        add ax, 4
        mov dx, [ht_x]
        sub dx, ax
        mov ax, dx
        imul ax
        add ax, [ht_dy2]
        cmp ax, HIT_R2
        jb .hit
.nextcol:
        inc bx
        jmp .col
.nextrow:
        inc word [ht_r]
        jmp .row
.none:  clc
        ret
.hit:   stc
        ret

; ============================================================
;  描く
; ============================================================

; 字の高さを13ドットにする (CRTC 09h: 1字の行数-1)
set_13:
        mov dx, 3D4h
        mov al, 09h
        out dx, al
        inc dx
        in al, dx
        and al, 0E0h
        or al, CH_H-1
        out dx, al
        ret

; 字の記憶場所(プレーン2)を A000 から見えるようにする / 戻す
font_on:
        cli
        mov dx, 3C4h
        mov ax, 0402h               ; プレーン2だけに書く
        out dx, ax
        mov ax, 0704h               ; 連続した番地として扱う
        out dx, ax
        mov dx, 3CEh
        mov ax, 0204h               ; プレーン2を読む
        out dx, ax
        mov ax, 0005h
        out dx, ax
        mov ax, 0406h               ; A000:0000 から見えるように
        out dx, ax
        ret
font_off:
        mov dx, 3C4h
        mov ax, 0302h
        out dx, ax
        mov ax, 0304h
        out dx, ax
        mov dx, 3CEh
        mov ax, 0004h
        out dx, ax
        mov ax, 1005h
        out dx, ax
        mov ax, 0E06h
        out dx, ax
        sti
        ret

load_font:
        call font_on
        push es
        mov ax, 0A000h
        mov es, ax
        mov si, glyph_dot
        mov di, C_DOT*32
        mov cx, CH_H
        rep movsb
        mov si, glyph_wide
        mov di, C_WIDE*32
        mov cx, CH_H
        rep movsb
        pop es
        call font_off
        ret

; 背景(コース・文字)を bg に作る: 1マス = 字+色 の2バイト
build_bg:
        mov di, bg
        mov cx, COLS*ROWS
        mov ax, (AT_TEXT<<8) | 20h
        push es
        push ds
        pop es
        rep stosw
        mov si, track_map
        mov di, bg
        mov cx, COLS*30
.t:     lodsb
        cmp al, 1
        jne .t2
        mov word [di], (AT_DOT<<8) | C_DOT
        jmp .t3
.t2:    cmp al, 2
        jne .t3
        mov word [di], (AT_DOT<<8) | C_WIDE
.t3:    add di, 2
        loop .t
        pop es
        mov si, txt_left1
        mov di, (2*COLS+3)*2
        call put_text
        mov si, txt_left2
        mov di, (3*COLS+3)*2
        call put_text
        mov si, txt_right1
        mov di, (2*COLS+53)*2
        call put_text
        mov si, txt_right2
        mov di, (3*COLS+53)*2
        call put_text
        ret

put_text:                           ; SI=文字列 DI=bg の中の位置
.l:     lodsb
        or al, al
        jz .e
        mov [bg+di], al
        add di, 2
        jmp .l
.e:     ret

; ギアの表示 (bg と画面の両方)
draw_gear:
        mov bl, [gear]
        xor bh, bh
        mov al, [gear_ch+bx]
        mov di, (2*COLS+3+6)*2
        mov [bg+di], al
        push es
        mov bx, 0B800h
        mov es, bx
        mov ah, AT_DOT
        mov [es:di], ax
        mov si, txt_norev           ; R のときは REVERSE と出す
        cmp byte [gear], 0
        jne .t
        mov si, txt_rev
.t:     add di, 4
.l:     lodsb
        or al, al
        jz .e
        mov [bg+di], al
        mov ah, AT_DOT
        stosw
        jmp .l
.e:     pop es
        ret

draw_bg:
        push es
        mov ax, 0B800h
        mov es, ax
        mov si, bg
        xor di, di
        mov cx, COLS*ROWS
        rep movsw
        pop es
        ret

; ------------------------------------------------------------
;  車を描く。車の重なる 3×2字 の字の形を作り直して、その字を画面に置く
; ------------------------------------------------------------
draw_car:
        mov ax, [cx_]               ; 絵の左上 (車の絵は 14×12 ドット、中心は 7,6)
        sub ax, 7
        mov bx, ax
        mov cl, 3
        shr ax, cl
        mov [dc_c], ax              ; 左の列
        and bl, 7
        mov [dc_sx], bl             ; 列の中のずれ (0〜7)
        mov ax, [cy_]
        sub ax, 6
        mov cl, CH_H
        div cl
        mov [dc_sy], ah             ; 行の中のずれ (0〜12)
        xor ah, ah
        mov [dc_r], ax              ; 上の行
        mov dx, COLS                ; 画面の位置 = (行×80+列)×2
        mul dx
        add ax, [dc_c]
        shl ax, 1
        mov [dc_pos], ax

        call font_on
        push es
        mov ax, 0A000h
        mov es, ax

        ; 1) 下になる背景の字の形を buf に写す (buf: 列ごとに 26行)
        mov bp, 0                   ; 列 0〜2
.cp_col:
        mov dx, 0                   ; 行 0〜1
.cp_row:
        mov bx, [dc_pos]            ; bg の字を調べる
        mov ax, dx
        mov cx, COLS*2
        push dx
        mul cx
        pop dx
        add bx, ax
        mov ax, bp
        shl ax, 1
        add bx, ax
        mov al, [bg+bx]
        xor ah, ah
        mov cl, 5
        shl ax, cl
        mov si, ax                  ; 字の形のある番地 (A000:字×32)
        mov ax, bp                  ; buf の中 = 列×26 + 行×13
        mov cx, 26
        push dx
        mul cx
        pop dx
        mov di, ax
        mov ax, dx
        mov cl, CH_H
        mul cl
        add di, ax
        add di, buf
        mov cx, CH_H
.cp:    mov al, [es:si]
        mov [di], al
        inc si
        inc di
        loop .cp
        inc dx
        cmp dx, 2
        jb .cp_row
        inc bp
        cmp bp, 3
        jb .cp_col

        ; 2) 車の絵を重ねる
        mov bl, [ang]
        add bl, 8
        mov cl, 4
        shr bl, cl                  ; 16方向のどれか
        xor bh, bh
        mov ax, 24                  ; 1方向 = 12行×2バイト
        mul bx
        mov si, car_spr
        add si, ax
        mov bl, [dc_sy]
        xor bh, bh
        add bx, buf                 ; BX = buf の中の今の行
        mov bp, 12
.sp:    mov dx, [si]                ; DX:AX = 絵の行 (左詰め16ビット) を右へずらす
        xor ax, ax
        mov cl, [dc_sx]
        or cl, cl
        jz .sh0
.sh:    shr dx, 1
        rcr ax, 1
        dec cl
        jnz .sh
.sh0:   or [bx], dh
        or [bx+26], dl
        or [bx+52], ah
        add si, 2
        inc bx
        dec bp
        jnz .sp

        ; 3) buf を車の字 C8h〜CDh に書く (行0: C8 C9 CA  行1: CB CC CD)
        xor dx, dx                  ; 行
.wr_row:
        mov bp, 0                   ; 列
.wr_col:
        mov ax, dx                  ; 字 = C8h + 行×3 + 列
        mov cl, 3
        mul cl
        add ax, bp
        add ax, C_CAR
        mov cl, 5
        shl ax, cl
        mov di, ax
        mov ax, bp
        mov cx, 26
        push dx
        mul cx
        pop dx
        mov si, ax
        mov ax, dx
        mov cl, CH_H
        mul cl
        add si, ax
        add si, buf
        mov cx, CH_H
        rep movsb
        inc bp
        cmp bp, 3
        jb .wr_col
        inc dx
        cmp dx, 2
        jb .wr_row

        pop es
        call font_off

        ; 4) 画面: 前の場所を背景に戻し、新しい場所に車の字を置く
        push es
        mov ax, 0B800h
        mov es, ax
        cmp byte [old_ok], 0
        je .new
        mov di, [old_pos]
        call restore3
        add di, COLS*2
        call restore3
.new:   mov di, [dc_pos]
        mov [old_pos], di
        mov byte [old_ok], 1
        mov ax, (AT_DOT<<8) | C_CAR
        stosw
        inc al
        stosw
        inc al
        stosw
        add di, COLS*2-6
        inc al
        stosw
        inc al
        stosw
        inc al
        stosw
        pop es
        ret

restore3:                           ; 画面の DI から3マスを背景に戻す (DI は変えない)
        push di
        mov si, di
        add si, bg
        mov cx, 3
        rep movsw
        pop di
        ret

; 垂直帰線の始まりを待つ
wait_retrace:
        mov dx, 3DAh
.w1:    in al, dx
        test al, 8
        jnz .w1
.w2:    in al, dx
        test al, 8
        jz .w2
        ret

; ============================================================
;  音 (PC のスピーカー)。鳴らない PC もある
; ============================================================
snd_on:                             ; AX=割る数 CL=コマ数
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
snd_tick:
        cmp byte [snd_len], 0
        je .r
        dec byte [snd_len]
        jnz .r
        call snd_off
.r:     ret
snd_off:
        in al, 61h
        and al, 0FCh
        out 61h, al
        ret

rand_byte:                          ; AX = 0〜255
        mov ax, [seed]
        mov dx, 25173
        mul dx
        add ax, 13849
        mov [seed], ax
        mov al, ah
        xor ah, ah
        ret

; ============================================================
;  キーボード (INT 9)。押されている間=keys、押された記録=hits
; ============================================================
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
        cmp al, 0E1h
        je .eoi
        mov bl, al
        and bx, 7Fh
        cmp byte [e0], 0
        mov byte [e0], 0
        je .normal
        cmp bl, K_LSHFT             ; E0 のあとの「にせの Shift」は無視
        je .eoi
        cmp bl, K_RSHFT
        je .eoi
.normal:
        test al, 80h
        jnz .up
        cmp byte [keys+bx], 0
        jne .held
        mov byte [hits+bx], 1
.held:  mov byte [keys+bx], 1
        jmp .eoi
.up:    mov byte [keys+bx], 0
.eoi:   mov al, 20h
        out 20h, al
        pop ds
        pop bx
        pop ax
        iret

; ============================================================
;  変数 (ファイルには入らない)
; ============================================================
section .bss
alignb 2
old9:       resw 2
seed:       resw 1
cx_:        resw 1          ; 車の中心 横 (ドット)
cx_f:       resw 1          ;            その小数 (1/65536)
cy_:        resw 1          ; 車の中心 縦
cy_f:       resw 1
nx:         resw 1
nx_f:       resw 1
ny:         resw 1
ny_f:       resw 1
speed:      resw 1          ; 速さ (1/256 ドット/コマ、マイナスはバック)
crash_t:    resw 1
spin_left:  resw 1
ht_x:       resw 1
ht_y:       resw 1
ht_r:       resw 1
ht_r1:      resw 1
ht_c0:      resw 1
ht_c1:      resw 1
ht_dy2:     resw 1
dc_c:       resw 1
dc_r:       resw 1
dc_pos:     resw 1
old_pos:    resw 1
fe_d:       resw 1
fe_a:       resb 1
alignb 2
hist_i:     resw 1
hist_x:     resw 16         ; 通ってきた場所 (16コマぶん)
hist_y:     resw 16
ang:        resb 1          ; 車の向き (0〜255、0=上、右回り)
tang:       resb 1          ; 進む向き (横すべりのときだけ ang とずれる)
gear:       resb 1          ; 0=R 1 2 3
dc_sx:      resb 1
dc_sy:      resb 1
old_ok:     resb 1
snd_len:    resb 1
e0:         resb 1
keys:       resb 128
hits:       resb 128
buf:        resb 78         ; 車の重なる 3×2字ぶんの字の形 (列ごとに 26行)
alignb 2
bg:         resb COLS*ROWS*2
