; =============================================================================
; Pacpac (I) - TKx86 Internal sample program: eat the dots in a maze
; Build : nasm pacpac.asm -o pacpac.bin
; Screen: the TKx86 display, 26 x 10 cells from row 1, col 14 (all display green).
;         The maze is kept as the 260 characters of the screen (the table "maze").
;         "board" is a copy of it that changes: an eaten dot becomes a space.
;         Pacpac (O) and the 2 enemies (EFh, an upside-down U) are drawn over the board.
; Pacpac: goes on the way it faces until a wall. An arrow key sets the next way:
;         it turns as soon as it can (the key may be pressed before the corner).
;         * is a special dot: it does nothing (yet).
; Enemy : at every cell it takes the way that brings it nearest Pacpac (never back
;         the way it came, unless there is no other way). They chase about 10 s,
;         then go to their corners about 7 s (as the real game does), and again.
;         The second enemy also goes to its corner when it is near Pacpac (5 cells
;         or less), so the two do not catch Pacpac between them so much.
;         It leaves the house a little later.
;         In the house the enemies go for the door. Pacpac cannot go in the house;
;         an enemy can pass the door only going up (out).
; Start : at the start, when Pacpac is caught and when all the dots are eaten,
;         everyone goes back to the start (the enemies to the house, the second
;         one leaves later again) and everything stops until an arrow key.
;         When all the dots are eaten, the dots come back too.
; Keys  : the arrow keys, Esc = end (INT 20h)
; =============================================================================
cpu 8086
[BITS 16]
org 0                       ; TKx86 loads a program at 5000:0000

VRAM    equ 0xB800          ; text screen memory: 2 bytes per cell (char, colour)
TOP     equ 1               ; the 26 x 10 area: top row
LEFT    equ 14              ;                   left column
W       equ 26
H       equ 10
ATTR    equ 0x0A            ; the display green
PAC     equ 'O'
ENEMY   equ 0xEF            ; an upside-down U
DOT     equ 0xFA            ; a dot
SPECIAL equ '*'             ; a special dot
PTICKS  equ 3               ; Pacpac: a step every 3 timer ticks (about 6 a second)
ETICKS  equ 6               ; the enemies: every 6 ticks (about 3 a second)
LATE    equ 8               ; the second enemy waits 8 steps (about 2.5 s)
CHASE   equ 30              ; the enemies chase Pacpac 30 steps (about 10 s),
SCATTER equ 21              ;   then go to their corners 21 steps (about 7 s), and again
CLOSE   equ 5               ; the second enemy: nearer than this to Pacpac, it goes to its corner
PX0     equ 12              ; Pacpac's start
PY0     equ 8
DOORY   equ 4               ; the house door: row 4, columns 12-13
EXITX   equ 12              ; in the house, the enemies go for this cell (above the door)
EXITY   equ 3
UP      equ 1               ; the ways: 1 up, 2 down, 3 left, 4 right (0 = none)

start:
    mov ax, VRAM
    mov es, ax              ; ES = screen
    cld
    call round              ; the maze, everyone at the start, stopped

main:
    mov ah, 0x01            ; a key? (ZF = 1: none)
    int 0x16
    jz .time
    xor ah, ah              ; take it: AL = ASCII, AH = scan code
    int 0x16
    cmp al, 0x1B            ; Esc?
    je quit
    mov bl, 1               ; the arrow keys by their scan codes
    cmp ah, 0x48            ; up
    je .arrow
    inc bl
    cmp ah, 0x50            ; down
    je .arrow
    inc bl
    cmp ah, 0x4B            ; left
    je .arrow
    inc bl
    cmp ah, 0x4D            ; right
    jne .time
.arrow:
    mov [pnext], bl         ; the next way for Pacpac
    cmp byte [stop], 0
    je .time
    mov byte [stop], 0      ; stopped: the arrow key starts it again
    xor ah, ah
    int 0x1A
    mov [ptime], dx
    mov [etime], dx
.time:
    cmp byte [stop], 0
    jne main
    xor ah, ah
    int 0x1A                ; DX = timer ticks
    mov ax, dx
    sub ax, [ptime]
    cmp ax, PTICKS
    jb .enemy
    mov [ptime], dx         ; time for Pacpac
    push dx
    call pstep
    pop dx
    cmp byte [stop], 0
    jne main
