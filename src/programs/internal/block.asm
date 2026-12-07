; =============================================================================
; Block (I) - TKx86 Internal sample program: a block breaking game
; Build : nasm block.asm -o block.bin
; Screen: the TKx86 display, 26 x 10 cells from row 1, col 14.
;           row 0   : (blank: the ball can go round behind the blocks)
;           rows 1-3: blocks, 5 a row, 4 cells each, 1 cell apart
;           row 9   : the paddle, 5 cells
; Blocks and the paddle are the same character (DFh, the upper half of a cell).
; Ball  : moves 1 row up or down a step, and 1 or 2 cells sideways.
;         Across and down are tried one after the other: what it meets turns
;         that way back (a wall, a block; the ceiling). A block it meets goes.
;         On the paddle, the place decides the way: the ends send it out flat
;         (2 cells), the next ones steep (1 cell), the middle: steep, the same side.
;         Missed: the ball goes down beside the paddle and stays a moment
;         (the paddle stops meanwhile, so it never covers the ball).
;         A new ball (at the start, after a miss) shows in row 4 at random and
;         waits: Left / Right sets it going (down). No score, no end.
;         All blocks gone: they are put back.
; Keys  : Left / Right held down: the paddle moves; let go: it stops.
;         Esc = end (INT 20h)
; Rule  : besides the BIOS, this program reads the keyboard port 60h: the BIOS
;         tells only that a key was pressed, the port also tells when it is let go.
; =============================================================================
cpu 8086
[BITS 16]
org 0                       ; TKx86 loads a program at 5000:0000

VRAM    equ 0xB800          ; text screen memory: 2 bytes per cell (char, colour)
TOP     equ 1               ; the 26 x 10 area: top row
LEFT    equ 14              ;                   left column
W       equ 26              ; columns
ATTR    equ 0x0A            ; light green on black
BLOCK   equ 0xDF            ; a block / the paddle: the upper half of a cell
BALL    equ 0x07            ; a small round dot
PROW    equ 9               ; the paddle row
PW      equ 5               ; the paddle width
SROW    equ 4               ; a new ball starts in this row
MISSW   equ 3               ; a missed ball stays beside the paddle 3 steps (about 0.5 s)
BTICKS  equ 3               ; the ball moves every 3 timer ticks (about 6 steps a second)
PTICKS  equ 1               ; the paddle moves every timer tick (about 18 cells a second)

start:
    mov ax, VRAM
    mov es, ax              ; ES = screen
    cld

    mov di, (TOP * 80 + LEFT) * 2       ; clear the 26 x 10 area
    mov dx, 10
.clr:
    push di
    mov cx, W
    mov ax, (ATTR << 8) | ' '
    rep stosw
    pop di
    add di, 160             ; next row (80 cells x 2 bytes)
    dec dx
    jnz .clr

    xor ah, ah
    int 0x1A                ; DX = timer ticks
    mov [seed], dx          ; the random numbers start from the clock
    mov [btime], dx
    mov [ptime], dx
    in al, 0x60             ; the key code the port has now: not a new press
    mov [last60], al
    call blocks
    call paddle
    call serve

main:
    mov ah, 0x01            ; the BIOS keyboard buffer: a key? (ZF = 1: none)
    int 0x16
    jz .port
    xor ah, ah              ; take it (the arrow keys come here too: thrown away)
    int 0x16
    cmp al, 0x1B            ; Esc?
    je quit
.port:
    in al, 0x60             ; the keyboard port: the last scan code it sent
    cmp al, 0xE0            ; (the arrow keys send E0h first: not looked at)
    je .p4
    cmp al, [last60]
    je .p4                  ; nothing new (a key held down sends the same code again)
    mov [last60], al
    cmp al, 0x4B            ; Left pressed
    jne .p1
    mov byte [dir], -1
    mov byte [hold], 0      ; a waiting ball starts
