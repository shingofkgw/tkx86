; ============================================================
;  P●ng  -  TKx86 External program (P)
;
;  1972年のアーケードゲーム Pong の画面を、テキストモードで再現した見本。
;  名前の ● は半角の丸(07h)。コードはすべてオリジナル。
;
;  組み立て : nasm -f bin pong.asm -o pong.bin
;  2026-11-29: Esc 以外のどのキーでも始まるようにした (前は Space だけ)
;  2026-12-02: 右の得点を、左の得点と鏡うつしの位置に (2けたは右へのびる)
;  テスト用 : -DTESTEND  (10対10から始まる。終わり方の確認用)
;             -DTESTAUTO (自分のラケットが自動で球を追う。打ち合いの確認用)
;
;  操作 : Esc 以外のどのキーでも開始  ↑↓=ラケット  Esc=TKx86へ戻る
;         (11点で終わった直後の約2秒は、キーを受け付けない)
;
;  しくみ:
;   ・画面は80字モード(TKx86 の Run 後のまま)
;   ・1字を田の字に4つに分ける自作の字(C0h〜CEh)で、画面を 160×50点 として描く
;   ・球 ● も自作の字(D0h〜D5h)。半字・半行ずつ動く
;   ・自作の字は C0h〜DFh に置く(この範囲だけ、80字モードの9ドット目が隣とつながる)
;   ・1コマ = 1/60秒。タイマー(PIT)の数を読んで待つ
;   ・キーボードは自前で読む(INT 9)。BIOS には回さない
; ============================================================

cpu 8086
bits 16
org 0

        jmp start                   ; 5000:0000 に来たら、まず start へ (下の表を飛び越す)

; ---------------- 調整用の数字 (ここを変えると遊び心地が変わる) ----------------
; 位置・速さの単位: 1点 = 128 (小数を扱うため128倍して持つ)

PLAYER_SPEED equ 96        ; 自分のラケットの速さ (1コマに 0.75点)
CPU_SPEED    equ 56        ; コンピューターのラケットの速さ (1コマに約0.44点)
CPU_REACT    equ 40        ; 球が横この位置(0〜159)を越えたら、コンピューターが追い始める
CPU_ERR      equ 7         ; 狙いのズレの幅 (7 なら -3〜+3点)
WIN_SCORE    equ 11        ; 何点で勝ちか
SERVE_WAIT   equ 60        ; 点が入ってから次の球が出るまでのコマ数 (60 = 1秒)
END_LOCK     equ 120       ; 11点で終わったあと、キーを受け付けないコマ数 (120 = 2秒)

; 球の速さ (横の速さ。打ち合いの回数で一段ずつ速くなる)
speed_tab:   dw 128, 160, 192      ; 1点/コマ, 1.25, 1.5
LEVEL2_HITS  equ 4                 ; 4回打ち合うと2段目
LEVEL3_HITS  equ 12                ; 12回打ち合うと3段目

; ラケットのどこに当たったかで、縦の速さが変わる (上の端 → 下の端、6か所)
angle_tab:   dw -70, -45, -19, 19, 45, 70

; 音 (PIT の割る数 = 1193182 ÷ 周波数)
SND_PADDLE   equ 2435      ; 490Hz  ラケット
SND_WALL     equ 4870      ; 245Hz  上下の壁
SND_SCORE    equ 4870      ; 245Hz  得点 (長め)
LEN_PADDLE   equ 3         ; 鳴らすコマ数
LEN_WALL     equ 3
LEN_SCORE    equ 15

; ---------------- 画面の位置 (点の単位、横0〜159・縦0〜49) ----------------
P1_X         equ 8         ; 自分(左)のラケットの横位置 (2点の幅: 8,9)
P2_X         equ 150       ; コンピューター(右)のラケット (150,151)
PAD_H        equ 4         ; ラケットの高さ (点)
NET_X        equ 80        ; ネットの横位置
SCORE1_X     equ 34        ; 左の得点(1の位)の左端。2けたなら10の位は左へ
SCORE2_X     equ 118       ; 右の得点の左端 (159-34-7: 左と鏡うつし)。2けたなら1の位は右へ
SCORE_Y      equ 2         ; 得点の上端
BALL_MAXX    equ 158       ; 球(2点の幅)が画面に入る右端

