; =============================================================================
; TKx86 disk image (tkx86.img): boot sector + TKx86 + 100 drawers = 26,112 sectors (13,369,344 bytes)
; Build : nasm -f bin tkx86.asm -o tkx86.bin
;         nasm -f bin tkx86_disk.asm -o tkx86.img     (incbin "tkx86.bin" and the programs)
; Layout: LBA 0 boot sector (+ partition table: one active partition, type 7Fh, LBA 1 - end)
;         LBA 1-511 TKx86 (loaded to 1000:0100)
;         LBA 512 + d*256 .. +255 drawer d (0-99); the last sector of a drawer = its label
; Drawers: (2026-12-02: the new order)
;          Cabinet 0: 00 ReadMe (T), 01 Manual (T), 02-04 Sample P1-P3 (P),
;                     08 Hokusai Wave, 09 RunningHorse (T: pictures for Picture Viewer)
;          Cabinet 1: 10 OXO, 11 P(dot)ng, 12 Dash World, 13 Kungfu, 14 Space Battle,
;                     15 Picture View (P)
;          Cabinet 2: 20 Clock, 21 Calc, 22 Matrix, 23 Block, 24 Pacpac (I)
;          Cabinet 3: 30 Bonball, 31 Dig Down (B). The rest: empty.
; TKx86 Full (2027-1): the same TKx86 ver.1, with all the programs made since then.
;         Build it with -DFULL -i ../additional-programs/ (without -DFULL: ver.1, not changed).
;          Cabinet 0: 00 = tkx86_readme_full.txt (says which Full it is: change it in every new Full)
;          Cabinet 1 (games): 10-14 as in ver.1, 15 SPACWR, 16 THE DUNGEON, 17 PINBALL
;          Cabinet 4 (tools): 40 Picture View (15 in ver.1), 41 BALUS, 42 Drawer2USB
; Needs  : the .bin of every program above in this folder (build.bat makes them first), and the
;          texts as they are: tkx86_readme.txt, tkx86_manual.txt, tkx86t_bonball.txt, tkx86t_digdown.txt,
;          tkx86t_hokusai.txt, tkx86t_horse.txt (pictures as Picture Viewer saves them: "TKPIC ...")
;          (ASCII, CR LF; a T / B drawer is its text, the size = the file size).
; Boot  : BIOS loads LBA 0 to 0000:7C00 (DL = boot drive). It loads TKx86 sector by sector
;         (INT 13h AH=42h, or CHS AH=02h without it), then CS = DS = ES = SS = 1000, SP = FFFE,
;         DL = boot drive, JMP 1000:0100. On a read error: "TKx86: disk read error" and stop.
; =============================================================================
cpu 8086
[BITS 16]
[ORG 0x7C00]

OS_SEG          equ 0x1000
DISK_SECTORS    equ 512 + 100 * 256

boot:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    sti
    cld
    mov [b_drv], dl
    mov ah, 0x41            ; LBA functions?
    mov bx, 0x55AA
    int 0x13
    jc .chs
    cmp bx, 0xAA55
    jne .chs
    test cl, 1
    jz .chs
    inc byte [b_ext]
.chs:
    mov ah, 0x08            ; CHS geometry (for BIOSes without AH=42h)
    mov dl, [b_drv]
    xor di, di
    int 0x13
    jc .ld
    and cx, 0x003F
    jz .ld
    mov [b_spt], cx
    mov dl, dh
    xor dh, dh
    inc dx
    mov [b_heads], dx
.ld:
    mov si, OS_SECTORS
    mov ax, 1               ; LBA 1
    mov bx, OS_SEG + 0x10   ; -> 1000:0100
.l:
    call b_read
    jc b_err
    inc ax
    add bx, 0x20            ; + 512 bytes
    dec si
    jnz .l
    mov dl, [b_drv]
    cli
    mov ax, OS_SEG
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0xFFFE
    sti
    jmp OS_SEG:0x0100

b_read:                     ; AX = LBA, BX = segment -> BX:0000 (3 tries). CF = 1: failed. Keeps AX BX SI
    push ax
    push bx
    push si
    mov di, 3
.t:
    cmp byte [b_ext], 0
    je .c
    mov [b_dlba], ax
    mov [b_dseg], bx
    push ax
    mov si, b_dap
    mov dl, [b_drv]
    mov ah, 0x42
    int 0x13
    pop ax
    jnc .ok
    jmp .a