.p1:
    cmp al, 0x4D            ; Right pressed
    jne .p2
    mov byte [dir], 1
    mov byte [hold], 0
.p2:
    cmp al, 0xCB            ; Left let go (4Bh + 80h)
    jne .p3
    cmp byte [dir], -1
    jne .p3
    mov byte [dir], 0
.p3:
    cmp al, 0xCD            ; Right let go (4Dh + 80h)
    jne .p4
    cmp byte [dir], 1
    jne .p4
    mov byte [dir], 0
.p4:
    xor ah, ah
    int 0x1A                ; DX = timer ticks
    mov ax, dx
    sub ax, [ptime]
    cmp ax, PTICKS
    jb .ball
    mov [ptime], dx         ; time for the paddle
    push dx
    call movepad
    pop dx
.ball:
    mov ax, dx
    sub ax, [btime]
    cmp ax, BTICKS
    jb main
    mov [btime], dx         ; time for the ball
    call moveball
    jmp main

quit:
    int 0x20                ; end

; ---- the ball

moveball:
    cmp byte [hold], 0      ; a new ball waits for Left / Right
    je .g
    ret
.g:
    cmp byte [gone], 0      ; a missed ball is shown beside the paddle a moment
    je .go
    dec byte [gone]
    jnz .wait
    call paddle             ; (the paddle row without the ball)
    jmp serve               ; then a new ball
.wait:
    ret
.go:
    mov al, [ballx]         ; the ball off the screen
    mov ah, [bally]
    call cell
    mov word [es:di], (ATTR << 8) | ' '

    mov cl, [vx]            ; across: |vx| steps of 1 cell
    or cl, cl
    jns .across
    neg cl
.across:
    mov al, [ballx]
    inc al
    cmp byte [vx], 0
    jg .a1
    sub al, 2               ; (to the left)
.a1:
    cmp al, W
    jae .back               ; a wall (left of 0 is FFh: also W or more)
    mov ah, [bally]
    call cell
    cmp byte [es:di], BLOCK
    jne .amove
    call hit                ; a block: it goes
.back:
    neg byte [vx]           ; and the ball turns back
    jmp .anext
.amove:
    mov [ballx], al
.anext:
    dec cl
    jnz .across

    mov al, [bally]         ; down / up: 1 step
    add al, [vy]
    js .turn                ; above the top: the ceiling
    cmp al, PROW
    je .pad
    mov ah, al
    mov al, [ballx]
    call cell
    cmp byte [es:di], BLOCK
    jne .vmove
    call hit                ; a block: it goes
.turn:
    neg byte [vy]           ; and the ball turns back
    jmp .draw
.vmove:
    mov [bally], ah
    jmp .draw
.pad:                       ; the paddle row: is the paddle there?
    mov al, [ballx]
    sub al, [px]            ; AL = 0-4: where on the paddle
    cmp al, PW
    jae .miss               ; missed (left of the paddle is FFh..)
    mov byte [vy], -1       ; up again
    xor ah, ah
    mov si, ax
    mov al, [angle + si]
    or al, al
    jnz .set
    mov al, 1               ; the middle: steep, the same side as before
    cmp byte [vx], 0
    jg .set
    mov al, -1
.set:
    mov [vx], al
    jmp .draw
.miss:                      ; the ball goes down beside the paddle, so the miss is seen
    mov byte [bally], PROW
    mov byte [gone], MISSW
.draw:
    mov al, [ballx]
    mov ah, [bally]
    call cell
    mov word [es:di], (ATTR << 8) | BALL
    ret

serve:                      ; a new ball: row 4, a random column, going down, left or right
    call rand
    mov al, ah
    xor ah, ah
    mov dl, W
    div dl                  ; AH = 0-25
    mov [ballx], ah
    mov byte [bally], SROW
    mov byte [vy], 1
    call rand
    mov al, 1
    test ah, 0x80           ; half the time: to the left
    jz .r
    mov al, -1
.r:
    mov [vx], al
    mov byte [hold], 1
    mov al, [ballx]
    mov ah, [bally]
    call cell
    mov word [es:di], (ATTR << 8) | BALL
    ret

hit:                        ; AL = x, AH = y of a block cell: the whole block (4 cells) goes.
    push ax                 ;   Keeps AX, CX
    push cx
    mov dl, ah              ; DL = y
    xor ah, ah
    dec al
    mov cl, 5
    div cl                  ; AL = the block number in the row (blocks start at 1, 6, 11 ..)
    mul cl
    inc al                  ; AL = its first cell
    mov ah, dl
    call cell
    mov cx, 4
    mov ax, (ATTR << 8) | ' '
    rep stosw
    dec byte [left]
    jnz .r
    call blocks             ; all gone: put them back
.r:
    pop cx
    pop ax
    ret

; ---- the paddle and the blocks

movepad:                    ; one cell the way it is held
    cmp byte [gone], 0      ; a missed ball is shown: the paddle stops
    jne .r
    mov al, [px]
    add al, [dir]
    js .r                   ; past the left end
    cmp al, W - PW
    ja .r                   ; past the right end
    cmp al, [px]
    je .r                   ; not held
    mov [px], al
    call paddle
.r:
    ret

paddle:                     ; the paddle row: blank, then the paddle at px
    xor al, al
    mov ah, PROW
    call cell
    mov cx, W
    mov ax, (ATTR << 8) | ' '
    rep stosw
    mov al, [px]
    mov ah, PROW
    call cell
    mov cx, PW
    mov ax, (ATTR << 8) | BLOCK
    rep stosw
    cmp byte [gone], 0      ; a missed ball is in this row: draw it again
    je .r
    mov al, [ballx]
    mov ah, PROW
    call cell
    mov word [es:di], (ATTR << 8) | BALL
.r:
    ret

blocks:                     ; rows 1-3: 5 blocks each, at columns 1, 6, 11, 16, 21
    mov ah, 1               ; AH = row
.row:
    mov al, 1               ; AL = column
.b:
    call cell
    push ax
    mov cx, 4
    mov ax, (ATTR << 8) | BLOCK
    rep stosw
    pop ax
    add al, 5
    cmp al, W
    jb .b
    inc ah
    cmp ah, 4
    jb .row
    mov byte [left], 15
    ret

; ---- helpers

cell:                       ; AL = x (0-25), AH = y (0-9) -> DI = its place on the screen.
    push ax                 ;   Keeps AX, DX
    push dx
    mov dl, al
    xor dh, dh
    mov al, ah
    add al, TOP
    mov ah, 80
    mul ah                  ; AX = screen row * 80
    add ax, dx
    add ax, LEFT
    shl ax, 1
    mov di, ax              ; DI = (row * 80 + col) * 2
    pop dx
    pop ax
    ret

rand:                       ; AX = the next random number (the same calculation as the TKx86 LEDs).
    push dx                 ;   The upper byte (AH) is the most random part. Keeps BX, CX
    mov ax, [seed]
    mov dx, 25173
    mul dx
    add ax, 13849
    mov [seed], ax
    pop dx
    ret

; ---- data

angle   db -2, -1, 0, 1, 2  ; the paddle: sideways steps by the place hit (0 = the middle)

ballx   db 0                ; the ball: column 0-25
bally   db 0                ;           row 0-8
vx      db 1                ;           sideways: -2, -1, 1, 2
vy      db 1                ;           up -1 / down 1
hold    db 0                ; 1 = a new ball waits for Left / Right
gone    db 0                ; a missed ball: steps it is still shown beside the paddle
px      db (W - PW) / 2     ; the paddle: its left cell
dir     db 0                ; the arrow key held: -1 left, 1 right, 0 none
last60  db 0                ; the last code read from the port
left    db 0                ; blocks left
seed    dw 0
btime   dw 0                ; the timer tick of the last ball step
ptime   dw 0                ; the timer tick of the last paddle step
