; ============================================================
;  DASH WORLD  -  TKx86 External program (P)
;
;  参考: マイコンBASICマガジン 1986年3月号「PAC-WORLD」(松島徹さん、PC-8001 N-BASIC)
;        誌面の BASIC リストの処理を、そのまま x86 に置きかえたもの。
;        コース・主人公・山・ドアの形は誌面の DATA から読み取った (dw_data.inc)。
;        作者の方などから申し出があれば、取り下げます。
;
;  組み立て : nasm -f bin dash.asm -o dash.bin   (dw_data.inc を同じ場所に置く)
;  テスト用 : -DTESTEND  (4面から始まる)
;             -DTESTGOAL (どの面も、ゴールの少し手前から始まる)
;             -DTESTAUTO (穴の手前で自動でジャンプする)
;
;  操作 : タイトルで Space=1面から / Enter=いちばん先の面から
;         ←=遅く  →=速く  Space=ジャンプ   (押しっぱなしでなく、ポンポンたたく)
;         Esc=TKx86へ戻る
;         (誌面の [1] [2] [Z] を、← → Space に置きかえた)
;
;  しくみ (BASIC と同じ):
;   ・40字モード。もとからある字に、PC-8001 にしかない字(三角・丸い角など)を16字だけ足す
;   ・コースは「字の並び」。17行目に40字ずつ切り出して、ずらして見せるだけ
;   ・ジャンプの高さは表 (13,11,9,8,7,7,8,9,11,13) を順に読むだけ
;   ・主人公は 5字×4行 の絵を6枚、入れかえて動かす
;   ・BASIC の行番号を、ラベルの横に書いておいた
; ============================================================

cpu 8086
bits 16
org 0

        jmp start

; ---------------- 調整用の数字 ----------------
STEP_TICKS   equ 7         ; 1コマの長さ (1/60秒の何倍か)。7 なら 1秒に約8.6コマ
TITLE_TICKS  equ 4         ; タイトルの手足の動きの速さ
WAIT_LONG    equ 100       ; FOR I=0 TO 2000:NEXT の待ち (1/60秒の数)
BEEP_DIV     equ 497       ; BEEP の音の高さ (1193182÷2400Hz)
BUZZ_DIV     equ 5966      ; BEEP1:BEEP0 を続けたときのブーという音 (200Hz)
ATTR         equ 0Fh       ; 黒地に白

; ---------------- 決まり ----------------
K_ESC        equ 01h
K_LEFT       equ 4Bh       ; ← 遅く   (誌面の [1])
K_RIGHT      equ 4Dh       ; → 速く   (誌面の [2])
K_SPACE      equ 39h       ; ジャンプ (誌面の [Z])
K_ENTER      equ 1Ch

PX           equ 10        ; 主人公の横の位置 (BASIC の LOCATE10,..)
FLOOR_Y      equ 17        ; 床の行
CLEN         equ 25        ; DATA 1行の字数
J0LEN        equ 250       ; J$(0,M) の長さ = 25 + 25×9
J1LEN        equ 300       ; J$(1,M) の入れ物 (後ろは最後の字でうめる)
FRAME        equ 1193182/60   ; 1/60秒ぶんの PIT の数

; ============================================================
;  はじまり (TKx86 から 5000:0000 に来る)
; ============================================================
start:
        cld
        push cs
        pop ds
        push cs
        pop es
        mov di, vars_start          ; 変数を全部 0 に
        mov cx, vars_end - vars_start
        xor al, al
        rep stosb
        mov [sp0], sp               ; 終わるときにスタックを元に戻すため

        push es
        xor ax, ax
        mov es, ax
        mov ax, [es:046Ch]          ; 乱数は使わないが、BIOS の時計は読める
        cli                         ; キーボード(INT 9)を借りる
        mov ax, [es:9*4]
        mov [old9], ax
        mov ax, [es:9*4+2]
        mov [old9+2], ax
        mov word [es:9*4], kbd_isr
        mov [es:9*4+2], cs
        sti
        pop es

        mov al, 34h                 ; PIT 0番を「数え方2」に (速さは今と同じ)
        out 43h, al
        xor al, al
        out 40h, al
        out 40h, al
        call read_pit
        mov [pit_last], ax

        mov ax, 0001h               ; 40字モード  (BASIC: WIDTH40,25)
        int 10h
        mov ah, 01h                 ; カーソルを消す
        mov cx, 2000h
        int 10h
        call load_font

        mov word [hi], 2000         ; 20  HI=2000