.c:
    push ax
    push bx
    xor dx, dx
    div word [b_spt]
    inc dx
    mov cl, dl              ; sector
    xor dx, dx
    div word [b_heads]      ; AX = cylinder, DX = head
    mov ch, al
    ror ah, 1
    ror ah, 1
    and ah, 0xC0
    or cl, ah
    mov dh, dl
    mov dl, [b_drv]
    pop es                  ; ES = the segment
    push es
    xor bx, bx
    mov ax, 0x0201
    int 0x13
    pop bx
    pop ax
    jnc .ok
.a:
    dec di
    jz .f
    push ax
    xor ah, ah
    mov dl, [b_drv]
    int 0x13                ; reset, try again
    pop ax
    jmp .t
.f:
    stc
    jmp .o
.ok:
    clc
.o:
    pop si
    pop bx
    pop ax
    ret

b_err:
    mov si, b_msg
.p:
    lodsb
    or al, al
    jz .h
    mov ah, 0x0E
    mov bx, 0x0007
    int 0x10
    jmp .p
.h:
    sti
    jmp .h                  ; stop (Ctrl+Alt+Del restarts)

b_drv           db 0
b_ext           db 0
b_spt           dw 63
b_heads         dw 16
b_dap           db 16, 0
                dw 1
                dw 0
b_dseg          dw 0
b_dlba          dw 0, 0, 0, 0
b_msg           db "TKx86: disk read error", 0

    times 446 - ($ - $$) db 0
    ; partition table: one entry, active, type 7Fh (reserved for individual use), LBA 1 to the end
    db 0x80, 0x00, 0x02, 0x00       ; active, CHS start (cyl 0, head 0, sector 2)
    db 0x7F                         ; type
    db 0xFE, 0xFF, 0xFF             ; CHS end: beyond CHS
    dd 1
    dd DISK_SECTORS - 1
    times 510 - ($ - $$) db 0
    dw 0xAA55

; ---- LBA 1-511: TKx86
os_start:
    incbin "tkx86.bin"
os_end:
OS_SECTORS      equ (os_end - os_start + 511) / 512
    times 512 * 512 - ($ - $$) db 0     ; (an error here: TKx86 is larger than 511 sectors)

; ---- LBA 512 -: drawers. Label: name 12 | kind 1 (1=P 2=T 3=I 4=B) | size 4 | note 120 | 0 x 375
; The note is 4 lines of 30 characters (the table shows it so).

%define I_NOTE1 "Internal Program (I). It runs"     ; the same first, second and last lines in every I
%define I_NOTE2 "inside the TKx86 Display."
%define I_NOTE4 "* See Manual 11 for details."      ; the Manual number: change it here only

%macro DRAWER_AT 1          ; drawer number: the empty space up to the start of that drawer
    times (512 + (%1) * 256) * 512 - ($ - $$) db 0      ; (an error here: the drawer before is too large)
%endmacro

%macro DRAWER_END 1         ; the label that starts the body: the rest of the 255 body sectors = 00
    times 255 * 512 - ($ - %1) db 0                     ; (an error here: the body is too large)
%endmacro

%macro DRAWER_LABEL 7       ; name, kind, size in bytes, note line 1-4 (30 characters at most each)
%%n:    db %1
        times 12 - ($ - %%n) db ' '
        db %2
        dd %3
%%a:    db %4
        times 30 - ($ - %%a) db ' '                     ; (an error here: a note line is too long)
%%b:    db %5
        times 30 - ($ - %%b) db ' '
%%c:    db %6
        times 30 - ($ - %%c) db ' '
%%d:    db %7
        times 30 - ($ - %%d) db ' '
        times 375 db 0
%endmacro

%define PSIZE(s, e) (((e) - (s) + 7) / 8 * 8)   ; P / I: the size in 8-byte rows

; ---------------------------------------------------------------- Cabinet 0: about TKx86, samples

    DRAWER_AT 0             ; ReadMe (T)
d00:
%ifdef FULL
        incbin "tkx86_readme_full.txt"
%else
        incbin "tkx86_readme.txt"
%endif
d00e:
    DRAWER_END d00
    DRAWER_LABEL "ReadMe", 2, d00e - d00, "About TKx86: what it is, how", "it was made, and where to find", "more.", " "

    DRAWER_AT 1             ; Manual (T)
d01:    incbin "tkx86_manual.txt"
d01e:
    DRAWER_END d01
    DRAWER_LABEL "Manual", 2, d01e - d01, "What the screen does not tell", "you: units, Data types, USB,", "DOS, BASIC and hidden keys.", " "

    DRAWER_AT 2             ; Sample P1 (P): Hello World
