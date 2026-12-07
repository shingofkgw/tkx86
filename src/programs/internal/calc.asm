; =============================================================================
; Calc (I) - TKx86 Internal sample program: a small calculator
; Build : nasm calc.asm -o calc.bin
; Screen: the TKx86 display, 26 x 10 cells from row 1, col 14 (green text).
;           [ 7] / [ 2] = [  3.5]      rows 0-2: first number, sign, second number, answer
;                                      row 3   : blank
;           7  8  9          + [up]    rows 4-7: the keys
;           4  5  6          - [down]
;           1  2  3          x [right]
;           C  0  = [Enter]  / [left]  (the sign / is shown as the divide sign)
;                                      row 8   : blank
;           To quit  [Esc]             row 9
; Use   : the first number (2 digits at most), a sign, the second number,
;         Enter: the answer. A digit after the answer starts a new calculation.
;         A key that is taken is lit (black on green) for about 0.2 s;
;         a key that is not taken now is not lit.
; Keys  : 0-9, + - * /, the arrow keys for the signs, Enter (or =),
;         C = empty the box being typed (after the answer: everything), Esc = end (INT 20h).
; Answer: divide = 1 place after the point, the rest cut off (7 / 2 = 3.5,
;         2 / 3 = 0.6); no point when it divides exactly (6 / 2 = 3). / 0 = "E".
; =============================================================================
cpu 8086
[BITS 16]
org 0                       ; TKx86 loads a program at 5000:0000

VRAM    equ 0xB800          ; text screen memory: 2 bytes per cell (char, colour)
TOP     equ 1               ; the 26 x 10 area: top row
LEFT    equ 14              ;                   left column
ATTR    equ 0x0A            ; light green on black
ATTR_ON equ 0xA0            ; black on light green (a lit key)
FLASH   equ 4               ; a key stays lit 4 timer ticks (about 0.2 s)
MAXIN   equ 99              ; a number that is typed: 2 digits
SIGN_DIV equ 0xF6            ; the divide sign in the character set
DROW    equ TOP + 1         ; the row inside the boxes
ACOL    equ LEFT + 2        ; box: the first number (2 cells inside)
SCOL    equ LEFT + 7        ; the sign
BCOL    equ LEFT + 9        ; box: the second number (2 cells inside)
ECOL    equ LEFT + 14       ; "="
CCOL    equ LEFT + 16       ; box: the answer (5 cells inside)
KROW    equ TOP + 4         ; the first row of keys

start:
    mov ax, VRAM
    mov es, ax              ; ES = screen
    cld

    mov di, (TOP * 80 + LEFT) * 2       ; clear the 26 x 10 area
    mov dx, 10
.clr:
    push di
    mov cx, 26
    mov ax, (ATTR << 8) | ' '
    rep stosw
    pop di
    add di, 160             ; next row (80 cells x 2 bytes)
    dec dx
    jnz .clr

    mov di, (TOP * 80 + ACOL) * 2       ; the 3 boxes
    mov cx, 2
    call box
    mov di, (TOP * 80 + BCOL) * 2
    mov cx, 2
    call box
    mov di, (TOP * 80 + CCOL) * 2
    mov cx, 5
    call box

    xor bx, bx              ; the 16 keys
.keys:
    mov ah, ATTR
    call key
    inc bx
    cmp bx, 16
    jb .keys

    mov si, texts           ; the key names: [up] .. [Enter], "To quit"
.txt:
    lodsb                   ; row (FFh = end)
    cmp al, 0xFF
    je .tdone
    mov ah, 80
    mul ah
    mov di, ax
    lodsb                   ; column (from LEFT)
    xor ah, ah
    add di, ax
    add di, LEFT
    shl di, 1
    mov ah, ATTR
.tch:
    lodsb
    or al, al
    jz .txt
    stosw
    jmp .tch
.tdone:

main:
    cmp byte [lit], 0xFF    ; a key is lit: time to put it out?
    je .key
    xor ah, ah
    int 0x1A                ; DX = timer ticks (about 18.2 per second)
    sub dx, [lit_t]
    cmp dx, FLASH
    jb .key
    call unlight
.key:
    mov ah, 0x01            ; a key? (ZF = 1: none)
    int 0x16
    jz main
    xor ah, ah              ; take it: AL = ASCII, AH = scan code
    int 0x16
    cmp al, 0x1B            ; Esc?
    je quit
    call label              ; AL = the key on the pad (0 = not one)
    or al, al
    jz main
    push ax
    call press              ; do what the key says. CF = 1: not taken now
    pop ax
    jc main                 ; (not taken: not lit)
    push ax
    call unlight            ; the key lit before goes out
    pop ax
    xor bx, bx              ; BX = its number 0-15
.find:
    cmp al, [keys + bx]
    je .hit
    inc bx
    jmp .find
.hit:
    mov [lit], bl           ; light it, remember when
    mov ah, ATTR_ON
    call key
    xor ah, ah
    int 0x1A
    mov [lit_t], dx
    call show
    jmp main

quit:
    int 0x20                ; end

; ---- drawing