; ============================================================
;  タイトル (BASIC 30〜160)
; ============================================================
title:
        call cls
        mov si, title_box           ; 40〜60  枠
        mov bx, 9*256 + 8
        mov cx, 21
        call put_n
        mov si, title_box+21
        mov bx, 9*256 + 9
        mov cx, 21
        call put_n
        mov si, title_box+42
        mov bx, 9*256 + 10
        mov cx, 21
        call put_n
        mov si, s_1up_hi            ; 70
        mov bx, 2*256 + 0
        call put_z
        mov ax, [hi]                ; 80  HI
        mov dx, [hi+2]
        mov bx, 17*256 + 1
        call put_using
        call score_round            ; 90  SC
        mov bx, 1*256 + 1
        call put_using
        mov si, s_jump              ; 100
        mov bx, 13*256 + 15
        call put_z
        mov si, s_keys              ; 110
        mov bx, 10*256 + 19
        call put_z

.loop:                              ; 120〜160
        mov cx, TITLE_TICKS
        call wait_ticks
        mov al, [c_anim]            ; 130  C=(C+1)AND7 : P$(C/2) を (17,17) に
        inc al
        and al, 7
        mov [c_anim], al
        shr al, 1
        mov bx, 17*256 + 17
        call put_player
        call get_key
        cmp al, K_SPACE             ; 140  Space なら1面から (誌面は z)
        jne .sp
        mov byte [round], 0
        jmp game_start
.sp:    cmp al, K_ENTER             ; 150  Enter なら、いちばん先の面から (誌面はスペース)
        jne .loop
        mov al, [hround]
        mov [round], al

game_start:                         ; 170  SC=0:PA=2
        xor ax, ax
        mov [sc], ax
        mov [sc+2], ax
        mov byte [lives], 2
%ifdef TESTEND
        mov byte [round], 3
%endif

; ============================================================
;  面のはじめ (BASIC 180〜330)
; ============================================================
round_start:
        mov word [kpos], 4          ; 180  K=1 (4倍して持つ)
        mov byte [half], 0          ;      N=0
        mov byte [fj], 0            ;      F=0
        mov byte [speed], 0         ;      S=0 (4倍して持つ)
        mov word [po], 10           ;      PO=10
        mov word [pf], 0            ;      PF=0
        call make_course            ; この面の J$(0,M) と J$(1,M) を作る
%ifdef TESTGOAL
        mov byte [half], 1
        mov word [kpos], 150*4
%endif
        call cls                    ; 200
        mov si, s_1up               ; 210
        mov bx, 2*256 + 0
        call put_z
        mov si, s_dollar            ; 220
        mov bx, 3*256 + 1
        call put_z
        call draw_lives             ; 230〜270
        mov si, s_round             ; 280  ROUND n
        mov bx, 18*256 + 0
        call put_z
        mov al, [round]
        xor ah, ah
        inc ax
        mov bx, 23*256 + 0
        call put_num
        mov si, mountain            ; 290〜330  山
        mov bx, 0*256 + 2
        mov dx, 4
.mt:    mov cx, 40
        push dx
        call put_n
        pop dx
        inc bl
        dec dx
        jnz .mt
        mov byte [step_wait], STEP_TICKS

; ============================================================
;  毎コマ (BASIC 340〜520)
; ============================================================
main_loop:
        call wait_tick
        dec byte [step_wait]
        jnz main_loop
        mov byte [step_wait], STEP_TICKS

        ; 340  K=K+S : 210 を越えたら後ろ半分へ。後ろ半分も越えたらゴール
        mov al, [speed]
        xor ah, ah
        add [kpos], ax
        cmp word [kpos], 210*4
        jb .k_ok
        sub word [kpos], 209*4
        inc byte [half]
        cmp byte [half], 2
        jne .k_ok
        jmp goal