d02:    incbin "sp1.bin"
d02e:
    DRAWER_END d02
    DRAWER_LABEL "Sample P1", 1, PSIZE(d02, d02e), "Simple code that shows", '"Hello World". It also shows', "how to come back to TKx86.", " "

    DRAWER_AT 3             ; Sample P2 (P): a moving dot
d03:    incbin "sp2.bin"
d03e:
    DRAWER_END d03
    DRAWER_LABEL "Sample P2", 1, PSIZE(d03, d03e), "Simple code: a yellow dot", "moves from left to right in", "a wave. It shows how to move", "a char."

    DRAWER_AT 4             ; Sample P3 (P): Tower of Hanoi
d04:    incbin "sp3.bin"
d04e:
    DRAWER_END d04
    DRAWER_LABEL "Sample P3", 1, PSIZE(d04, d04e), "Simple code that shows the", "Tower of Hanoi. It also shows", "how to read keys.", " "

    DRAWER_AT 8             ; Hokusai Wave (T): a picture for Picture Viewer (drawer 15), Size L, Soft
d08:    incbin "tkx86t_hokusai.txt"
d08e:
    DRAWER_END d08
    DRAWER_LABEL "Hokusai Wave", 2, d08e - d08, "Data for Picture Viewer (PV).", "Run PV, then choose this Data.", "The Great Wave off Kanagawa", "Hokusai, c.1831"

    DRAWER_AT 9             ; RunningHorse (T): a moving picture (11 frames) for Picture Viewer
d09:    incbin "tkx86t_horse.txt"
d09e:
    DRAWER_END d09
    DRAWER_LABEL "RunningHorse", 2, d09e - d09, "Data for Picture Viewer (PV).", "Run PV, then choose this Data.", "The Horse in Motion", "Muybridge, 1878 (11 frames)"

; ---------------------------------------------------------------- Cabinet 1: External programs (P)

    DRAWER_AT 10            ; OXO (P)
d10:    incbin "oxo.bin"
d10e:
    DRAWER_END d10
    DRAWER_LABEL "OXO", 1, PSIZE(d10, d10e), "Noughts and crosses. Based on", "OXO (1952, EDSAC), one of the", "first computer games.", "The computer never loses."

    DRAWER_AT 11            ; P(dot)ng (P): the dot is char 07h
d11:    incbin "pong.bin"
d11e:
    DRAWER_END d11
    DRAWER_LABEL {"P", 7, "ng"}, 1, PSIZE(d11, d11e), "The 1972 game Pong in text", "mode. Own 2x2 block chars make", "160 x 50 dots, and the ball", "moves by half a char."

    DRAWER_AT 12            ; Dash World (P)
d12:    incbin "dash.bin"
d12e:
    DRAWER_END d12
    DRAWER_LABEL "Dash World", 1, PSIZE(d12, d12e), "The course is one long string", "cut 40 chars at a time, and a", "table gives the jump height.", " "

    DRAWER_AT 13            ; Kungfu (P)
d13:    incbin "kungfu.bin"
d13e:
    DRAWER_END d13
    DRAWER_LABEL "Kungfu", 1, PSIZE(d13, d13e), "A fighting game in 40-column", "mode. It shows how a program", "can use its own timer and", "keyboard, and play sounds."

    DRAWER_AT 14            ; Space Battle (P)
d14:    incbin "spacebattle.bin"
d14e:
    DRAWER_END d14
    DRAWER_LABEL "Space Battle", 1, PSIZE(d14, d14e), "A shooting game in the style", "of 1980s home computers. It", "redraws 19 chars of the font", "to make the shapes."

%ifndef FULL
    DRAWER_AT 15            ; Picture View (P): Picture Viewer ver.1 (pv folder, CPU 386 or later)
d15:    incbin "pv.bin"
d15e:
    DRAWER_END d15
    DRAWER_LABEL "Picture View", 1, PSIZE(d15, d15e), "Picture Viewer (PV): shows a", "BMP, JPG or GIF (moving too)", "from USB and saves it.", "Samples: Cabinet 0, 08 / 09."
%else
    DRAWER_AT 15            ; SPACWR (P)
d15:    incbin "spacwr/bin/tkx86p.bin"
d15e:
    DRAWER_END d15
    DRAWER_LABEL "SPACWR", 1, PSIZE(d15, d15e), "A space war game of 1971,", "played by typing numbers.", "The screen is a teletype: the", "lines are printed one by one."

    DRAWER_AT 16            ; THE DUNGEON (P)
d16:    incbin "the-dungeon/bin/tkx86p.bin"
d16e:
    DRAWER_END d16
    DRAWER_LABEL "THE DUNGEON", 1, PSIZE(d16, d16e), "A dungeon game in the spirit", "of pedit5 (1975), one of the", "first computer RPGs. Draw your", "map on the graph paper."

    DRAWER_AT 17            ; PINBALL (P)
d17:    incbin "pinball/bin/tkx86p.bin"
d17e:
    DRAWER_END d17
    DRAWER_LABEL "PINBALL", 1, PSIZE(d17, d17e), "A pinball table made only of", "green characters. Inspired by", "a game for the Commodore PET", "(1980)."
%endif

; ---------------------------------------------------------------- Cabinet 2: Internal programs (I)

    DRAWER_AT 20            ; Clock (I)
d20:    incbin "clock.bin"
d20e:
    DRAWER_END d20
    DRAWER_LABEL "Clock", 3, PSIZE(d20, d20e), I_NOTE1, I_NOTE2, "A mm:ss clock of line chars.", I_NOTE4

    DRAWER_AT 21            ; Calc (I)
d21:    incbin "calc.bin"
d21e:
    DRAWER_END d21
    DRAWER_LABEL "Calc", 3, PSIZE(d21, d21e), I_NOTE1, I_NOTE2, "A simple calculator.", I_NOTE4

    DRAWER_AT 22            ; Matrix (I)
d22:    incbin "matrix.bin"
d22e:
    DRAWER_END d22
    DRAWER_LABEL "Matrix", 3, PSIZE(d22, d22e), I_NOTE1, I_NOTE2, "Green letters fall like rain.", I_NOTE4

    DRAWER_AT 23            ; Block (I)
d23:    incbin "block.bin"
d23e:
    DRAWER_END d23
    DRAWER_LABEL "Block", 3, PSIZE(d23, d23e), I_NOTE1, I_NOTE2, "A block breaking game.", I_NOTE4

    DRAWER_AT 24            ; Pacpac (I)
d24:    incbin "pacpac.bin"
d24e:
    DRAWER_END d24
    DRAWER_LABEL "Pacpac", 3, PSIZE(d24, d24e), I_NOTE1, I_NOTE2, "A maze game.", I_NOTE4

; ---------------------------------------------------------------- Cabinet 3: BASIC programs (B)

    DRAWER_AT 30            ; Bonball (B): the text as it is (F4 in Tx Mode, then cload in BASIC)
d30:    incbin "tkx86t_bonball.txt"
d30e:
    DRAWER_END d30
    DRAWER_LABEL "Bonball", 4, d30e - d30, "A BASIC game. Put / or \ in", "front of the ball to turn it.", "It shows get, locate, wait", "and scr in a game loop."

    DRAWER_AT 31            ; Dig Down (B)
d31:    incbin "tkx86t_digdown.txt"
d31e:
    DRAWER_END d31
    DRAWER_LABEL "Dig Down", 4, d31e - d31, "A BASIC game. It shows how to", "scroll with print, and goto", "used in place of gosub.", " "

%ifdef FULL
; ---------------------------------------------------------------- Cabinet 4: tools (P), only in Full

    DRAWER_AT 40            ; Picture View (P): the same as drawer 15 in ver.1
d40:    incbin "pv.bin"
d40e:
    DRAWER_END d40
    DRAWER_LABEL "Picture View", 1, PSIZE(d40, d40e), "Picture Viewer (PV): shows a", "BMP, JPG or GIF (moving too)", "from USB and saves it.", "Samples: Cabinet 0, 08 / 09."

    DRAWER_AT 41            ; BALUS (P): it writes to the disk only when you save
d41:    incbin "balus/bin/tkx86p.bin"
d41e:
    DRAWER_END d41
    DRAWER_LABEL "BALUS", 1, PSIZE(d41, d41e), "Look at the code of any", "program, even TKx86, and", "change it. * If you save TKx86", "[F9], TKx86 may not start."

    DRAWER_AT 42            ; Drawer to USB (P): the name has 12 characters at most
d42:    incbin "drawer-to-usb/bin/tkx86p.bin"
d42e:
    DRAWER_END d42
    DRAWER_LABEL "Drawer2USB", 1, PSIZE(d42, d42e), "Drawer to USB: writes a drawer", "to tkx86d.txt on a USB memory.", "* Use a USB memory with no", "files you need to keep."
%endif

    times DISK_SECTORS * 512 - ($ - $$) db 0    ; the drawers after: empty