; ---------------- そのほかの決まり ----------------
K_ESC        equ 01h       ; キーの番号 (スキャンコード)
K_SPACE      equ 39h
K_UP         equ 48h
K_DOWN       equ 50h

ST_ATTRACT   equ 0         ; 待ち(球が跳ね回るだけ)
ST_SERVE     equ 1         ; 次の球を待っている
ST_PLAY      equ 2         ; 打ち合い中

FRAME_TICKS  equ 19886     ; 1/60秒ぶんのタイマーの数 (1193182÷60)

; ============================================================
;  はじまり (TKx86 から 5000:0000 に飛んでくる。CS=DS=ES=5000)
; ============================================================
start:
        cld
        push cs
        pop ds
        push cs
        pop es

        mov di, vars_start          ; 変数を全部 0 にする
        mov cx, vars_end - vars_start
        xor al, al
        rep stosb

        ; 乱数のたね = BIOS の時計
        push es
        xor ax, ax
        mov es, ax
        mov ax, [es:046Ch]
        mov [seed], ax

        ; キーボード(INT 9)を自分のものにする。元の番地はとっておく
        cli
        mov ax, [es:9*4]
        mov [old9], ax
        mov ax, [es:9*4+2]
        mov [old9+2], ax
        mov word [es:9*4], kbd_isr
        mov [es:9*4+2], cs
        sti
        pop es

        ; 時計(PIT 0番)を「数え方2」にする。速さは今と同じ 18.2回/秒
        mov al, 34h
        out 43h, al
        xor al, al
        out 40h, al
        out 40h, al
        call read_pit
        mov [pit_last], ax

        call load_font              ; 自作の字を入れる

        mov ah, 01h                 ; カーソルを消す
        mov cx, 2000h
        int 10h

%ifdef TESTEND
        mov word [score1], WIN_SCORE-1
        mov word [score2], WIN_SCORE-1
%endif
        call build_bg
        call attract_ball

; ============================================================
;  毎コマのくり返し
; ============================================================
main_loop:
        call wait_frame
        cmp byte [hits+K_ESC], 0    ; Esc でいつでも終わる
        jne quit
        cli                         ; 「どれかのキーが押された記録」を受け取って消す
        mov al, [any_hit]           ; (割り込みを止めて、取りこぼしを防ぐ)
        mov [start_hit], al
        mov byte [any_hit], 0
        sti
        call update
        call draw
        jmp main_loop

; ------------------------------------------------------------
;  おわり: 借りたものを全部元に戻して、TKx86 へ
; ------------------------------------------------------------
quit:
        call snd_off
        mov al, 36h                 ; PIT 0番を元の数え方(3)に戻す
        out 43h, al
        xor al, al
        out 40h, al
        out 40h, al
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
        mov ax, 0003h               ; 画面を元に戻す (字の形も標準に戻る)
        int 10h
        int 20h                     ; TKx86 へ戻る

; ============================================================
;  動き (1コマぶん)
; ============================================================
update:
        cmp byte [snd_len], 0       ; 音を止める時間か
        je .s1
        dec byte [snd_len]
        jnz .s1
        call snd_off
.s1:
        mov al, [state]
        cmp al, ST_ATTRACT
        jne .game
        jmp upd_attract
.game:
        call move_player
        call move_cpu
        cmp byte [state], ST_SERVE
        jne .play
        jmp upd_serve
.play:
        jmp upd_play

; ---------------- 待ち: 球が4方の壁で跳ね回る ----------------
upd_attract:
        cmp word [end_lock], 0      ; 終わった直後: キーは受け付けない
        je .k
        dec word [end_lock]
        jmp .bounce