.enemy:
    mov ax, dx
    sub ax, [etime]
    cmp ax, ETICKS
    jb main
    mov [etime], dx         ; time for the enemies
    inc byte [mstep]        ; chase / scatter: count the steps, change at the end
    mov al, CHASE
    cmp byte [scatter], 0
    je .mode
    mov al, SCATTER
.mode:
    cmp [mstep], al
    jb .move
    mov byte [mstep], 0
    xor byte [scatter], 1
.move:
    xor si, si
    call estep
    cmp byte [stop], 0
    jne main
    mov si, 1
    call estep
    jmp main

quit:
    int 0x20                ; end

; ---- Pacpac

pstep:
    mov bl, [pnext]         ; the next way: can it go that way now?
    or bl, bl
    jz .go
    mov al, [px]
    mov ah, [py]
    call next
    xor cl, cl              ; (Pacpac)
    call pass
    jc .go
    mov [pdir], bl          ; yes: it turns
.go:
    mov bl, [pdir]
    or bl, bl
    jz .r                   ; not moving
    mov al, [px]
    mov ah, [py]
    call next
    xor cl, cl
    call pass
    jc .r                   ; a wall: it stops there
    push ax
    mov al, [px]            ; the old cell: the board again
    mov ah, [py]
    call restore
    pop ax
    mov [px], al
    mov [py], ah
    call index              ; a dot here? eat it
    mov dl, [board + bx]
    cmp dl, DOT
    je .eat
    cmp dl, SPECIAL
    jne .draw
.eat:
    mov byte [board + bx], ' '
    dec word [dots]
    jnz .draw
    jmp round               ; all eaten: again from the start
.draw:
    call sprites
    jmp catch
.r:
    ret

; ---- the enemies

estep:                      ; SI = the enemy 0 / 1
    cmp byte [ewait + si], 0
    je .go
    dec byte [ewait + si]   ; still waiting in the house
    ret
.go:
    mov al, [ex + si]       ; the target. In the house (rows 4-5, columns 10-15): the door
    mov ah, [ey + si]
    cmp ah, DOORY
    jb .out
    cmp ah, DOORY + 1
    ja .out
    cmp al, 10
    jb .out
    cmp al, 15
    ja .out
    mov dl, EXITX
    mov dh, EXITY
    jmp .t
.out:
    cmp byte [scatter], 0   ; scattering: its corner
    jne .corner
    cmp si, 1               ; the second enemy near Pacpac: its corner too
    jne .chase
    mov dl, al              ; |x - px| + |y - py|
    sub dl, [px]
    jns .x0
    neg dl
.x0:
    mov dh, ah
    sub dh, [py]
    jns .y0
    neg dh
.y0:
    add dl, dh
    cmp dl, CLOSE
    jbe .corner
.chase:
    mov dl, [px]            ; else: Pacpac
    mov dh, [py]
    jmp .t
.corner:
    mov dl, [cornx + si]
    mov dh, [corny + si]
.t:
    mov [tx], dl
    mov [ty], dh
    mov byte [best], 0
    mov byte [bestd], 0xFF
    mov bl, [ed + si]       ; the way back (not taken)
    xor bh, bh
    mov cl, [back + bx]
    mov [noway], cl
    mov bl, 1               ; try the 4 ways
.way:
    cmp bl, [noway]
    je .nextway
    mov al, [ex + si]
    mov ah, [ey + si]
    call next
    mov cl, 1               ; (an enemy)
    call pass
    jc .nextway
    mov dl, al              ; how far from the target after this step: |x - tx| + |y - ty|
    sub dl, [tx]
    jns .x
    neg dl
.x:
    mov dh, ah
    sub dh, [ty]
    jns .y
    neg dh
.y:
    add dl, dh
    cmp dl, [bestd]
    jae .nextway
    mov [bestd], dl         ; the nearest so far
    mov [best], bl
.nextway:
    inc bl
    cmp bl, 4
    jbe .way
    mov bl, [best]
    or bl, bl
    jnz .move
    mov bl, [noway]         ; no other way: back
    or bl, bl
    jz .r
.move:
    mov [ed + si], bl
    mov al, [ex + si]       ; the old cell: the board again
    mov ah, [ey + si]
    push ax
    call restore
    pop ax
    call next
    mov [ex + si], al
    mov [ey + si], ah
    call sprites
    jmp catch
.r:
    ret

catch:                      ; an enemy on Pacpac? Pacpac to its start, the enemies to the house,
                            ;   everything stops
    mov al, [px]
    mov ah, [py]
    cmp al, [ex]
    jne .e1
    cmp ah, [ey]
    je .c
.e1:
    cmp al, [ex + 1]
    jne .r
    cmp ah, [ey + 1]
    jne .r
.c:
    call restore            ; the cells of Pacpac and the enemies: the board again
    mov al, [ex]
    mov ah, [ey]
    call restore
    mov al, [ex + 1]
    mov ah, [ey + 1]
    call restore
    call einit              ; the enemies back in the house
    mov byte [px], PX0
    mov byte [py], PY0
    mov byte [pdir], 0
    mov byte [pnext], 0
    mov byte [stop], 1
    call sprites
.r:
    ret

; ---- the maze

round:                      ; the dots back, everyone at the start, stopped
    push ds
    pop es                  ; board = maze
    mov si, maze
    mov di, board
    mov cx, W * H
    rep movsb
    mov ax, VRAM
    mov es, ax
    xor ax, ax              ; count the dots, draw the board
    mov [dots], ax
    xor bx, bx              ; BX = 0 .. 259
    mov di, (TOP * 80 + LEFT) * 2
    mov dl, H
.row:
    mov cx, W
.cell:
    mov al, [board + bx]
    cmp al, DOT
    je .dot
    cmp al, SPECIAL
    jne .put
.dot:
    inc word [dots]
.put:
    mov ah, ATTR
    stosw
    inc bx
    loop .cell
    add di, (80 - W) * 2    ; the next row
    dec dl
    jnz .row
    mov byte [px], PX0
    mov byte [py], PY0
    mov byte [pdir], 0
    mov byte [pnext], 0
    call einit
    mov byte [stop], 1
    jmp sprites

einit:                      ; the enemies at the start in the house: place, way, wait
    mov si, estart
    mov di, ex
    push ds
    pop es
    movsw                   ; ex
    movsw                   ; ey
    movsw                   ; ed
    movsw                   ; ewait
    mov ax, VRAM
    mov es, ax
    mov byte [scatter], 0   ; they start by chasing
    mov byte [mstep], 0
    ret

sprites:                    ; the enemies, then Pacpac, over the board
    mov al, [ex]
    mov ah, [ey]
    mov dl, ENEMY
    call put
    mov al, [ex + 1]
    mov ah, [ey + 1]
    call put
    mov al, [px]
    mov ah, [py]
    mov dl, PAC
put:                        ; AL = x, AH = y, DL = char -> the screen
    call cell
    mov dh, ATTR
    mov [es:di], dx
    ret

restore:                    ; AL = x, AH = y: the board's char there -> the screen. Keeps BX
    push bx
    call index
    mov dl, [board + bx]
    call put
    pop bx
    ret

pass:                       ; AL = x, AH = y, BL = the way, CL = 0 Pacpac / 1 enemy.
    push bx                 ;   CF = 0: it can go there. Keeps AX, BX, CX
    push dx
    mov dh, bl
    call index
    mov dl, [board + bx]
    cmp dl, ' '
    je .open
    cmp dl, DOT
    je .ok
    cmp dl, SPECIAL
    je .ok
.no:
    stc
    jmp .r
.open:
    cmp ah, DOORY           ; the door (row 4, columns 12-13)?
    jne .ok
    cmp al, 12
    jb .ok
    cmp al, 13
    ja .ok
    or cl, cl
    jz .no                  ; Pacpac: no
    cmp dh, UP
    jne .no                 ; an enemy: only going up
.ok:
    clc
.r:
    pop dx
    pop bx
    ret

; ---- helpers

next:                       ; AL = x, AH = y, BL = the way -> AL, AH one step that way. Keeps BX
    push bx
    xor bh, bh
    add al, [dx_ + bx]
    add ah, [dy_ + bx]
    pop bx
    ret

index:                      ; AL = x, AH = y -> BX = y * 26 + x. Keeps AX
    push ax
    push dx
    mov dl, al
    xor dh, dh
    mov al, ah
    mov ah, W
    mul ah
    add ax, dx
    mov bx, ax
    pop dx
    pop ax
    ret

cell:                       ; AL = x, AH = y -> DI = its place on the screen. Keeps AX, DX
    push ax
    push dx
    mov dl, al
    xor dh, dh
    mov al, ah
    add al, TOP
    mov ah, 80
    mul ah
    add ax, dx
    add ax, LEFT
    shl ax, 1
    mov di, ax
    pop dx
    pop ax
    ret

; ---- data

dx_     db 0, 0, 0, -1, 1   ; by the way (none, up, down, left, right): x step
dy_     db 0, -1, 1, 0, 0   ;                                         y step
back    db 0, 2, 1, 4, 3    ;                                         the way back

estart  db 11, 14           ; the enemies at the start: x
        db 5, 5             ;                           y
        db 4, 3             ;                           way (right, left)
        db 0, LATE          ;                           steps to wait

px      db PX0              ; Pacpac
py      db PY0
pdir    db 0                ; the way it goes
pnext   db 0                ; the way it will turn
ex      db 0, 0             ; the enemies: x
ey      db 0, 0             ;              y
ed      db 0, 0             ;              way
ewait   db 0, 0             ;              steps to wait
stop    db 1                ; 1 = stopped until an arrow key
dots    dw 0                ; dots left
tx      db 0                ; an enemy's target
ty      db 0
best    db 0
bestd   db 0
noway   db 0
scatter db 0                ; 1 = the enemies go to their corners
mstep   db 0                ; steps in this chase / scatter time
cornx   db 1, 24            ; the corners: the first enemy top left, the second top right
corny   db 1, 1
ptime   dw 0                ; the timer tick of Pacpac's last step
etime   dw 0                ; the timer tick of the enemies' last step

maze:                       ; the screen at the start: 26 x 10 characters
        db 0xDA, 0xC4, 0xC4, 0xC4, 0xC2, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC2, 0xC4, 0xC4, 0xC4, 0xBF   ; ┌───┬────────────────┬───┐
        db 0xB3, 0x2A, 0xFA, 0xFA, 0xB3, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xB3, 0xFA, 0xFA, 0x2A, 0xB3   ; │*··│················│··*│
        db 0xB3, 0xFA, 0xB3, 0xFA, 0xFA, 0xFA, 0xB3, 0xFA, 0xC4, 0xC4, 0xC4, 0xFA, 0xC4, 0xC4, 0xFA, 0xC4, 0xC4, 0xC4, 0xFA, 0xB3, 0xFA, 0xFA, 0xFA, 0xB3, 0xFA, 0xB3   ; │·│···│·───·──·───·│···│·│
        db 0xB3, 0xFA, 0xC0, 0xBF, 0xFA, 0xC4, 0xB4, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xC3, 0xC4, 0xFA, 0xDA, 0xD9, 0xFA, 0xB3   ; │·└┐·─┤············├─·┌┘·│
        db 0xB3, 0xFA, 0xFA, 0xB3, 0xFA, 0xFA, 0xC0, 0xC4, 0xFA, 0xDA, 0xC4, 0xC4, 0x20, 0x20, 0xC4, 0xC4, 0xBF, 0xFA, 0xC4, 0xD9, 0xFA, 0xFA, 0xB3, 0xFA, 0xFA, 0xB3   ; │··│··└─·┌──  ──┐·─┘··│··│
        db 0xC3, 0xC4, 0xFA, 0xC3, 0xC4, 0xFA, 0xFA, 0xFA, 0xFA, 0xB3, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0xB3, 0xFA, 0xFA, 0xFA, 0xFA, 0xC4, 0xB4, 0xFA, 0xC4, 0xB4   ; ├─·├─····│      │····─┤·─┤
        db 0xB3, 0xFA, 0xFA, 0xB3, 0xFA, 0xFA, 0xDA, 0xC4, 0xFA, 0xC0, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xD9, 0xFA, 0xC4, 0xBF, 0xFA, 0xFA, 0xB3, 0xFA, 0xFA, 0xB3   ; │··│··┌─·└──────┘·─┐··│··│
        db 0xB3, 0xFA, 0xC4, 0xD9, 0xFA, 0xC4, 0xD9, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xC0, 0xC4, 0xFA, 0xC0, 0xC4, 0xFA, 0xB3   ; │·─┘·─┘············└─·└─·│
        db 0xB3, 0x2A, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xB3, 0xFA, 0xFA, 0xB3, 0x20, 0x20, 0xB3, 0xFA, 0xFA, 0xB3, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0xFA, 0x2A, 0xB3   ; │*······│··│  │··│······*│
        db 0xC0, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC1, 0xC4, 0xC4, 0xC1, 0xC4, 0xC4, 0xC1, 0xC4, 0xC4, 0xC1, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xC4, 0xD9   ; └───────┴──┴──┴──┴───────┘

board:                      ; the maze now (the dots eaten are spaces): 260 bytes
                            ;   in the memory after the program (not in the file)