.k_ok:
        call draw_floor             ; 350  LOCATE0,17:PRINT MID$(J$(N,R),K,40)

        call get_key                ; 360  A$=INKEY$
        mov [key], al
        cmp byte [fj], 1            ;      ON F GOTO 440,480
        jne .f2
        jmp jump1
.f2:    cmp byte [fj], 2
        jne walk
        jmp jump2

walk:   ; ---- 走っている ----
        mov al, [key]               ; 370  → で速く(1.5まで)、← で遅く(0まで)
        cmp al, K_RIGHT
        jne .s1
        cmp byte [speed], 6
        jae .s3
        inc byte [speed]
        jmp .s3
.s1:    cmp al, K_LEFT
        jne .s3
        cmp byte [speed], 0
        je .s3
        dec byte [speed]
.s3:
        xor al, al                  ; 380  動いていれば C=(C+1)AND3、止まっていれば 0
        cmp byte [speed], 0
        je .s4
        mov al, [c_anim]
        inc al
        and al, 3
.s4:    mov [c_anim], al
        mov bx, PX*256 + 13         ; 390  LOCATE10,13:PRINT P$(C)
        call put_player

%ifdef TESTAUTO
        mov si, 15                  ; テスト用: 前の5字が全部空白なら z を押したことにする
        mov cx, 5
.ta:    push si
        push cx
        call course_at
        pop cx
        pop si
        cmp al, ' '
        jne .tb
        inc si
        loop .ta
        mov byte [key], K_SPACE
.tb:
%endif
        cmp byte [key], K_SPACE     ; 400  Space でジャンプ。足もとが = なら大ジャンプ
        jne .nojump
        call click
        mov byte [fj], 1
        mov byte [tj], 0
        mov si, 12
        call course_at
        cmp al, '='
        jne .nojump
        mov byte [fj], 2
.nojump:
        mov si, 10                  ; 410  足もと5字が全部空白なら落ちる
        mov cx, 5
.hole:  push si
        push cx
        call course_at
        pop cx
        pop si
        cmp al, ' '
        jne .ground
        inc si
        loop .hole
        jmp fall
.ground:
        mov si, 12                  ; 420  足もとが $ なら取る (同じ場所では1回だけ)
        call course_at
        cmp al, '$'
        jne score_step
        mov ax, [kpos]
        shr ax, 1
        shr ax, 1
        cmp ax, [pf]
        je score_step
        call take_coin
        jmp score_step              ; 430

jump1:  ; ---- ジャンプ (440〜470) ----
        inc byte [tj]               ; 440  T=T+1 : 10 になったら着地
        cmp byte [tj], 10
        jne .j
        mov byte [fj], 0
        mov byte [key], 0
        jmp walk                    ;      (GOTO 360)
.j:     mov si, ytab
        call jump_draw              ; 450〜460
        jmp score_step

jump2:  ; ---- 大ジャンプ (480〜510) ----
        inc byte [tj]               ; 480  T=T+1 : 20 になったら着地
        cmp byte [tj], 20
        jne .j
        mov byte [fj], 0
        mov byte [key], 0
        jmp walk
.j:     mov si, ltab
        call jump_draw              ; 490〜500
        mov ax, BEEP_DIV            ;      BEEP1 … BEEP0 (飛んでいる間ずっとブー)
        mov cl, 2
        call snd_on

score_step:                         ; 520  SC=SC+S : 点数を出す
        mov al, [speed]
        xor ah, ah
        add [sc], ax
        adc word [sc+2], 0
        call score_round
        mov bx, 7*256 + 0
        call put_using
        jmp main_loop

; ------------------------------------------------------------
;  jump_draw: 前の高さの絵を消して、次の高さに描く (450〜460, 490〜500)
;   SI = 高さの表
; ------------------------------------------------------------
jump_draw:
        mov bl, [tj]
        xor bh, bh
        mov al, [si+bx-1]           ; Y(T-1) を消す
        push si
        mov bl, al
        mov bh, PX
        call erase_player
        pop si
        mov bl, [tj]
        xor bh, bh
        mov bl, [si+bx]             ; Y(T) に描く。T>5 なら P$(5)、ほかは P$(4)
        mov bh, PX
        mov al, 4
        cmp byte [tj], 5
        jbe .p
        mov al, 5
.p:     jmp put_player