.k:     cmp byte [start_hit], 0
        je .bounce
        ; Esc 以外のキー: ゲーム開始
        mov word [score1], 0
        mov word [score2], 0
%ifdef TESTEND
        mov word [score1], WIN_SCORE-1
        mov word [score2], WIN_SCORE-1
%endif
        call build_bg
        mov word [p1y], 23*128
        mov word [p2y], 23*128
        mov word [serve_dir], -1    ; 最初の球は自分のほうへ
        jmp start_serve_wait
.bounce:
        mov ax, [vx]                ; 横
        add [bx_], ax
        cmp word [bx_], 0
        jge .r
        neg word [bx_]
        neg word [vx]
.r:     cmp word [bx_], BALL_MAXX*128
        jle .y
        mov ax, 2*BALL_MAXX*128
        sub ax, [bx_]
        mov [bx_], ax
        neg word [vx]
.y:     call move_ball_y            ; 縦 (上下の壁。待ちのときは音なし)
        ret

; ---------------- 次の球を待つ ----------------
upd_serve:
        dec word [timer]
        jz .go
        ret
.go:    ; 球を真ん中から出す (点を取られた側へ向けて)
        mov word [bx_], 79*128
        call rand_n30
        add ax, 10                  ; 縦は 10〜39 のどこか
        mov cl, 7
        shl ax, cl
        mov [by_], ax
        mov byte [level], 0
        mov word [rally], 0
        mov ax, [speed_tab]
        cmp word [serve_dir], 0
        jg .d
        neg ax
.d:     mov [vx], ax
        call rand_byte              ; 縦の向きは、ゆるい4つから選ぶ
        and ax, 3
        inc ax                      ; angle_tab の 1〜4
        shl ax, 1
        mov si, ax
        mov ax, [angle_tab+si]
        mov [vy], ax
        call new_cpu_err
        mov byte [ball_on], 1
        mov byte [state], ST_PLAY
        ret

; ---------------- 打ち合い ----------------
upd_play:
        mov ax, [bx_]               ; 動く前の横位置(点)
        mov cl, 7
        sar ax, cl
        mov [oldx], ax

        mov ax, [vx]
        add [bx_], ax
        call move_ball_y            ; 縦 (壁で跳ねたら音)

        mov ax, [bx_]               ; 動いたあとの横位置(点)
        mov cl, 7
        sar ax, cl
        mov dx, ax

        cmp word [vx], 0
        jg .right
        ; --- 左へ動いている: 自分のラケット ---
        cmp word [oldx], P1_X+2
        jl .goal
        cmp dx, P1_X+1
        jg .goal
        mov ax, [p1y]
        call check_hit
        jc .goal
        mov word [bx_], (P1_X+2)*128
        mov ax, [speed_tab+bx]      ; check_hit が BX に速さの位置を返す
        mov [vx], ax
        call new_cpu_err            ; 返されたので、コンピューターは狙い直す
        jmp .goal
.right: ; --- 右へ動いている: コンピューターのラケット ---
        cmp word [oldx], P2_X-2
        jg .goal
        cmp dx, P2_X-1
        jl .goal
        mov ax, [p2y]
        call check_hit
        jc .goal
        mov word [bx_], (P2_X-2)*128
        mov ax, [speed_tab+bx]
        neg ax
        mov [vx], ax

.goal:  ; --- 球が画面の外へ出たら点 ---
        mov ax, [bx_]
        mov cl, 7
        sar ax, cl
        cmp ax, -4
        jl .cpu_point
        cmp ax, 163
        jg .my_point
        ret
.cpu_point:
        inc word [score2]
        mov word [serve_dir], -1    ; 取られた自分のほうへ
        jmp .point
.my_point:
        inc word [score1]
        mov word [serve_dir], 1     ; 取られたコンピューターのほうへ
