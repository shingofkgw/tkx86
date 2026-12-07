; =============================================================================
; Matrix (I) - TKx86 Internal sample program: letters fall down the display
; Build : nasm matrix.asm -o matrix.bin
; Screen: the TKx86 display, 26 x 10 cells from row 1, col 14.
; How   : every column has a head (its row) and a speed (it moves every 1-3 frames).
;         When a column moves: its cells get one shade darker (the darkest goes),
;         then the head goes one row down and a new letter is put there in the
;         display green (0Ah, the brightest). Below the screen: the column starts
;         again from a random place above it, with a new random speed.
; Colour: the shades darker than 0Ah are colours TKx86 does not use (2, 3, 5, 6),
;         made green here (the VGA DAC). TKx86 sets them back when the program ends.
; Keys  : Esc = end (INT 20h)
; =============================================================================
cpu 8086
[BITS 16]
org 0                       ; TKx86 loads a program at 5000:0000

VRAM    equ 0xB800          ; text screen memory: 2 bytes per cell (char, colour)
TOP     equ 1               ; the 26 x 10 area: top row
LEFT    equ 14              ;                   left column
W       equ 26              ; columns
H       equ 10              ; rows
ATTR    equ 0x0A            ; the display green (the brightest shade)
TICKS   equ 1               ; one frame = 1 timer tick (about 1/18 s)
DELAY   equ 16              ; a new drop waits 0-15 steps above the screen

start:
    mov ax, VRAM
    mov es, ax              ; ES = screen
    cld

    mov si, dac             ; the borrowed colours become darker greens
.pal:
    lodsb                   ; DAC entry (FFh = end)
    cmp al, 0xFF
    je .pdone
    xor bh, bh
    mov bl, al
    lodsb
    mov dh, al              ; red   (0-63)
    lodsb
    mov ch, al              ; green
    lodsb
    mov cl, al              ; blue
    mov ax, 0x1010          ; BIOS: set one DAC entry
    int 0x10
    jmp .pal
.pdone:

    mov di, (TOP * 80 + LEFT) * 2       ; clear the 26 x 10 area
    mov dx, H
.clr:
    push di
    mov cx, W
    mov ax, (ATTR << 8) | ' '
    rep stosw
    pop di
    add di, 160             ; next row (80 cells x 2 bytes)
    dec dx
    jnz .clr

    xor ah, ah              ; the random numbers start from the clock
    int 0x1A
    mov [seed], dx
    mov [last], dx
    xor bx, bx              ; every column: a first drop
.init:
    call drop
    inc bx
    cmp bx, W
    jb .init

main:
    mov ah, 0x01            ; a key? (ZF = 1: none)
    int 0x16
    jz .time
    xor ah, ah              ; take it
    int 0x16
    cmp al, 0x1B            ; Esc?
    je quit
.time:
    xor ah, ah
    int 0x1A                ; DX = timer ticks
    mov ax, dx
    sub ax, [last]
    cmp ax, TICKS
    jb main                 ; not yet time for the next frame
    mov [last], dx
    inc byte [frame]        ; frame number 0-255
    xor bx, bx              ; BX = column 0-25
.col:
    mov al, [frame]
    xor ah, ah
    div byte [speed + bx]   ; AH = frame number mod speed
    or ah, ah
    jnz .next               ; not this column's turn
    call step
.next:
    inc bx
    cmp bx, W
    jb .col
    jmp main

quit:
    int 0x20                ; end (TKx86 puts its colours back)

step:                       ; BX = column: one shade darker, then the head one row down
    mov di, (TOP * 80 + LEFT) * 2
    add di, bx
    add di, bx              ; DI = the top cell of the column
    mov cx, H
.fade:
    cmp byte [es:di], ' '
    je .fnext               ; an empty cell
    mov al, [es:di + 1]     ; its colour: where is it in the shades?
    mov si, shades
.find:
    cmp al, [si]
    je .found
    inc si
    cmp si, shades_end
    jb .find
    jmp .fnext              ; (not one of the shades)
.found:
    inc si                  ; the next shade
    cmp si, shades_end
    jb .dark
    mov word [es:di], (ATTR << 8) | ' '     ; it was the darkest: the letter goes
    jmp .fnext
.dark:
    mov al, [si]
    mov [es:di + 1], al
.fnext:
    add di, 160             ; the cell below
    loop .fade

    inc byte [head + bx]    ; the head one row down
    mov al, [head + bx]
    cmp al, H
    jge drop                ; below the screen: a new drop
    or al, al
    js .r                   ; still above the screen
    add al, TOP             ; DI = ((TOP + head) * 80 + LEFT + column) * 2
    mov ah, 80
    mul ah
    add ax, LEFT
    add ax, bx
    shl ax, 1
    mov di, ax
    call rand               ; a letter at random: 0-35
    mov al, ah
    xor ah, ah
    mov dl, 36
    div dl
    mov al, ah
    xor ah, ah
    mov si, ax
    mov al, [letters + si]
    mov ah, ATTR            ; the brightest green
    mov [es:di], ax
.r:
    ret

drop:                       ; BX = column: start above the screen, a new speed
    call rand
    mov al, ah
    xor ah, ah
    mov dl, DELAY
    div dl                  ; AH = 0-15: steps to wait
    mov al, -1
    sub al, ah
    mov [head + bx], al     ; head = -1 .. -16
    call rand
    mov al, ah
    xor ah, ah
    mov dl, 3
    div dl
    inc ah                  ; AH = 1-3
    mov [speed + bx], ah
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

shades  db 0x0A, 0x02, 0x03, 0x05, 0x06     ; colour numbers, brightest first
shades_end:

dac     db 0x02, 15, 44, 15     ; colour 2 -> DAC 02h   (red, green, blue: 0-63)
        db 0x03, 10, 30, 10     ; colour 3 -> DAC 03h   (0Ah is 21, 63, 21)
        db 0x05,  6, 19,  6     ; colour 5 -> DAC 05h
        db 0x14,  3, 10,  3     ; colour 6 -> DAC 14h
        db 0xFF

letters db "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

seed    dw 0
last    dw 0                ; the timer tick of the last frame
frame   db 0
head    times W db 0        ; per column: the row of the head (minus = above the screen)
speed   times W db 1        ; per column: moves every 1-3 frames