box:                        ; DI = top left, CX = cells inside: a thin box, 3 rows
    mov si, frame
    mov ah, ATTR
    mov dx, 3
.row:
    push cx
    push di
    lodsb                   ; left
    stosw
    lodsb                   ; middle, CX times
    rep stosw
    lodsb                   ; right
    stosw
    pop di
    pop cx
    add di, 160
    dec dx
    jnz .row
    ret

key:                        ; BX = key 0-15, AH = colour: draw it. Keeps BX
    push ax
    mov al, bl
    shr al, 1
    shr al, 1               ; AL = row of the pad 0-3
    add al, KROW
    mov dl, 80
    mul dl                  ; AX = screen row * 80
    mov si, bx
    and si, 3               ; SI = column of the pad 0-3
    mov dl, [kcol + si]
    xor dh, dh
    add ax, dx
    add ax, LEFT
    shl ax, 1
    mov di, ax              ; DI = (row * 80 + col) * 2
    pop ax
    mov al, [keys + bx]
    stosw
    ret

unlight:                    ; the lit key back to green on black
    mov bl, [lit]
    cmp bl, 0xFF
    je .r
    xor bh, bh
    mov ah, ATTR
    call key
    mov byte [lit], 0xFF
.r:
    ret

show:                       ; the boxes, the sign and "=", from the numbers kept
    mov ax, (ATTR << 8) | ' '           ; blank them all
    mov di, (DROW * 80 + ACOL + 1) * 2
    stosw
    stosw
    mov [es:(DROW * 80 + SCOL) * 2], ax
    mov di, (DROW * 80 + BCOL + 1) * 2
    stosw
    stosw
    mov [es:(DROW * 80 + ECOL) * 2], ax
    mov di, (DROW * 80 + CCOL + 1) * 2
    mov cx, 5
    rep stosw

    cmp byte [typed], 0     ; the first number
    je .s
    mov al, [nums]
    xor ah, ah
    mov di, (DROW * 80 + ACOL + 2) * 2
    xor dl, dl
    call num
.s:
    cmp byte [stage], 0     ; the sign
    je .r
    mov al, [op]
    mov ah, ATTR
    mov [es:(DROW * 80 + SCOL) * 2], ax
    cmp byte [typed + 1], 0 ; the second number
    je .e
    mov al, [nums + 1]
    xor ah, ah
    mov di, (DROW * 80 + BCOL + 2) * 2
    xor dl, dl
    call num
.e:
    cmp byte [stage], 2     ; "=" and the answer
    jne .r
    mov word [es:(DROW * 80 + ECOL) * 2], (ATTR << 8) | '='
    cmp byte [err], 0
    je .a
    mov word [es:(DROW * 80 + CCOL + 5) * 2], (ATTR << 8) | 'E'
    ret
.a:
    mov ax, [ans]
    mov dl, [tenths]
    mov di, (DROW * 80 + CCOL + 5) * 2
    jmp num
.r:
    ret

num:                        ; AX = number, DI = its last cell (right-aligned),
    mov bx, 10              ;   DL = 1: AX is in tenths (35 -> "3.5")
    xor cx, cx              ; CX = 1: minus
    or ax, ax
    jns .p
    neg ax
    inc cx
.p:
    or dl, dl
    jz .d
    xor dx, dx              ; the tenths digit, then the point
    div bx
    add dl, '0'
    mov dh, ATTR
    mov [es:di], dx
    sub di, 2
    mov word [es:di], (ATTR << 8) | '.'
    sub di, 2
.d:
    xor dx, dx
    div bx                  ; AX = the rest of the number, DX = the last digit
    add dl, '0'
    mov dh, ATTR
    mov [es:di], dx
    sub di, 2               ; one cell to the left
    or ax, ax
    jnz .d
    jcxz .r
    mov word [es:di], (ATTR << 8) | '-'
.r:
    ret

; ---- the keyboard

label:                      ; AL = ASCII, AH = scan code -> AL = the key on the pad, 0 = not one
    cmp al, '0'
    jb .other
    cmp al, '9'
    jbe .r                  ; a digit is itself
.other:
    mov si, alias           ; pairs: what was typed, which key it is
    or al, al
    jz .arrow
    cmp al, 0xE0
    jne .l
.arrow:
    mov al, ah              ; an arrow key: look for its scan code
    mov si, arrows
.l:
    mov ah, [si]
    or ah, ah
    jz .no                  ; end of the list
    cmp al, ah
    je .yes
    add si, 2
    jmp .l
.yes:
    mov al, [si + 1]
.r:
    ret
.no:
    xor al, al
    ret

; ---- the calculator
; stage 0: the first number is typed, 1: the sign is given, the second number is typed,
;       2: the answer is shown. Each routine: CF = 0 the key is taken, CF = 1 not now.

press:                      ; AL = the key: '0'-'9', + - x SIGN_DIV, =, C
    cmp byte [stage], 2
    jb .in
    cmp al, 'C'             ; the answer is shown: C empties everything
    je reset
    call isdig
    jc no
    push ax                 ; a digit: a new calculation starts
    call reset
    pop ax
.in:
    cmp al, 'C'
    je clear
    cmp al, '='
    je equal
    call isdig
    jnc digit
                            ; (else: a sign)
sign:                       ; AL = + - x SIGN_DIV
    cmp byte [stage], 0
    jne .s1
    cmp byte [typed], 0
    je no                   ; no first number yet
    mov byte [stage], 1
    jmp .set
.s1:
    cmp byte [typed + 1], 0
    jne no                  ; the second number is there: not now
.set:
    mov [op], al            ; (before the second number: the sign can change)
    clc
    ret

digit:                      ; the box being typed = number x 10 + digit (2 digits at most)
    sub al, '0'
    mov cl, al
    xor ch, ch              ; CX = the digit
    mov bl, [stage]
    xor bh, bh              ; BX = 0 first box, 1 second box
    mov al, [nums + bx]
    mov ah, 10
    mul ah
    add ax, cx
    cmp ax, MAXIN
    ja no                   ; would be 3 digits: not taken
    mov [nums + bx], al
    mov byte [typed + bx], 1
    clc
    ret

clear:                      ; C: the box being typed is emptied
    mov bl, [stage]
    xor bh, bh
    cmp byte [typed + bx], 0
    je no                   ; it is empty already
    mov byte [nums + bx], 0
    mov byte [typed + bx], 0
    clc
    ret

equal:                      ; Enter / =
    cmp byte [stage], 1
    jne no
    cmp byte [typed + 1], 0
    je no                   ; no second number yet
    call calc
    mov byte [stage], 2
    clc
    ret

reset:                      ; everything empty, back to the first number
    xor ax, ax
    mov [nums], ax
    mov [typed], ax
    mov [stage], al
    clc
    ret

isdig:                      ; AL = '0'-'9'? CF = 0: yes
    cmp al, '0'
    jb no
    cmp al, '9'
    ja no
    clc
    ret

no:                         ; not taken
    stc
    ret

calc:                       ; ans = first (op) second; tenths = 1: ans is in tenths; err = 1: E
    mov byte [tenths], 0
    mov byte [err], 0
    mov al, [nums]
    xor ah, ah
    mov cx, ax              ; CX = the first number
    mov al, [nums + 1]      ; AX = the second number
    mov dl, [op]
    cmp dl, '+'
    je .add
    cmp dl, '-'
    je .sub
    cmp dl, 'x'
    je .mul
    or ax, ax               ; divide
    jz .e                   ; by 0
    mov bx, ax              ; BX = the second number
    mov ax, 10
    mul cx                  ; DX:AX = the first number x 10 (DX = 0)
    div bx                  ; AX = the answer in tenths (the rest cut off), DX = the rest
    mov si, ax
    or dx, dx
    jnz .t                  ; a rest: it does not divide exactly
    xor dx, dx
    mov bx, 10
    div bx                  ; AX = whole, DX = the tenths digit
    or dx, dx
    jz .set                 ; divides exactly: no point (6 / 2 = 3)
.t:
    mov ax, si
    mov byte [tenths], 1
    jmp .set
.add:
    add ax, cx
    jmp .set
.sub:
    sub cx, ax              ; first - second (may be minus)
    mov ax, cx
    jmp .set
.mul:
    mul cx                  ; 99 x 99 = 9801 at most: always fits
.set:
    mov [ans], ax
    ret
.e:
    mov byte [err], 1
    ret

; ---- data

nums    db 0, 0             ; the first and the second number
typed   db 0, 0             ; 1 = a digit is in that box
stage   db 0                ; 0 first number, 1 second number, 2 answer
op      db 0                ; the sign: '+' '-' 'x' SIGN_DIV
ans     dw 0                ; the answer
tenths  db 0                ; 1 = ans is in tenths
err     db 0                ; 1 = "E" (divide by 0)
lit     db 0xFF             ; the lit key 0-15 (FFh = none)
lit_t   dw 0                ; the timer tick when it was lit

keys    db "789+456-123xC0=", SIGN_DIV       ; the pad, row by row
kcol    db 2, 5, 8, 19                  ; the 4 columns (cells from LEFT)

texts   db KROW,     21, "[", 0x18, "]", 0      ; row, column (from LEFT), text
        db KROW + 1, 21, "[", 0x19, "]", 0
        db KROW + 2, 21, "[", 0x1A, "]", 0
        db KROW + 3, 21, "[", 0x1B, "]", 0
        db KROW + 3, 10, "[Enter]", 0
        db TOP + 9,   2, "To quit  [Esc]", 0
        db 0xFF

frame   db 0xDA, 0xC4, 0xBF     ; a box: left, middle, right of each row
        db 0xB3, ' ',  0xB3
        db 0xC0, 0xC4, 0xD9

alias   db '+', '+',  '-', '-',  '*', 'x',  'x', 'x',  'X', 'x',  '/', SIGN_DIV
        db 0x0D, '=', '=', '='
        db 'c', 'C',  'C', 'C'
        db 0
arrows  db 0x48, '+',  0x50, '-',  0x4D, 'x',  0x4B, SIGN_DIV    ; up, down, right, left
        db 0