; ------------------------------------------------------------
;  take_coin: $ を取った (530〜580)
; ------------------------------------------------------------
take_coin:
        mov ax, [po]                ; 530  LOCATE8,11:PRINT PO*10;"pts"
        mov cx, 10
        mul cx
        mov bx, 8*256 + 11
        call put_num
        mov si, s_pts
        call put_z_here
        mov ax, [po]                ; 540  SC=SC+PO : PO=PO+2
        shl ax, 1
        shl ax, 1
        add [sc], ax
        adc word [sc+2], 0
        add word [po], 2
        mov ax, BEEP_DIV            ; 550  BEEP1:FOR I=0TO50:NEXT:BEEP0
        mov cx, 5
        call beep_wait
        mov ax, [po]                ; 560  LOCATE5,1:PRINT PO*10
        mov cx, 10
        mul cx
        mov bx, 5*256 + 1
        call put_num
        mov si, s_blank8            ; 570  LOCATE9,11:PRINT"        "
        mov bx, 9*256 + 11
        call put_z
        mov ax, [kpos]              ; 580  PF=INT(K)
        shr ax, 1
        shr ax, 1
        mov [pf], ax
        ret

; ============================================================
;  落ちた (BASIC 590〜660)
; ============================================================
fall:
        xor cx, cx
.f:     push cx                     ; 590  FOR I=0 TO 5
        mov bl, 13                  ; 600  LOCATE10,13+I:PRINT"     "
        add bl, cl
        mov bh, PX
        mov si, s_blank8
        mov cx, 5
        call put_n
        pop cx
        push cx
        mov bl, 14                  ; 610  LOCATE10,14+I:PRINT P$(5)
        add bl, cl
        mov bh, PX
        mov al, 5
        call put_player
        pop cx
        push cx
        inc cx                      ; 620〜630  ブッ、ブッ (だんだん長く)
        shl cx, 1
        mov ax, BUZZ_DIV
        call beep_wait
        pop cx
        inc cx
        cmp cx, 6
        jb .f
        mov si, s_out               ; 640
        mov bx, 13*256 + 8
        call put_z
        dec byte [lives]            ; 650  PA=PA-1
        js game_over
        mov cx, WAIT_LONG           ; 660
        call wait_ticks
        jmp round_start

game_over:                          ; 670〜710
        mov si, s_blank8
        mov bx, 30*256 + 0
        mov cx, 2
        call put_n
        mov si, s_blank8
        mov bx, 30*256 + 1
        mov cx, 2
        call put_n
        mov si, s_gameover          ; 680
        mov bx, 11*256 + 12
        call put_z
to_title:
        call score_round            ; 690  IF SC>HI THEN HI=SC
        cmp dx, [hi+2]
        jb .h
        ja .set
        cmp ax, [hi]
        jbe .h
.set:   mov [hi], ax
        mov [hi+2], dx
.h:     mov al, [round]             ; 700  IF R>H THEN H=R
        cmp al, [hround]
        jbe .w
        mov [hround], al
.w:     mov cx, WAIT_LONG           ; 710
        call wait_ticks
        jmp title

; ============================================================
;  ゴール (BASIC 720〜960)
; ============================================================
goal:
        mov cx, 11                  ; 720〜760  ブブブ・ピー を11回
.g:     push cx
        mov ax, BUZZ_DIV
        mov cx, 2
        call beep_wait
        mov ax, BEEP_DIV
        mov cx, 2
        call beep_wait
        pop cx
        loop .g

        mov si, door                ; 770〜860  ドア
        mov bx, 21*256 + 7
        mov dx, 10
.d:     mov cx, 16
        push dx
        call put_n
        pop dx
        inc bl
        dec dx
        jnz .d

        cmp byte [fj], 0            ; 870  走って入ったら B=500+C×500
        jne .air
        mov al, [c_anim]
        xor ah, ah
        inc ax
        mov cx, 500
        mul cx
        jmp .b
.air:   mov al, [tj]                ; 880  飛んで入ったら B=300+T×300
        xor ah, ah
        inc ax
        mov cx, 300
        mul cx
.b:     mov [bonus], ax
        mov si, s_bonus             ; 890  LOCATE7,10:PRINT"BOUNS";B
        mov bx, 7*256 + 10
        call put_z
        mov ax, [bonus]
        mov bx, 12*256 + 10
        call put_num
        mov ax, [bonus]             ; 900  SC=SC+B/10 : R=R+1
        xor dx, dx
        mov cx, 10
        div cx
        shl ax, 1
        shl ax, 1
        add [sc], ax
        adc word [sc+2], 0
        call score_round
        mov bx, 7*256 + 0
        call put_using
        inc byte [round]

        mov cx, 4                   ; 910〜930  ファンファーレ (だんだん長いピー)
.m:     push cx
        xor cx, cx
.i:     push cx
        mov ax, cx
        mov cl, 16
        div cl
        xor ah, ah
        inc ax
        mov cx, ax
        mov ax, BEEP_DIV
        call beep_wait
        mov cx, 1
        call wait_ticks
        pop cx
        inc cx
        cmp cx, 31
        jb .i
        pop cx
        loop .m

        cmp byte [round], 4         ; 940  4面まで
        jae .end
        jmp round_start
.end:   mov si, s_theend            ; 950
        mov bx, 12*256 + 8
        call put_z
        dec byte [round]            ; 960  R=R-1
        jmp to_title

; ============================================================
;  おわり: 借りたものを返して TKx86 へ
; ============================================================
quit:
        mov sp, [sp0]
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
;  コースを作る (BASIC 1070〜1180 と同じ組み立て)
;   J$(0,M) = "█████ START =>███…" + DATA 9行
;   J$(1,M) = J$(0,M) の最後の40字 + DATA 7行 + "┤GOAL IN├▂▂▂"
; ============================================================
make_course:
        mov al, [round]
        xor ah, ah
        mov cx, CLEN*16
        mul cx
        add ax, course
        mov bx, ax                  ; この面のデータ

        mov di, j0                  ; J$(0)
        mov si, start_str
        mov cx, CLEN
        rep movsb
        mov si, bx
        mov cx, CLEN*9
        rep movsb

        mov di, j1                  ; J$(1)
        mov si, j0 + J0LEN - 40
        mov cx, 40
        rep movsb
        mov si, bx
        add si, CLEN*9
        mov cx, CLEN*7
        rep movsb
        mov si, goal_str
        mov cx, 12
        rep movsb
        mov al, [di-1]              ; 後ろは最後の字で埋める
        mov cx, j1 + J1LEN
        sub cx, di                  ; (BASIC では短くなった分、前の字が画面に残る)
        rep stosb
        ret

; course_at: AL = 画面の SI 桁目の下にある字 = MID$(J$(N,R), K+SI, 1)
course_at:
        mov ax, [kpos]
        shr ax, 1
        shr ax, 1
        dec ax                      ; K は1から数える
        add si, ax
        add si, j0
        cmp byte [half], 0
        je .a
        add si, j1 - j0
.a:     mov al, [si]
        ret

; draw_floor: 17行目に40字 (350)
draw_floor:
        push es
        mov ax, 0B800h
        mov es, ax
        mov si, 0
        call course_at              ; SI = 切り出しの先頭 (画面の0桁目の字)
        mov di, (FLOOR_Y*40)*2
        mov cx, 40
        mov ah, ATTR
.l:     lodsb
        stosw
        loop .l
        pop es
        ret

; ============================================================
;  画面に字を書く (40字モード、B800 に直接)
; ============================================================
; BX = 桁*256 + 行 → DI = 画面の番地
scr_addr:
        push ax
        mov al, bl
        mov ah, 40
        mul ah
        add al, bh
        adc ah, 0
        shl ax, 1
        mov di, ax
        pop ax
        ret

; put_n: SI から CX 字を (BH,BL) に
put_n:
        push es
        mov ax, 0B800h
        mov es, ax
        call scr_addr
        mov ah, ATTR
.l:     lodsb
        stosw
        loop .l
        pop es
        ret

; put_z: 0 で終わる字の並びを (BH,BL) に
put_z:
        call scr_addr
put_z_di:
        push es
        mov ax, 0B800h
        mov es, ax
        mov ah, ATTR
.l:     lodsb
        or al, al
        jz .e
        stosw
        jmp .l
.e:     pop es
        ret
put_z_here:                         ; 直前に書いた続きに (put_num の後)
        mov di, [cur]
        jmp put_z_di

; put_num: AX を N-BASIC の PRINT と同じ形 (" 123 ") で (BH,BL) に
put_num:
        call scr_addr
        mov si, numbuf+7
        mov byte [si], 0
        dec si
        mov byte [si], ' '
        mov cx, 10
.d:     xor dx, dx
        div cx
        add dl, '0'
        dec si
        mov [si], dl
        or ax, ax
        jnz .d
        dec si
        mov byte [si], ' '
        call put_z_di
        mov [cur], di
        ret

; put_using: DX:AX を PRINT USING "######0" と同じ形 (6桁+0) で (BH,BL) に
put_using:
        call scr_addr
        push di
        mov di, numbuf+6
        mov byte [di], '0'
        mov byte [di+1], 0
        mov cx, 6
.d:     push cx                     ; 32ビット ÷10
        mov cx, 10
        push ax
        mov ax, dx
        xor dx, dx
        div cx
        mov bx, ax
        pop ax
        div cx
        add dl, '0'
        dec di
        mov [di], dl
        mov dx, bx
        pop cx
        loop .d
        mov si, numbuf              ; 前の 0 を空白に
        mov cx, 5
.z:     cmp byte [si], '0'
        jne .o
        mov byte [si], ' '
        inc si
        loop .z
.o:     pop di
        mov si, numbuf
        jmp put_z_di

; score_round: DX:AX = SC (4倍して持っているのを、四捨五入して戻す)
score_round:
        mov ax, [sc]
        mov dx, [sc+2]
        add ax, 2
        adc dx, 0
        mov cx, 2
.s:     shr dx, 1
        rcr ax, 1
        loop .s
        ret

; put_player: 主人公の絵 AL(0〜5) を (BH,BL) に。画面の下にはみ出す行は書かない
put_player:
        xor ah, ah
        mov cx, 20
        mul cx
        add ax, player
        mov si, ax
        mov dx, 4
.r:     cmp bl, 25
        jae .skip
        push bx
        push dx
        mov cx, 5
        call put_n
        pop dx
        pop bx
        jmp .n
.skip:  add si, 5
.n:     inc bl
        dec dx
        jnz .r
        ret

; erase_player: (BH,BL) から 5字×4行 を消す (BASIC の K$)
erase_player:
        mov dx, 4
.r:     push bx
        push dx
        mov si, s_blank8
        mov cx, 5
        call put_n
        pop dx
        pop bx
        inc bl
        dec dx
        jnz .r
        ret

; draw_lives: 残り人数のマーク (240〜270)
draw_lives:
        mov cl, [lives]
        xor ch, ch
        jcxz .e
        mov bh, 30
.l:     push cx
        mov si, life_mark
        mov bl, 0
        mov cx, 2
        push bx
        call put_n
        pop bx
        mov bl, 1
        mov cx, 2
        push bx
        call put_n
        pop bx
        add bh, 3
        pop cx
        loop .l
.e:     ret

; cls: 画面を消す
cls:
        push es
        mov ax, 0B800h
        mov es, ax
        xor di, di
        mov cx, 40*25
        mov ax, ATTR*256 + ' '
        rep stosw
        pop es
        ret

; ============================================================
;  キー (INKEY$ のかわり)。押された記録を1つだけ取り出す
; ============================================================
get_key:
        cli
        xor al, al
        cmp byte [hits+K_SPACE], 0
        je .a
        mov al, K_SPACE
        jmp .g
.a:     cmp byte [hits+K_RIGHT], 0
        je .b
        mov al, K_RIGHT
        jmp .g
.b:     cmp byte [hits+K_LEFT], 0
        je .c
        mov al, K_LEFT
        jmp .g
.c:     cmp byte [hits+K_ENTER], 0
        je .g
        mov al, K_ENTER
.g:     mov byte [hits+K_SPACE], 0
        mov byte [hits+K_RIGHT], 0
        mov byte [hits+K_LEFT], 0
        mov byte [hits+K_ENTER], 0
        sti
        ret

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
        jnz .done
        mov byte [cs:hits+bx], 1
.done:  mov al, 20h
        out 20h, al
        pop bx
        pop ax
        iret