.point:
        mov byte [ball_on], 0
        mov ax, SND_SCORE
        mov cl, LEN_SCORE
        call snd_on
        call build_bg
        cmp word [score1], WIN_SCORE
        je game_over
        cmp word [score2], WIN_SCORE
        je game_over
start_serve_wait:
        mov word [timer], SERVE_WAIT
        mov byte [ball_on], 0
        mov byte [state], ST_SERVE
        ret
game_over:  ; 11点: 得点を残したまま、待ちの画面へ
        mov byte [state], ST_ATTRACT
        mov word [end_lock], END_LOCK   ; ↑↓を押したままでも、すぐには始まらない
        call attract_ball
        ret

; ------------------------------------------------------------
;  check_hit: 球がラケットに当たったか
;   入力 AX = ラケットの縦位置(128倍)
;   出力 CF=1 当たらない / CF=0 当たった (vy・速さ・音を決める。BX=speed_tab の位置)
; ------------------------------------------------------------
check_hit:
        mov cl, 7
        sar ax, cl                  ; ラケットの上端(点)
        mov bx, [by_]
        sar bx, cl                  ; 球の縦(点)
        sub bx, ax                  ; ラケットの上端から何点下か
        inc bx                      ; -1〜4 → 0〜5 (上下の端も1点ぶん当たりにする)
        cmp bx, 5
        ja .miss                    ; 0〜5 以外は外れ (マイナスもここで外れる)

        inc word [rally]            ; 打ち合いの回数で速さの段を決める
        mov byte [level], 0
        cmp word [rally], LEVEL2_HITS
        jb .lv
        mov byte [level], 1
        cmp word [rally], LEVEL3_HITS
        jb .lv
        mov byte [level], 2
.lv:
        shl bx, 1                   ; 縦の速さ = 角度 × 今の速さ ÷ 128
        mov ax, [angle_tab+bx]
        mov bl, [level]
        xor bh, bh
        shl bx, 1
        imul word [speed_tab+bx]
        mov cl, 7
        sar ax, cl
        mov [vy], ax

        push bx
        mov ax, SND_PADDLE
        mov cl, LEN_PADDLE
        call snd_on
        pop bx
        clc
        ret
.miss:  stc
        ret

; ------------------------------------------------------------
;  move_ball_y: 球を縦に動かし、上下の壁で跳ね返す
; ------------------------------------------------------------
move_ball_y:
        mov ax, [vy]
        add [by_], ax
        cmp word [by_], 0
        jge .b
        neg word [by_]
        neg word [vy]
        jmp .snd
.b:     cmp word [by_], 49*128
        jle .ok
        mov ax, 2*49*128
        sub ax, [by_]
        mov [by_], ax
        neg word [vy]
.snd:   cmp byte [state], ST_PLAY   ; 打ち合い中だけ音
        jne .ok
        mov ax, SND_WALL
        mov cl, LEN_WALL
        call snd_on
.ok:    ret

; ------------------------------------------------------------
;  attract_ball: 待ちの画面の球を用意する
; ------------------------------------------------------------
attract_ball:
        mov word [bx_], 79*128
        mov word [by_], 20*128
        mov word [vx], 128
        mov word [vy], 45
        mov byte [ball_on], 1
        ret

; ------------------------------------------------------------
;  move_player: ↑↓ で自分のラケットを動かす
; ------------------------------------------------------------
move_player:
%ifdef TESTAUTO
        mov ax, [by_]               ; テスト用: 自分のラケットも球を追う
        sub ax, 128
        mov [p1y], ax
%endif
        mov ax, [p1y]
        cmp byte [keys+K_UP], 0
        je .d
        sub ax, PLAYER_SPEED
.d:     cmp byte [keys+K_DOWN], 0
        je .c
        add ax, PLAYER_SPEED
.c:     call clamp_pad
        mov [p1y], ax
        ret

; ------------------------------------------------------------
;  move_cpu: コンピューターは球の高さを追いかける (速さに上限あり)
; ------------------------------------------------------------
move_cpu:
        mov ax, 23*128              ; ふだんは真ん中へ戻る
        cmp byte [state], ST_PLAY
        jne .go
        cmp word [vx], 0            ; 球がこちらへ向かっていて
        jle .go
        mov bx, [bx_]
        mov cl, 7
        sar bx, cl
        cmp bx, CPU_REACT           ; ある位置を越えたら追いかける
        jl .go
        mov ax, [by_]
        sar ax, cl
        dec ax                      ; ラケットの真ん中で受けるつもりで
        add ax, [cpu_err]           ; 少しズレる
        shl ax, cl
.go:    sub ax, [p2y]               ; 目標までの差を、速さの上限で切る
        cmp ax, CPU_SPEED
        jle .a
        mov ax, CPU_SPEED
.a:     cmp ax, -CPU_SPEED
        jge .b
        mov ax, -CPU_SPEED
.b:     add ax, [p2y]
        call clamp_pad
        mov [p2y], ax
        ret

new_cpu_err:                        ; ズレ = -3〜+3 のどれか
        call rand_byte
        mov bl, CPU_ERR
        div bl
        mov al, ah
        xor ah, ah
        sub ax, CPU_ERR/2
        mov [cpu_err], ax
        ret

clamp_pad:                          ; AX を 0〜(50-ラケットの高さ)点 に収める
        cmp ax, 0
        jge .a
        xor ax, ax
.a:     cmp ax, (50-PAD_H)*128
        jle .b
        mov ax, (50-PAD_H)*128
.b:     ret

; ============================================================
;  描く
;   bg   = ネットと得点 (点が入ったときだけ作り直す)
;   work = bg + ラケット (毎コマ)
;   scr  = 字と色にしたもの + 球。最後にまとめて画面(B800)へ写す
; ============================================================
draw:
        mov si, bg
        mov di, work
        mov cx, 1000
        rep movsw

        cmp byte [state], ST_ATTRACT    ; 待ちのときはラケットなし
        je .conv
        mov di, work
        mov ax, P1_X
        mov bx, [p1y]
        call draw_pad
        mov ax, P2_X
        mov bx, [p2y]
        call draw_pad

.conv:  mov si, work                ; 4つの点の組み合わせ(0〜15) → 字
        mov di, scr
        mov cx, 2000
.cv:    lodsb
        or al, al
        jz .sp
        add al, 0BFh                ; 1〜15 → C0h〜CEh
        jmp .st
.sp:    mov al, ' '
.st:    mov ah, 0Fh                 ; 黒地に白
        stosw
        loop .cv

        cmp byte [ball_on], 0
        je .copy
        call draw_ball

.copy:  push es
        mov ax, 0B800h
        mov es, ax
        mov si, scr
        xor di, di
        mov cx, 2000
        rep movsw
        pop es
        ret

draw_pad:                           ; AX=横 BX=縦(128倍)  DI=work
        mov cl, 7
        sar bx, cl
        mov cx, 2
        mov dx, PAD_H
        jmp fill_rect

; ------------------------------------------------------------
;  draw_ball: 球の字を scr に置く
;   横が偶数の点 → 1字に収まる (D0h 上半分 / D1h 下半分)
;   横が奇数の点 → 2字にまたがる (D2h+D3h 上 / D4h+D5h 下)
; ------------------------------------------------------------
draw_ball:
        mov ax, [bx_]
        mov cl, 7
        sar ax, cl                  ; 横(点)
        cmp ax, 0
        jl .out
        cmp ax, BALL_MAXX
        jg .out
        mov bx, [by_]
        sar bx, cl                  ; 縦(点)
        cmp bx, 49
        ja .out

        mov dx, bx
        and dx, 1                   ; 上半分=0 下半分=1
        push ax
        shr bx, 1                   ; 行
        mov ax, 80
        push dx
        mul bx
        pop dx
        mov di, ax
        pop ax
        mov bx, ax
        shr bx, 1                   ; 桁
        add di, bx
        shl di, 1
        add di, scr

        test al, 1
        jnz .two
        mov al, 0D0h
        add al, dl
        mov [di], al
        ret
.two:   mov al, 0D2h
        shl dl, 1
        add al, dl
        mov [di], al
        inc al
        mov [di+2], al
.out:   ret

; ------------------------------------------------------------
;  build_bg: ネットと得点を描く
; ------------------------------------------------------------
build_bg:
        mov di, bg
        mov cx, 1000
        xor ax, ax
        rep stosw

        mov di, bg
        xor bx, bx                  ; ネット: 1点おきの点線
.net:   mov ax, NET_X
        call plot
        add bx, 2
        cmp bx, 50
        jb .net

        mov ax, [score1]
        mov bx, SCORE1_X
        call draw_score
        mov ax, [score2]            ; 右の得点: 左と鏡うつしなので、右へのびる
        mov bx, SCORE2_X
        cmp ax, 10
        jb draw_digit               ; 1けた: SCORE2_X に
        push ax
        mov al, 1                   ; 2けた: 10の位 (いつも 1)。1 の字は棒が右に寄っているので、
        mov bx, SCORE2_X-6          ;   字の場所を6点左にして、棒を SCORE2_X に合わせる
        call draw_digit
        pop ax
        sub ax, 10
        mov bx, SCORE2_X+6          ; 1の位は右へ (左の得点と、ちょうど鏡うつし)
        jmp draw_digit

draw_score:                         ; 左の得点。AX=得点 BX=1の位の左端 (2けたなら左へのびる)
        cmp ax, 10
        jb .one
        push ax
        push bx
        sub bx, 12                  ; 10の位は左へ (いつも 1)
        mov al, 1
        call draw_digit
        pop bx
        pop ax
        sub ax, 10
.one:   jmp draw_digit

; ------------------------------------------------------------
;  draw_digit: 数字を1つ描く (横8点×縦7点、7つの棒の組み合わせ)
;   AL=数字 BX=左端  DI=bg
;   6 と 9 は当時の表示器と同じく、しっぽのない形
; ------------------------------------------------------------
draw_digit:
        xor ah, ah
        mov si, ax
        mov al, [seg_tab+si]
        mov [segs], al
        mov [dig_x], bx
        mov si, seg_rect
.next:  shr byte [segs], 1
        jnc .skip
        push si
        mov al, [si]                ; 横のずれ
        cbw
        add ax, [dig_x]
        mov bl, [si+1]              ; 縦のずれ
        xor bh, bh
        add bx, SCORE_Y
        mov cl, [si+2]              ; 幅
        xor ch, ch
        mov dl, [si+3]              ; 高さ
        xor dh, dh
        call fill_rect
        pop si
.skip:  add si, 4
        cmp si, seg_rect+7*4
        jb .next
        ret

;           a     b     c     d     e     f     g
;          上   右上  右下   下   左下  左上  真ん中
seg_tab: db 3Fh, 06h, 5Bh, 4Fh, 66h, 6Dh, 7Ch, 07h, 7Fh, 67h   ; 0〜9

seg_rect:       ; 横のずれ, 縦のずれ, 幅, 高さ
        db 0,0, 8,1     ; a
        db 6,0, 2,4     ; b
        db 6,3, 2,4     ; c
        db 0,6, 8,1     ; d
        db 0,3, 2,4     ; e
        db 0,0, 2,4     ; f
        db 0,3, 8,1     ; g

; ------------------------------------------------------------
;  fill_rect: 四角く点を打つ  AX=横 BX=縦 CX=幅 DX=高さ  DI=描く先
; ------------------------------------------------------------
fill_rect:
.row:   push ax
        push cx
.col:   call plot
        inc ax
        loop .col
        pop cx
        pop ax
        inc bx
        dec dx
        jnz .row
        ret

; ------------------------------------------------------------
;  plot: 点を1つ打つ  AX=横(0〜159) BX=縦(0〜49)  DI=描く先
;   1字 = 田の字の4点。ビット0 左上 / 1 右上 / 2 左下 / 3 右下
; ------------------------------------------------------------
plot:
        cmp ax, 159
        ja .out
        cmp bx, 49
        ja .out
        push ax
        push bx
        push cx
        push dx
        push si
        mov cl, al
        and cl, 1                   ; 左右
        mov ch, bl
        and ch, 1
        shl ch, 1                   ; 上下
        or cl, ch
        mov ch, 1
        shl ch, cl                  ; どのビットか
        shr ax, 1
        mov si, ax                  ; 桁
        shr bx, 1
        mov ax, 80
        mul bx                      ; 行×80
        add si, ax
        add si, di                  ; 描く先の番地を足す
        or [si], ch
        pop si
        pop dx
        pop cx
        pop bx
        pop ax
.out:   ret

; ============================================================
;  自作の字を VGA の字の記憶場所(プレーン2)へ直接書く
;  (BIOS を使わない。BIOS でうまくいかない実機があるため)
; ============================================================
load_font:
        cli
        mov dx, 3C4h
        mov ax, 0100h               ; いったん止めて
        out dx, ax
        mov ax, 0402h               ; プレーン2だけに書く
        out dx, ax
        mov ax, 0704h               ; 連続した番地として扱う
        out dx, ax
        mov ax, 0300h               ; 動かす
        out dx, ax
        mov dx, 3CEh
        mov ax, 0204h               ; プレーン2を読む
        out dx, ax
        mov ax, 0005h
        out dx, ax
        mov ax, 0406h               ; A000:0000 から見えるように
        out dx, ax
        sti

        push es
        mov ax, 0A000h
        mov es, ax

        ; C0h〜CEh: 田の字の4点の組み合わせ 1〜15
        mov bl, 1
.q:     mov al, bl
        xor ah, ah
        add ax, 0BFh
        mov cl, 5
        shl ax, cl                  ; 字の番号 × 32
        mov di, ax
        xor al, al                  ; 上半分 (8行)
        test bl, 1
        jz .q1
        or al, 0F0h
.q1:    test bl, 2
        jz .q2
        or al, 0Fh
.q2:    mov cx, 8
        rep stosb
        xor al, al                  ; 下半分 (8行)
        test bl, 4
        jz .q3
        or al, 0F0h
.q3:    test bl, 8
        jz .q4
        or al, 0Fh
.q4:    mov cx, 8
        rep stosb
        inc bl
        cmp bl, 16
        jb .q

        ; D0h〜D5h: 球 ●
        mov si, ball_glyphs
        mov di, 0D0h*32
        mov dx, 6
.b:     mov cx, 16
        rep movsb
        add di, 16
        dec dx
        jnz .b

        pop es

        cli
        mov dx, 3C4h                ; 元の設定に戻す
        mov ax, 0100h
        out dx, ax
        mov ax, 0302h
        out dx, ax
        mov ax, 0304h
        out dx, ax
        mov ax, 0300h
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

; 球 ● (横8×縦7ドット)。上半分・下半分、1字に収まる形と、2字にまたがる左右
%macro BALLROWS 1
        db (3Ch%1),(7Eh%1),(0FFh%1),(0FFh%1),(0FFh%1),(7Eh%1),(3Ch%1)
%endmacro
ball_glyphs:
        BALLROWS +0                 ; D0h 上
        times 9 db 0
        times 8 db 0                ; D1h 下
        BALLROWS +0
        db 0
        BALLROWS >>4                ; D2h 上・左の字 (球の左半分が字の右側に)
        times 9 db 0
        BALLROWS <<4&0FFh           ; D3h 上・右の字 (球の右半分が字の左側に)
        times 9 db 0
        times 8 db 0                ; D4h 下・左の字
        BALLROWS >>4
        db 0
        times 8 db 0                ; D5h 下・右の字
        BALLROWS <<4&0FFh
        db 0

; ============================================================
;  時間: 1/60秒たつまで待つ
;   PIT 0番は 1193182回/秒で数を減らす(数え方2)。前に読んだ数との差を足していく
; ============================================================
wait_frame:
.w:     call read_pit
        mov bx, [pit_last]
        mov [pit_last], ax
        sub bx, ax                  ; 減った数 (一周しても引き算で正しく出る)
        add [pit_acc], bx
        jnc .chk
        mov word [pit_acc], 0FFFFh  ; あふれたら止める
.chk:   cmp word [pit_acc], FRAME_TICKS
        jb .w
        sub word [pit_acc], FRAME_TICKS
        cmp word [pit_acc], FRAME_TICKS   ; 大きく遅れたら追いつこうとしない
        jb .ok
        mov word [pit_acc], 0
.ok:    ret

read_pit:                           ; AX = PIT 0番の今の数
        cli
        xor al, al
        out 43h, al                 ; 数をつかまえる
        in al, 40h
        mov ah, al
        in al, 40h
        xchg al, ah
        sti
        ret

; ============================================================
;  音 (PC のスピーカー。PIT 2番)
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

snd_off:
        in al, 61h
        and al, 0FCh
        out 61h, al
        mov byte [snd_len], 0
        ret

; ============================================================
;  乱数
; ============================================================
rand_byte:                          ; AX = 0〜255
        mov ax, [seed]
        mov dx, 25173
        mul dx
        add ax, 13849
        mov [seed], ax
        mov al, ah
        xor ah, ah
        ret

rand_n30:                           ; AX = 0〜29
        call rand_byte
        mov bl, 30
        div bl
        mov al, ah
        xor ah, ah
        ret

; ============================================================
;  キーボード (INT 9)。押されている間=keys、押された記録=hits
;  BIOS には回さない
; ============================================================
kbd_isr:
        push ax
        push bx
        in al, 60h
        cmp al, 0E0h                ; カーソルキーの前に来る印は読み飛ばす
        je .done
        cmp al, 0E1h
        je .done
        mov bl, al
        and bx, 007Fh
        test al, 80h
        jnz .up
        mov byte [cs:keys+bx], 1
        mov byte [cs:hits+bx], 1
        cmp bl, K_ESC               ; Esc 以外なら「どれかのキー」
        je .done
        mov byte [cs:any_hit], 1
        jmp .done
.up:    mov byte [cs:keys+bx], 0
.done:  mov al, 20h
        out 20h, al
        pop bx
        pop ax
        iret

; ============================================================
;  変数 (ファイルには入らない)
; ============================================================
section .bss
alignb 2
vars_start:
old9:       resw 2
seed:       resw 1
pit_last:   resw 1
pit_acc:    resw 1
state:      resb 1
ball_on:    resb 1
level:      resb 1
snd_len:    resb 1
segs:       resb 1
start_hit:  resb 1          ; このコマで、Esc 以外のキーが押されたか
any_hit:    resb 1          ; Esc 以外のキーが押された記録 (INT 9 が立てる)
alignb 2
score1:     resw 1
score2:     resw 1
bx_:        resw 1          ; 球の横 (128倍)
by_:        resw 1          ; 球の縦 (128倍)
vx:         resw 1
vy:         resw 1
oldx:       resw 1
p1y:        resw 1          ; 自分のラケットの縦 (128倍)
p2y:        resw 1          ; コンピューターのラケットの縦
cpu_err:    resw 1
rally:      resw 1
timer:      resw 1
serve_dir:  resw 1
dig_x:      resw 1
end_lock:   resw 1          ; 11点のあと、キーを受け付けない残りのコマ数
keys:       resb 128
hits:       resb 128
bg:         resb 2000
work:       resb 2000
scr:        resb 4000
vars_end:
