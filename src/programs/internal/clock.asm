; =============================================================================
; Clock (I) - TKx86 Internal sample program: a big "mm:ss" clock
; Build : nasm clock.asm -o clock.bin
; Screen: the TKx86 display, 26 x 10 cells from row 1, col 14 (green text).
;         The digits are made of the thin frame characters, 4 x 5 cells each.
;         Row 9: "To quit  [Esc]" (the same place as Calc).
;         2026-12-02: 2 own chars, half vertical lines (01h lower half, 02h upper half), for the
;         ends of 1, 4 and 7: a full "|" stuck out above / below the other digits.
;         (TKx86 puts the normal font back when the program ends.)
; Keys  : Esc = end (INT 20h: back to TKx86)
; =============================================================================
cpu 8086
[BITS 16]
org 0                       ; TKx86 loads a program at 5000:0000

VRAM    equ 0xB800          ; text screen memory: 2 bytes per cell (char, colour)
TOP     equ 1               ; the 26 x 10 area: top row
LEFT    equ 14              ;                   left column
ATTR    equ 0x0A            ; light green on black
DROW    equ TOP + 2         ; digits: rows 3-7 (centred in the 10 rows)
DCOL    equ LEFT + 2        ; digits: "mm:ss" = 21 cells, centred in the 26

start:
    mov ax, VRAM
    mov es, ax              ; ES = screen
    cld

    mov ax, 0x1100          ; 2 own chars: 01h, 02h (16 rows each, from "half")
    mov bp, half            ;   ES:BP = the char data, so ES = CS for a moment
    push cs
    pop es
    mov cx, 2               ; 2 chars
    mov dx, 0x01            ; from char 01h
    mov bx, 0x1000          ; 16 rows per char, font block 0
    int 0x10
    mov ax, VRAM
    mov es, ax              ; ES = screen again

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

    mov word [es:((DROW + 1) * 80 + DCOL + 10) * 2], (ATTR << 8) | 0xFE   ; colon: 2 small squares
    mov word [es:((DROW + 3) * 80 + DCOL + 10) * 2], (ATTR << 8) | 0xFE

    mov si, s_quit          ; row 9: "To quit  [Esc]"
    mov di, ((TOP + 9) * 80 + LEFT + 2) * 2
    mov ah, ATTR
.q:
    lodsb
    or al, al
    jz main
    stosw
    jmp .q

main:
    mov ah, 0x02            ; read the clock: CL = minute, DH = second (BCD)
    int 0x1A
    jc .key                 ; (the clock is busy: try again)
    cmp dh, [last]
    je .key                 ; the same second: nothing to draw
    mov [last], dh
    mov al, cl              ; minutes
    mov di, (DROW * 80 + DCOL) * 2
    call pair
    mov al, [last]          ; seconds
    mov di, (DROW * 80 + DCOL + 12) * 2
    call pair
.key:
    mov ah, 0x01            ; a key? (ZF = 1: none)
    int 0x16
    jz main
    xor ah, ah              ; take it
    int 0x16
    cmp al, 0x1B            ; Esc?
    jne main
    int 0x20                ; end

pair:                       ; AL = 2 digits (BCD, e.g. 35h = "35"), DI = where
    push ax
    mov cl, 4
    shr al, cl              ; the upper 4 bits = tens
    call digit
    pop ax
    and al, 0x0F            ; the lower 4 bits = ones
    add di, 5 * 2           ; 4 cells + 1 cell gap to the right
digit:                      ; AL = 0-9, DI = top left: copy 4 x 5 chars from the table
    push di
    mov ah, 20
    mul ah                  ; AX = AL * 20 (20 bytes per digit)
    mov si, font
    add si, ax
    mov ah, ATTR
    mov dx, 5               ; 5 rows
.row:
    mov cx, 4               ; 4 cells
.cell:
    lodsb                   ; the char from the table
    stosw                   ; -> the screen, with the colour
    loop .cell
    add di, 160 - 4 * 2     ; the next row, back to the left
    dec dx
    jnz .row
    pop di
    ret

last    db 0xFF             ; the second drawn last (FFh = none yet)
s_quit  db "To quit  [Esc]", 0

half:                       ; the own chars: a vertical line that stops at the middle of the cell,
                            ; where the horizontal lines of the frame chars are (row 7)
    db 0, 0, 0, 0, 0, 0, 0                      ; 01h: lower half
    db 0x18, 0x18, 0x18, 0x18, 0x18, 0x18, 0x18, 0x18, 0x18
    db 0x18, 0x18, 0x18, 0x18, 0x18, 0x18, 0x18, 0x18   ; 02h: upper half
    db 0, 0, 0, 0, 0, 0, 0, 0

font:                       ; 10 digits, 4 x 5 chars each, as they appear on the screen
                            ; (01h = lower half of a vertical line, 02h = upper half)
    db 0xDA, 0xC4, 0xC4, 0xBF   ; 0  ┌──┐
    db 0xB3, ' ',  ' ',  0xB3   ;    │  │
    db 0xB3, ' ',  ' ',  0xB3   ;    │  │
    db 0xB3, ' ',  ' ',  0xB3   ;    │  │
    db 0xC0, 0xC4, 0xC4, 0xD9   ;    └──┘

    db ' ',  ' ',  ' ',  0x01   ; 1     ╷
    db ' ',  ' ',  ' ',  0xB3   ;       │
    db ' ',  ' ',  ' ',  0xB3   ;       │
    db ' ',  ' ',  ' ',  0xB3   ;       │
    db ' ',  ' ',  ' ',  0x02   ;       ╵

    db 0xC4, 0xC4, 0xC4, 0xBF   ; 2  ───┐
    db ' ',  ' ',  ' ',  0xB3   ;       │
    db 0xDA, 0xC4, 0xC4, 0xD9   ;    ┌──┘
    db 0xB3, ' ',  ' ',  ' '    ;    │
    db 0xC0, 0xC4, 0xC4, 0xC4   ;    └───

    db 0xC4, 0xC4, 0xC4, 0xBF   ; 3  ───┐
    db ' ',  ' ',  ' ',  0xB3   ;       │
    db 0xC4, 0xC4, 0xC4, 0xB4   ;    ───┤
    db ' ',  ' ',  ' ',  0xB3   ;       │
    db 0xC4, 0xC4, 0xC4, 0xD9   ;    ───┘

    db 0x01, ' ',  ' ',  0x01   ; 4  ╷  ╷
    db 0xB3, ' ',  ' ',  0xB3   ;    │  │
    db 0xC0, 0xC4, 0xC4, 0xB4   ;    └──┤
    db ' ',  ' ',  ' ',  0xB3   ;       │
    db ' ',  ' ',  ' ',  0x02   ;       ╵

    db 0xDA, 0xC4, 0xC4, 0xC4   ; 5  ┌───
    db 0xB3, ' ',  ' ',  ' '    ;    │
    db 0xC0, 0xC4, 0xC4, 0xBF   ;    └──┐
    db ' ',  ' ',  ' ',  0xB3   ;       │
    db 0xC4, 0xC4, 0xC4, 0xD9   ;    ───┘

    db 0xDA, 0xC4, 0xC4, 0xC4   ; 6  ┌───
    db 0xB3, ' ',  ' ',  ' '    ;    │
    db 0xC3, 0xC4, 0xC4, 0xBF   ;    ├──┐
    db 0xB3, ' ',  ' ',  0xB3   ;    │  │
    db 0xC0, 0xC4, 0xC4, 0xD9   ;    └──┘

    db 0xC4, 0xC4, 0xC4, 0xBF   ; 7  ───┐
    db ' ',  ' ',  ' ',  0xB3   ;       │
    db ' ',  ' ',  ' ',  0xB3   ;       │
    db ' ',  ' ',  ' ',  0xB3   ;       │
    db ' ',  ' ',  ' ',  0x02   ;       ╵

    db 0xDA, 0xC4, 0xC4, 0xBF   ; 8  ┌──┐
    db 0xB3, ' ',  ' ',  0xB3   ;    │  │
    db 0xC3, 0xC4, 0xC4, 0xB4   ;    ├──┤
    db 0xB3, ' ',  ' ',  0xB3   ;    │  │
    db 0xC0, 0xC4, 0xC4, 0xD9   ;    └──┘

    db 0xDA, 0xC4, 0xC4, 0xBF   ; 9  ┌──┐
    db 0xB3, ' ',  ' ',  0xB3   ;    │  │
    db 0xC0, 0xC4, 0xC4, 0xB4   ;    └──┤
    db ' ',  ' ',  ' ',  0xB3   ;       │
    db 0xC4, 0xC4, 0xC4, 0xD9   ;    ───┘