; ============================================================
;  時間
; ============================================================
; wait_tick: 1/60秒待つ。音の止めどきもここで数える。Esc ならすぐ終わる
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
        jmp quit
.s:     cmp byte [snd_len], 0
        je .r
        dec byte [snd_len]
        jnz .r
        call snd_off
.r:     ret

wait_ticks:                         ; CX 回 wait_tick
.l:     push cx
        call wait_tick
        pop cx
        loop .l
        ret

read_pit:
        cli
        xor al, al
        out 43h, al
        in al, 40h
        mov ah, al
        in al, 40h
        xchg al, ah
        sti
        ret

; ============================================================
;  音 (PC-8001 の BEEP1/BEEP0 のかわり)
; ============================================================
snd_on:                             ; AX=割る数 CL=鳴らす長さ(1/60秒)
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

beep_wait:                          ; AX=割る数 CX=長さ。鳴り終わるまで待つ
        push cx
        mov cl, 0FFh
        call snd_on
        pop cx
        call wait_ticks
        jmp snd_off

click:                              ; 400  BEEP1:BEEP0 (一瞬)
        mov ax, BEEP_DIV
        mov cl, 1
        jmp snd_on

; ============================================================
;  自作の字を VGA の字の記憶場所へ直接書く
; ============================================================
load_font:
        cli
        mov dx, 3C4h
        mov ax, 0100h
        out dx, ax
        mov ax, 0402h
        out dx, ax
        mov ax, 0704h
        out dx, ax
        mov ax, 0300h
        out dx, ax
        mov dx, 3CEh
        mov ax, 0204h
        out dx, ax
        mov ax, 0005h
        out dx, ax
        mov ax, 0406h
        out dx, ax
        sti
        push es
        mov ax, 0A000h
        mov es, ax
        mov si, glyphs
        mov dx, NGLYPH
.g:     lodsb                       ; 字の番号
        xor ah, ah
        mov cl, 5
        shl ax, cl
        mov di, ax
        mov cx, 16
        rep movsb
        dec dx
        jnz .g
        pop es
        cli
        mov dx, 3C4h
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

; ============================================================
;  表と文字 (BASIC の DATA など)
; ============================================================
ytab:   db 13,11,9,8,7,7,8,9,11,13                              ; 1250  ジャンプ
ltab:   db 13,11,9,8,8,7,7,7,7,7,7,7,7,7,7,8,8,9,11,13          ; 1260  大ジャンプ

s_1up_hi:   db '1UP          HIGH SCORE',0
s_jump:     db 'JUMP [SPACE]',0
s_keys:     db '[',1Bh,'] <=        => [',1Ah,']',0
s_1up:      db '1UP :',0
s_dollar:   db '$= 100',0
s_round:    db 'ROUND',0
s_pts:      db 'pts',0
s_blank8:   db '        ',0
s_out:      db '>> OUT !!<<',0
s_gameover: db '>> GAME OVER <<',0
s_bonus:    db 'BOUNS',0            ; 誌面のつづりのまま
s_theend:   db '>> THE  END <<',0

%include "dw_data.inc"

; ============================================================
;  変数
; ============================================================
section .bss
alignb 2
vars_start:
old9:       resw 2
sp0:        resw 1
pit_last:   resw 1
pit_acc:    resw 1
hi:         resw 2          ; ハイスコア
sc:         resw 2          ; 点数 (4倍)
kpos:       resw 1          ; K (4倍)
po:         resw 1          ; $ の点
pf:         resw 1          ; 最後に $ を取った K
bonus:      resw 1
cur:        resw 1
round:      resb 1          ; R (0〜3)
hround:     resb 1          ; H (いちばん先まで行った面)
half:       resb 1          ; N (0=前半 1=後半)
speed:      resb 1          ; S (4倍: 0〜6)
fj:         resb 1          ; F (0=走る 1=ジャンプ 2=大ジャンプ)
tj:         resb 1          ; T
c_anim:     resb 1          ; C
lives:      resb 1          ; PA
key:        resb 1
step_wait:  resb 1
snd_len:    resb 1
numbuf:     resb 10
hits:       resb 128
alignb 2
j0:         resb J0LEN      ; J$(0,M)
j1:         resb J1LEN      ; J$(1,M)
vars_end:
