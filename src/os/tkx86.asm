; =============================================================================
; TKx86 (80x25 text mode 03h, VRAM = B800:0000). Loaded by the boot sector to 1000:0100, DL = boot drive.
; Build : nasm -f bin tkx86.asm -o tkx86.bin, then nasm -f bin tkx86_disk.asm -o tkx86.img (build.bat)
;         CPU 8086 only. CS = DS = ES = SS = 1000 at start.
; Fonts : BIOS INT 10h AX=1100h loads chars 0xD0-0xD3 (LED parts) and the thick frame (BA BB BC C8 C9 CD).
;         C0h-DFh: VGA copies the 8th dot into the 9th, so the 2 LED halves and the thick lines join.
; Screen: run-length pairs (count, char). Attribute by rule at draw time:
;         chars 0xD0-0xD1 = light red (LED on), 0xD2-0xD3 = dark red (LED off), else white on black.
; Boot  : 0s screen -> 1s power lamp -> 2s lamp test (all on 0.7s) -> off
;         -> 1s later "TKx86 ver.1" + "[F10] for DOS mode" -> 0.5s "Loading System" -> 0.1s
;         -> 6 dots in 3.2s, uneven -> 0.8s -> the cabinet gets focus (keys meanwhile are thrown away)
;         s32: Set PunchCard faster (0.5 s + 0.5 s), USB: straight to Name, "Program from USB",
;         Ctrl+R (hidden) = Run the selected P / I drawer at once (unit main loop / reader).
;         s40: the file name is tkx86.asm (was tkx86_sNN.asm), for GitHub. The OS itself as s39
;         (the disk gets Picture Viewer in drawer 15 and 2 pictures in 08 / 09: tkx86_disk.asm).
;         s39: Tx Mode wraps at 33 (was 32): 1 cell of room on the left and on the right, as Hx Mode.
;         s38: BASIC: locate, print ... ; (no new line), get, "x" (a char code), wait (0.1 s), cls (was clear),
;         scr(x, y); while a program runs the F-key bar goes (10 rows). Tx Mode: "Line: 3     Col: 1".
;         DOS chtype: the cabinet list changes at once.
;         USB: tkx86t.txt too (taken in as a Text, T). 2 or 3 files found: chosen by number (1 / 2 / 3).
;         s37: Tx Mode wraps at 32 (s39: 33) (Line / Col on the display, Home / End / Ctrl+Home / Ctrl+End / PgUp / PgDn),
;         "Not saved yet" stays (F1 / F3 / ESC / Enter), ESC on the cabinet = "Safe to switch off PC",
;         ESC on the table does nothing (Tab), chtype also T <-> B, Ctrl+B (hidden) = straight to BASIC,
;         the DOS display frame stays thin and white, an empty drawer: number and sectors only, F3 asks
;         on it too, a new Data starts with 00, "Data" everywhere, the memory line of the panel joined.
;         s36: Data kind B (4 = BASIC text, Tx Mode, max 16,384 bytes), BASIC cload / csave with the
;         CardReader, BASIC up to 500 lines ("Out of memory"), no full stops at the end of messages.
;         s35: USB: tkx86p.txt and tkx86p.bin (both there: T / B is asked; .bin is always BIN).
;         s34: the focus frame is yellow; F keys: Hx F1 = Go to Cabinet / F3 = Set PunchCard, CardReader
;         F4 = Start Loading / F5 = Run; the "pi-po" (as GIVERS) with the power lamp (PC speaker).
;         s33: keys after a program (unit reader): Ctrl+R waits until Ctrl is released; back from a
;         program, the PIC, the 8042, the speaker and the BIOS key state are cleaned up.
; Units : startup / cabinet / display / panel / usb / reader / main loop / table / text / card / led / dos / basic / frame / disk. Edit only the unit you are asked to.
; =============================================================================
cpu 8086
[BITS 16]
[ORG 0x0100]

VRAM_SEG        equ 0xB800
ATTR_DEFAULT    equ 0x0F    ; white on black
ATTR_LED        equ 0x0C    ; light red on black (LED on, chars 0xD0-0xD1)
ATTR_LOFF       equ 0x04    ; dark red on black (LED off, chars 0xD2-0xD3)
ATTR_GRAY       equ 0x07    ; light gray (the memory lines of the panel)
CH_LON          equ 0xD0    ; LED on: 0xD0 0xD1 / off: 0xD2 0xD3
CH_LOFF         equ 0xD2
MSG_TICKS       equ 27      ; a message stays about 1.5 s
ATTR_CRT        equ 0x0A    ; light green on black (display text)
ATTR_PWR        equ 0x0A    ; light green on black (power lamp)
CH_PWR          equ 0xFE    ; small square
TICKS_1S        equ 18      ; BIOS timer ticks, about 18.2 per second
; s34: the boot sound with the power lamp, "pi-po" as GIVERS (PC speaker; some PCs do not sound it)
PIPO_HZ1        equ 455     ; the first sound (low)
PIPO_T1         equ 4       ;   ticks (about 0.22 s)
PIPO_HZ2        equ 840     ; the second sound (high)
PIPO_T2         equ 2       ;   ticks (about 0.11 s)

; cell offset in VRAM = (row*80 + col)*2
LAMP_OFS        equ (1*80 + 76)*2   ; 2 spaces right of "[ TKx86 ]"
BOOT_LOAD       equ (5*80 + 15)*2   ; display row 4: "Loading System "
BOOT_DOTS       equ (5*80 + 30)*2   ; display: the dots after "Loading System "

; ===== UNIT: startup =====
start:
    mov [dk_drv], dl        ; the boot drive = the TKx86 disk
    mov [usb_self], dl      ; (the USB search never looks at it)
    call bss_clear
    call disk_init
    call scr_init                       ; mode, fonts, colours, the screen (also after a program, rd_ret)

    ; --- startup sequence ---
    mov bx, TICKS_1S
    call wait_ticks                     ; 1 s
    mov word [es:LAMP_OFS], (ATTR_PWR << 8) | CH_PWR
    call boot_pipo                      ; s34: "pi-po" (PIPO_T1 + PIPO_T2 ticks)
    mov bx, TICKS_1S - PIPO_T1 - PIPO_T2
    call wait_ticks                     ; 2 s : lamp test
    call leds_flip
    mov bx, 13
    call wait_ticks                     ; on 0.7 s
    call leds_flip                      ; all LEDs off
    mov bx, TICKS_1S
    call wait_ticks                     ; 1 s
    mov si, boot_text                   ; "TKx86 ver.1" and "[F10] for DOS mode"
    call disp_show
    mov bx, 9
    call wait_ticks                     ; 0.5 s
    mov di, BOOT_LOAD                   ; "Loading System "
    mov si, s_bload
    mov ah, ATTR_CRT
    call put_text_a
    mov bx, 2
    call wait_ticks                     ; 0.1 s
    mov di, BOOT_DOTS                   ; 6 dots, uneven (3.2 s in all)
    mov si, boot_dt
    mov cx, 6
.dot:
    lodsb
    xor ah, ah
    mov bx, ax
    call wait_ticks
    mov word [es:di], (ATTR_CRT << 8) | '.'
    add di, 2
    loop .dot
    mov bx, 15
    call wait_ticks                     ; 0.8 s
    call rd_flush                       ; keys pressed during the boot are thrown away
    call cab_open                       ; cabinet gets focus
    call led_install                    ; LEDs follow the timer from now on

    jmp main_loop

scr_init:                   ; the whole TKx86 screen from scratch (lamp off, LEDs off). ES = VRAM at the end
                            ; (s31: was inline in start; rd_ret uses it too after a program)
    mov ax, 0x0003          ; mode 03h (80x25 text)
    int 0x10
    mov ax, 0x1003          ; blink off (bright background)
    xor bx, bx
    int 0x10
    mov ah, 0x01            ; hide cursor
    mov cx, 0x2607
    int 0x10

    ; load own chars (16 bytes each): LED 0xD0-0xD3, thick frame 0xBA-0xBC, 0xC8-0xC9, 0xCD
    mov ax, cs
    mov es, ax
    mov si, font_tbl
.fl:
    lodsw                   ; AL = first char, AH = count (0 = end)
    or ah, ah
    jz .fd
    mov dl, al
    xor dh, dh
    mov cl, ah
    xor ch, ch
    lodsw
    mov bp, ax              ; glyph data
    push si
    mov bx, 0x1000          ; 16 bytes per char, block 0
    mov ax, 0x1100
    int 0x10
    pop si
    jmp .fl
.fd:
    mov si, pal_tkx         ; light blue a bit lighter, LED red calmer
    call pal_load

    ; draw screen: expand (count, char) pairs into VRAM
    mov ax, VRAM_SEG
    mov es, ax
    xor di, di
    mov si, init_screen_data
    cld
.run:
    lodsb                   ; count (0 = end)
    test al, al
    jz .done
    mov cl, al
    xor ch, ch
    lodsb                   ; char
    mov ah, ATTR_DEFAULT
    cmp al, CH_LON
    jb .put
    cmp al, CH_LOFF + 1
    ja .put
    mov ah, ATTR_LED
    cmp al, CH_LOFF
    jb .put
    mov ah, ATTR_LOFF
.put:
    rep stosw
    jmp .run
.done:

    mov di, (1 * 80 + 1) * 2 + 1        ; the reader is dark gray (off)
    mov cx, 10
.g:
    mov byte [es:di], RD_OFF
    add di, 2
    loop .g
    mov di, (1 * 80 + 65) * 2 + 1       ; "[ TKx86 ]": black on white (name plate)
    mov cx, 9
.pl:
    mov byte [es:di], 0xF0
    add di, 2
    loop .pl
    mov di, (3 * 80 + 44) * 2 + 1       ; the memory lines of the panel: light gray
    call .gray
    mov di, (4 * 80 + 62) * 2 + 1
    call .gray
    mov byte [es:(14 * 80 + 49) * 2 + 1], ATTR_EDIT    ; s34: the arrows of the table: always yellow
    mov byte [es:(22 * 80 + 49) * 2 + 1], ATTR_EDIT
    ret
.gray:
    mov cx, 16
.gl:
    mov byte [es:di], ATTR_GRAY
    add di, 2
    loop .gl
    ret

boot_pipo:                  ; s34: PIPO_HZ1 for PIPO_T1 ticks, then PIPO_HZ2 for PIPO_T2 ticks, no gap
    mov ax, 1193182 / PIPO_HZ1
    call .tone
    in al, 0x61             ; speaker on (timer 2 gate + data)
    or al, 0x03
    out 0x61, al
    mov bx, PIPO_T1
    call wait_ticks
    mov ax, 1193182 / PIPO_HZ2
    call .tone
    mov bx, PIPO_T2
    call wait_ticks
    in al, 0x61             ; speaker off
    and al, 0xFC
    out 0x61, al
    ret
.tone:                      ; AX = divisor -> timer 2 (square wave)
    push ax
    mov al, 0xB6
    out 0x43, al
    pop ax
    out 0x42, al
    mov al, ah
    out 0x42, al
    ret

; wait BX BIOS timer ticks (INT 1Ah AH=0). Keeps all registers.
wait_ticks:
    push ax
    push cx
    push dx
    push si
    xor ah, ah
    int 0x1A
    mov si, dx              ; start (low word)
.w:
    xor ah, ah
    int 0x1A
    sub dx, si
    cmp dx, bx
    jb .w
    pop si
    pop dx
    pop cx
    pop ax
    ret

; flip every LED cell on screen: chars 0xD0-0xD3, bit1 toggles on/off
; (0xD0,0xD1 = on / 0xD2,0xD3 = off). ES = VRAM_SEG.
leds_flip:
    push ax
    push cx
    push di
    xor di, di
    mov cx, 2000
.l:
    mov al, [es:di]
    cmp al, CH_LON
    jb .n
    cmp al, CH_LOFF + 1
    ja .n
    xor al, 0x02
    mov ah, ATTR_LED
    cmp al, CH_LOFF
    jb .f
    mov ah, ATTR_LOFF
.f:
    mov [es:di], ax
.n:
    add di, 2
    loop .l
    pop di
    pop cx
    pop ax
    ret

boot_dt         db 5, 12, 8, 16, 5, 12      ; ticks before each dot (58 ticks = 3.2 s)

boot_text:                  ; row 4 gets "Loading System " later
    db 0
    db "TKx86 ver.1", 0
    db 0, 0, 0, 0, 0, 0, 0
    db "[F10] for DOS mode", 0
    db 0xFF
s_bload         db "Loading System ", 0

; ===== UNIT: cabinet (ここだけ変更可) =====
; Cabinet window: frame rows 12-24, cols 51-79. Row 13 blank, rows 14-23 = drawers.
; s37: ESC = "Safe to switch off PC" on the display (ESC again or any key: the guide). F1 on an empty
;   drawer: "No Data inside"; F3 asks Y/N on any drawer. The preview of an empty drawer: number + sectors.
; Row text (25 chars from col 53):  "> 00  P Hello World    1"
;   marker(2) drawer(2) sp(2) kind(1) sp(1) name(12) sp(2) size KB(3)
CAB_TITLE_OFS   equ (12 * 80 + 68) * 2      ; the digit in "Cabinet No. 0"
CAB_LIST_ROW    equ 14
CAB_LIST_COL    equ 53

cab_no          db 0        ; cabinet number 0-9  (drawer = cab_no*10 + row)
cab_sel         db 0        ; selected row 0-9

cab_msg         db 0        ; 1 = a temporary message is on the display (2 = it goes by itself, 3 = power)
cab_mtick       dw 0        ; timer tick when the timed message came
cab_conf        db 0        ; 1 = the delete question is on the display (only Y / N / ESC work)

cab_open:                   ; focus: thick frame, drawer list (+ table preview), guide, F-key legend
    mov byte [es:CAB_TITLE_OFS + 1], ATTR_EDIT  ; the cabinet number is yellow
    call cab_thick
    call cab_draw_list
    mov byte [cab_msg], 0
    jmp cab_guide

cab_key:                    ; AH = scan code. Arrows: cabinet / drawer, Enter: open, F1 / F3
    cmp byte [cab_conf], 0
    jne cab_confkey
    cmp byte [cab_msg], 0   ; a temporary message is on the display: the next key brings the guide back
    je .k
    mov byte [cab_msg], 0
    push ax
    mov si, guide_text
    call disp_show
    pop ax
.k:
    cmp ah, 0x4D            ; right
    je .right
    cmp ah, 0x4B            ; left
    je .left
    cmp ah, 0x50            ; down
    je .down
    cmp ah, 0x48            ; up
    je .up
    cmp ah, 0x1C            ; Enter
    je .enter
    cmp ah, 0x0F            ; Tab / Shift+Tab: to the table (a drawer with Data only)
    je .tab
    cmp ah, 0x3B            ; F1  Edit Data Info of this Drawer
    je .fkey
    cmp ah, 0x3D            ; F3  Delete Data of this Drawer
    je .fkey
    ret
.fkey:                      ; s37: F3 asks even on an empty drawer; F1 needs a drawer that holds data
    cmp ah, 0x3D
    jne .f1k
    jmp cab_delask
.f1k:
    mov cl, ah
    mov bl, [cab_sel]
    call cab_label_read
    cmp byte [sector_buf + 12], 1
    je .has
    cmp byte [sector_buf + 12], 2
    je .has
    cmp byte [sector_buf + 12], 3
    je .has
    cmp byte [sector_buf + 12], 4   ; s36: B
    je .has
    mov si, msg_nodata      ; F1 on an empty drawer (the next key brings the guide back)
    jmp .say
.has:
    jmp pn_eopen            ; F1: the Data Info panel
.say:
    call disp_show
    mov byte [cab_msg], 1
    ret
.right:
    cmp byte [cab_no], 9
    jae .ret
    inc byte [cab_no]
    jmp cab_refresh
.left:
    cmp byte [cab_no], 0
    je .ret
    dec byte [cab_no]
    jmp cab_refresh
.down:
    cmp byte [cab_sel], 9
    jae .ret
    inc byte [cab_sel]
    jmp cab_draw_list
.up:
    cmp byte [cab_sel], 0
    je .ret
    dec byte [cab_sel]
    jmp cab_draw_list
.tab:
    mov bl, [cab_sel]
    call cab_label_read
    mov al, [sector_buf + 12]
    cmp al, 1
    je .go
    cmp al, 2
    je .go
    cmp al, 3
    je .go
    cmp al, 4               ; s36: B
    je .go
    ret
.enter:                     ; only a drawer that holds data (kind 1/2/3) can be opened
    mov bl, [cab_sel]
    call cab_label_read
    mov al, [sector_buf + 12]
    cmp al, 1
    je .go
    cmp al, 2
    je .go
    cmp al, 3
    je .go
    cmp al, 4               ; s36: B
    je .go
    jmp pn_open             ; empty drawer: the new-Data panel
.go:
    call cab_thin
    call tbl_thick
    call disp_clear         ; the table scene has its own (later) messages and keys
    call leg_clear
    mov byte [focus], 1     ; the table gets focus
    call tbl_open
.ret:
    ret

cab_delask:                 ; F3 on a drawer with Data: the DOS-style question
    mov byte [cab_conf], 1
    mov al, [cab_no]
    add al, '0'
    mov [del_num], al
    mov al, [cab_sel]
    add al, '0'
    mov [del_num + 1], al
    call leg_clear          ; no F-key legend: Y / N answer
    mov al, [cab_sel]       ; the drawer row (after the marker) turns red
    xor ah, ah
    add ax, CAB_LIST_ROW
    mov cl, 80
    mul cl
    add ax, CAB_LIST_COL + 2
    shl ax, 1
    inc ax
    mov di, ax
    mov cx, 23
.red:
    mov byte [es:di], ATTR_LED
    add di, 2
    loop .red
    mov si, del_text
    jmp disp_show

cab_confkey:                ; AL = ASCII, AH = scan code
    cmp al, 'Y'
    je .y
    cmp al, 'y'
    je .y
    cmp al, 'N'
    je .n
    cmp al, 'n'
    je .n
    cmp al, 0x1B            ; ESC = No
    jne .ret
.n:
    mov byte [cab_conf], 0
    call cab_draw_list      ; the red row back to white
    jmp cab_guide
.y:                         ; the label sector = 00 (kind 0 = empty drawer; the data sectors stay, unused)
    mov byte [cab_conf], 0
    push es
    push ds
    pop es
    mov di, sector_buf
    xor ax, ax
    mov cx, 256
    cld
    rep stosw
    pop es
    call lbl_write
    mov si, msg_deleted
    jnc .dm
    mov si, msg_werr
.dm:
    push si
    call cab_draw_list      ; the list and the preview show an empty drawer
    call cab_guide
    pop si
    call disp_show
    mov byte [cab_msg], 2   ; goes by itself after MSG_TICKS (cab_idle)
    xor ah, ah
    int 0x1A
    mov [cab_mtick], dx
.ret:
    ret

cab_esc:                    ; s37: Esc on the cabinet: "Safe to switch off PC" / Esc again: the guide
    cmp byte [cab_msg], 3
    je .back
    mov byte [cab_msg], 3
    mov si, msg_power
    jmp disp_show
.back:
    mov byte [cab_msg], 0
    mov si, guide_text
    jmp disp_show

cab_idle:                   ; main loop, nothing pressed: a timed message goes, the guide comes back
    cmp byte [cab_msg], 2
    jne .r
    xor ah, ah
    int 0x1A
    mov ax, dx
    sub ax, [cab_mtick]
    cmp ax, MSG_TICKS
    jb .r
    mov byte [cab_msg], 0
    mov si, guide_text
    jmp disp_show
.r:
    ret

cab_refresh:                ; new cabinet number: title digit + list
    mov al, [cab_no]
    add al, '0'
    mov ah, ATTR_EDIT       ; yellow
    mov [es:CAB_TITLE_OFS], ax
    jmp cab_draw_list

cab_label_read:             ; in: BL = row 0-9. out: sector_buf = label of that drawer
    mov al, [cab_no]        ; drawer d = cab_no*10 + row
    mov dl, 10
    mul dl
    add al, bl              ; AL = d (0-99)
    add al, 2               ; LBA = 512 + d*256 + 255 = (d+2)*256 + 255
    mov ah, al
    mov al, 0xFF
    jmp disk_read

cab_draw_list:              ; the 10 drawer rows, then the preview in the table area
    call cab_list_rows
    jmp cab_preview

cab_list_rows:              ; draw 10 drawer rows of cabinet cab_no. ES = VRAM
    xor bl, bl              ; BL = row 0-9
.next:
    call cab_label_read     ; label -> sector_buf

    mov al, bl              ; DI = ((CAB_LIST_ROW + row)*80 + CAB_LIST_COL)*2
    xor ah, ah
    add ax, CAB_LIST_ROW
    mov cl, 80
    mul cl
    add ax, CAB_LIST_COL
    shl ax, 1
    mov di, ax
    mov dx, di
    mov ax, (ATTR_DEFAULT << 8) | ' '
    mov cx, 25
    cld
    rep stosw               ; clear the 25 cells
    mov di, dx
    mov ah, ATTR_DEFAULT
    mov al, ' '
    cmp bl, [cab_sel]
    jne .nomark
    mov al, '>'
    mov ah, ATTR_LEG        ; the marker is blue (= where the user operates)
.nomark:
    stosw                   ; marker
    mov ah, ATTR_DEFAULT
    mov al, ' '
    stosw
    mov al, [cab_no]
    add al, '0'
    stosw                   ; drawer number, tens
    mov al, bl
    add al, '0'
    stosw                   ; drawer number, ones

    mov al, [sector_buf + 12]       ; kind: 1=P, 2=T, 3=I, 4=B, other = empty drawer
    mov dl, 'P'
    cmp al, 1
    je .kind
    mov dl, 'I'
    cmp al, 3
    je .kind
    mov dl, 'B'             ; s36
    cmp al, 4
    je .kind
    mov dl, 'T'
    cmp al, 2
    jne .skip
.kind:
    mov al, ' '
    stosw
    stosw
    mov al, dl
    stosw                   ; P / T
    mov al, ' '
    stosw
    mov si, sector_buf      ; name (12 bytes)
    mov cx, 12
.nm:
    lodsb
    stosw
    loop .nm
    mov al, ' '
    stosw
    stosw
    mov ax, [sector_buf + 13]       ; size (4 bytes) -> KB, rounded up
    mov dx, [sector_buf + 15]
    add ax, 1023
    adc dx, 0
    mov cl, 10
    shr ax, cl
    mov cl, 6
    shl dx, cl
    or ax, dx
    call put_dec3
.skip:
    cmp bl, [cab_sel]       ; the selected row (after the marker): yellow
    jne .ns
    mov al, bl
    xor ah, ah
    add ax, CAB_LIST_ROW
    mov cl, 80
    mul cl
    add ax, CAB_LIST_COL + 2
    shl ax, 1
    inc ax
    mov di, ax
    mov cx, 23
.y:
    mov byte [es:di], ATTR_EDIT
    add di, 2
    loop .y
.ns:
    inc bl
    cmp bl, 10
    jb .next
    ret

put_dec3:                   ; AX = 0-999 -> 3 cells at ES:DI, right-aligned
    push bx
    push cx
    push dx
    mov cl, 100
    div cl                  ; AL = hundreds, AH = rest
    mov dl, al
    mov al, ah
    xor ah, ah
    mov cl, 10
    div cl                  ; AL = tens, AH = ones
    mov bl, al
    mov bh, ah
    mov ah, ATTR_DEFAULT
    xor ch, ch              ; CH = 1 after the first non-zero digit
    mov al, dl
    call .dig
    mov al, bl
    call .dig
    mov al, bh
    mov ch, 1
    call .dig
    pop dx
    pop cx
    pop bx
    ret
.dig:
    or al, al
    jnz .nz
    test ch, ch
    jnz .nz
    mov al, ' '
    stosw
    ret
.nz:
    add al, '0'
    mov ch, 1
    stosw
    ret

cab_guide:                  ; display: the guide. F-key legend: F1 / F3 (blue, col 44, rows 8 and 10)
    mov si, guide_text
    call disp_show
    call leg_clear          ; a longer legend of the panel may still be there
    mov di, (8 * 80 + 44) * 2
    mov si, leg_f1
    call leg_put
    mov di, (10 * 80 + 44) * 2
    mov si, leg_f3
    jmp leg_put

cab_preview:                ; table area (nothing is open): the selected drawer. ES = VRAM
    cld                     ; rows 14-22, text from col 15 (33 cells wide)
    mov si, msg_tbl_info
    call tbl_clear          ; blank title, the table area and the card
    mov bl, [cab_sel]
    call cab_label_read     ; sector_buf = label of the selected drawer
    mov di, (14 * 80 + 15) * 2
    mov si, s_drawer
    call put_text
    mov al, [cab_no]        ; drawer number = cab_no * 10 + row
    add al, '0'
    stosw
    mov al, [cab_sel]
    add al, '0'
    stosw
    mov si, s_dsec          ; "   Sector 512-767": where the drawer is on the disk
    call put_text
    mov al, [cab_no]
    mov dl, 10
    mul dl
    add al, [cab_sel]
    add al, 2
    mov ah, al
    xor al, al              ; AX = (d + 2) * 256 = the first sector
    push ax
    xor dx, dx
    call put_dec32
    mov ax, (ATTR_DEFAULT << 8) | '-'
    stosw
    pop ax
    add ax, 255             ; the last sector (= the label)
    xor dx, dx
    call put_dec32
    mov dl, [sector_buf + 12]
    cmp dl, 1
    je .used
    cmp dl, 2
    je .used
    cmp dl, 3
    je .used
    cmp dl, 4               ; s36: B
    je .used
    ret                                 ; s37: empty drawer: the number and the sectors only
.used:
    mov di, (15 * 80 + 15) * 2          ; Name : (12 chars)
    mov si, s_name
    call put_text
    mov si, sector_buf
    mov cx, 12
    mov ah, ATTR_DEFAULT
.nm:
    lodsb
    stosw
    loop .nm
    mov di, (16 * 80 + 15) * 2          ; Type :
    mov si, s_type
    call put_text
    mov si, s_prog
    cmp dl, 1
    je .ty
    mov si, s_int
    cmp dl, 3
    je .ty
    mov si, s_bas           ; s36
    cmp dl, 4
    je .ty
    mov si, s_text
.ty:
    call put_text
    mov di, (17 * 80 + 15) * 2          ; Size : (4 bytes, low word first)
    mov si, s_size
    call put_text
    mov ax, [sector_buf + 13]
    mov dx, [sector_buf + 15]
    call put_dec32
    mov si, s_pbytes                    ; " bytes (N KB)", KB rounded up as in the cabinet
    call put_text
    mov ax, [sector_buf + 13]
    mov dx, [sector_buf + 15]
    add ax, 1023
    adc dx, 0
    mov cl, 10
    shr ax, cl
    mov cl, 6
    shl dx, cl
    or ax, dx
    xor dx, dx
    call put_dec32
    mov si, s_pkb
    call put_text
    mov si, sector_buf + 17             ; description: 4 lines x 30 chars, rows 19-22
    mov bl, 19
.dl:
    mov al, bl
    xor ah, ah
    mov cl, 80
    mul cl
    add ax, 15
    shl ax, 1
    mov di, ax
    mov cx, 30
    mov ah, ATTR_DEFAULT
.dc:
    lodsb
    stosw
    loop .dc
    inc bl
    cmp bl, 23
    jb .dl
    ret

; ===== UNIT: display (ここだけ変更可) =====
; The display (frame cols 13-40, rows 0-11): 26 x 10 cells inside, green text from col 15.
; A text block = zero-terminated lines (an empty line is a lone 0), ended by 0FFh.
; The F-key legend sits below the TKx86 panel: col 44, blue, rows 8-10 (middle 3 of the 5 free rows).
ATTR_LEG        equ 0x09    ; bright blue on black (F-key legend)

disp_show:                  ; SI = text block. Clears the display, writes the lines. ES = VRAM
    xor bl, bl              ; BL = row 0-9
.row:
    mov al, bl              ; DI = ((1 + row)*80 + 14)*2
    xor ah, ah
    add ax, 1
    mov cl, 80
    mul cl
    add ax, 14
    shl ax, 1
    mov di, ax
    push di
    mov ax, (ATTR_CRT << 8) | ' '
    mov cx, 26
    cld
    rep stosw
    pop di
    add di, 2               ; left margin
    cmp byte [si], 0xFF
    je .next                ; no more lines: the row stays blank
    mov ah, ATTR_CRT
.ch:
    lodsb
    test al, al
    jz .next
    stosw
    jmp .ch
.next:
    inc bl
    cmp bl, 10
    jb .row
    ret

disp_clear:                 ; blank display
    mov si, blank_block
    jmp disp_show

leg_clear:                  ; blank the F-key legend (rows 8-10, cols 44-79)
    mov di, (8 * 80 + 44) * 2
    mov dx, 3
    mov ax, (ATTR_DEFAULT << 8) | ' '
    cld
.r:
    mov cx, 36
    push di
    rep stosw
    pop di
    add di, 160
    dec dx
    jnz .r
    ret

leg_put:                    ; SI = "[Fn]  text" -> ES:DI: the key "[Fn]" blue, the rest white
    mov cx, 4
leg_putn:                   ; s36: the same, CX = cells of the key ("[F10]" = 5)
    mov ah, ATTR_LEG
.k:
    lodsb
    stosw
    loop .k
    jmp put_text

put_text:                   ; SI = zero-terminated string -> ES:DI, white
    mov ah, ATTR_DEFAULT
put_text_a:                 ; the same with AH = attribute
    lodsb
    test al, al
    jz .ret
    stosw
    jmp put_text_a
.ret:
    ret

put_dec32:                  ; DX:AX = number -> decimal digits at ES:DI (white, left-aligned)
    push bx
    push cx
    push si
    xor cx, cx              ; CX = number of digits
    mov bx, 10
.d:
    push ax
    mov ax, dx
    xor dx, dx
    div bx                  ; AX = high / 10, DX = high % 10
    mov si, ax              ; SI = new high word
    pop ax                  ; AX = low word
    div bx                  ; DX:AX / 10 -> AX = new low word, DX = digit
    push dx
    inc cx
    mov dx, si
    mov si, ax
    or si, dx
    jnz .d
.o:
    pop ax
    add al, '0'
    mov ah, ATTR_DEFAULT
    stosw
    loop .o
    pop si
    pop cx
    pop bx
    ret

blank_block:
    db 0xFF

guide_text:                 ; the display while the cabinet has focus (10 lines)
    db 0
    db "Select Cabinet and Drawer", 0
    db 0
    db "       ", 0x18, 0                           ; up arrow right above the down arrow
    db "Use  ", 0x1B, " ", 0x19, " ", 0x1A, "  and  [Enter]", 0
    db 0
    db "To make new Data,", 0
    db "   choose blank Drawer", 0
    db 0
    db "Options: see Function Key", 0
    db 0xFF

msg_nodata:                 ; F1 on an empty drawer (next key: back to the guide). s37: one line, centred
    db 0, 0, 0, 0
    db "     No Data inside", 0
    db 0xFF

msg_power:                  ; s37: Esc on the cabinet (Esc again, or any key: back to the guide)
    db 0, 0, 0, 0
    db "  Safe to switch off PC", 0
    db 0xFF

del_text:                   ; F3 on a drawer with Data (DOS "Proceed with Format" style)
    db "WARNING:", 0
    db 0
    db "Data in "               ; s37: Data (was DATA)
del_num:
    db "00"                 ; patched with the drawer number
    db " will be LOST!", 0
    db 0
    db "Proceed with Delete", 0
    db "  (Y/N)?", 0
    db 0
    db "Press Y for Yes", 0
    db "Press N for No", 0
    db 0xFF

msg_deleted:
    db 0, 0, 0, 0
    db "      Data deleted", 0
    db 0xFF

leg_f1:         db "[F1]  Edit Data Info of this Drawer", 0
leg_f3:         db "[F3]  Delete Data of this Drawer", 0

s_drawer:       db "Drawer ", 0
s_dsec:         db "   Sector ", 0
s_name:         db "Name : ", 0
s_type:         db "Type : ", 0
s_prog:         db "Program (P)", 0
s_text:         db "Text (T)", 0
s_int:          db "Internal (I)", 0
s_bas:          db "BASIC (B)", 0           ; s36
s_size:         db "Size : ", 0

; ===== UNIT: panel (ここだけ変更可) =====
; New-Data panel (focus 2), opened by Enter on an empty drawer. It uses the table area:
;   row 14  "NN:    8 bytes (1 KB)"      (P = 8 bytes, T = 0 bytes)
;   row 16  Type:  P (Program) / T (Text)   field 0: gray/blue, Left / Right switch, no blink
;   row 17  Name:  12 chars                 field 1
;   row 18  Note:  rows 19-22 = 30 x 4 box  field 2 (120 chars)
; Enter / Down go to the next field (Name must not be empty), Up goes back. In Note, Up / Down
; move one box row; Up on the first row goes to Name; Enter shows "Push F1". The cursor starts at
; the end of the text. F1 makes the drawer (label sector written, then the table opens);
; F3 / ESC go back to the cabinet without making. The cursor blinks like Tx (tx_blink / tx_tick).
; F8 (Type field, new Data only): a Program from USB (unit usb). Then the Type stays P, the size is
; the loaded size; F1 writes the data sectors first, then the label. After a good load the cursor
; goes straight to Name (the log stays on the display until the first key).
pn_f            db 0        ; field 0 Type, 1 Name, 2 Note
pn_cur          db 0        ; cursor index in the Name / Note text
pn_type         db 1        ; 1 = P, 2 = T
pn_msg          db 0        ; 1 = a message is on the display
pn_mode         db 0        ; 0 = new Data, 1 = edit Data Info (Type fixed, Name first)
pn_lens         db 0, 0, 0  ; text lengths by field (1 = Name, 2 = Note)
pn_szlo         dw 8        ; size of the new Data (bytes)
pn_szhi         dw 0
pn_usb          db 0        ; 1 = the program came from USB (WORK_SEG holds it, Type locked to P)
pn_uw           db 0        ; 1 = the USB error log is on the display (only Enter: back to Type)
pn_wn           dw 0        ; F1: data sectors to write
pn_wi           db 0
pn_nlen         equ pn_lens + 1
pn_dlen         equ pn_lens + 2

pn_open:                    ; the drawer cab_sel is empty
    call pn_init
    mov si, leg_make
    mov bx, leg_nomake
    jmp pn_start

pn_eopen:                   ; the drawer cab_sel holds Data (label in sector_buf): edit Name / Note
    call pn_init
    push es
    push ds
    pop es
    mov si, sector_buf
    mov di, pn_name
    mov cx, 12
    cld
    rep movsb
    mov si, sector_buf + 17
    mov cx, 120
    rep movsb               ; (DI is already at pn_note)
    pop es
    mov al, [sector_buf + 12]
    mov [pn_type], al
    mov ax, [sector_buf + 13]
    mov [pn_szlo], ax
    mov ax, [sector_buf + 15]
    mov [pn_szhi], ax
    mov si, pn_name
    mov cx, 12
    call pn_trim
    mov [pn_nlen], al
    mov [pn_cur], al        ; the cursor starts at the end of the Name
    mov si, pn_note
    mov cx, 120
    call pn_trim
    mov [pn_dlen], al
    mov byte [pn_mode], 1
    mov byte [pn_f], 1
    mov si, leg_save
    mov bx, leg_nosave
    jmp pn_start

pn_trim:                    ; SI = buffer, CX = size -> AL = length without trailing spaces
    add si, cx
    dec si
.l:
    cmp byte [si], ' '
    jne .d
    dec si
    loop .l
.d:
    mov al, cl
    ret

pn_init:                    ; frames, focus, state zero, Name + Note blank
    call cab_thin
    call tbl_thick
    call leg_clear
    mov byte [focus], 2
    xor ax, ax
    mov [pn_f], al
    mov [pn_cur], al
    mov [pn_msg], al
    mov [pn_mode], al
    mov [pn_lens], al
    mov [pn_nlen], al
    mov [pn_dlen], al
    mov [pn_usb], al
    mov [pn_uw], al
    mov byte [pn_type], 1
    mov word [pn_szlo], 8
    mov [pn_szhi], ax
    push es
    push ds
    pop es
    mov di, pn_name
    mov cx, 132
    mov al, ' '
    cld
    rep stosb               ; Name + Note blank
    pop es
    ret

pn_start:                   ; SI = F1 legend, BX = F3 legend
    push bx
    push si
    mov si, msg_tbl_info
    call tbl_clear
    pop si
    mov di, (8 * 80 + 44) * 2
    call leg_put
    pop si
    mov di, (10 * 80 + 44) * 2
    call leg_put
    call pn_show
    call tx_blink_reset
    jmp pn_draw

pn_show:                    ; the display text of the current field
    mov si, pt_type
    mov al, [pn_f]
    or al, al
    jz .s
    mov si, pt_name
    cmp byte [pn_mode], 0
    je .m
    mov si, pe_name         ; edit Data Info: its own texts
.m:
    cmp al, 1
    je .s
    mov si, pt_note
    cmp byte [pn_mode], 0
    je .s
    mov si, pe_note
.s:
    jmp disp_show

pn_goto:                    ; AL = field, the cursor goes to the end of its text
    mov [pn_f], al
    mov bl, al
    xor bh, bh
    mov al, [pn_lens + bx]
    mov [pn_cur], al
    call pn_show
    jmp pn_draw

pn_leave:                   ; F3 / ESC: back to the cabinet, nothing made
    call tbl_thin
    call cab_open
    mov byte [focus], 0
    ret

pn_key:                     ; AH = scan code, AL = ASCII
    call tx_blink_reset
    cmp byte [pn_uw], 0     ; the USB error log: only Enter works
    je .w0
    cmp al, 0x0D
    jne .w9
    mov byte [pn_uw], 0
    call pn_show            ; back to the Type text
    jmp pn_draw
.w9:
    ret
.w0:
    cmp byte [pn_msg], 0
    je .k
    mov byte [pn_msg], 0
    push ax
    call pn_show            ; the message goes, the field's text comes back
    pop ax
.k:
    cmp al, 0x1B            ; ESC
    je pn_leave
    cmp ah, 0x3D            ; F3
    je pn_leave
    cmp ah, 0x3B            ; F1
    je pn_make
    cmp ah, 0x0F            ; Tab: next field / Shift+Tab (AL = 0): the field before
    jne .ntab
    or al, al
    jz .stab
    cmp byte [pn_f], 0
    je .tab0
    cmp byte [pn_f], 1
    jne .tabr
    jmp .enter              ; Name -> Note (not with an empty name)
.tab0:
    mov al, 1
    jmp pn_goto
.stab:
    cmp byte [pn_f], 0
    je .tabr
    jmp .upf
.tabr:
    ret
.ntab:
    cmp byte [pn_f], 0
    jne .text
    cmp ah, 0x42            ; F8: a Program from USB
    jne .nu
    jmp usb_take
.nu:
    cmp byte [pn_usb], 0    ; from USB: the Type stays P
    jne .tdn
    cmp ah, 0x4B            ; Type: Left = P, Right = T
    je .p
    cmp ah, 0x4D
    je .t
.tdn:
    cmp ah, 0x50            ; Down / Enter: to Name
    je .tn
    cmp al, 0x0D
    jne .ret
.tn:
    mov al, 1
    jmp pn_goto
.p:
    mov byte [pn_type], 1
    mov word [pn_szlo], 8
    jmp pn_draw
.t:
    mov byte [pn_type], 2
    mov word [pn_szlo], 0
    jmp pn_draw
.text:
    cmp al, 0x08            ; Backspace
    je .bs
    cmp al, 0x0D            ; Enter
    je .enter
    cmp al, 0x20
    jb .ext
    cmp al, 0x7E
    jbe .char
.ext:
    cmp ah, 0x4B
    je .left
    cmp ah, 0x4D
    je .right
    cmp ah, 0x48
    je .up
    cmp ah, 0x50
    je .down
    cmp ah, 0x53
    je .del
.ret:
    ret
.char:
    call pn_ins
    jmp pn_draw
.bs:
    cmp byte [pn_cur], 0
    je .ret
    dec byte [pn_cur]
    call pn_del
    jmp pn_draw
.del:
    call pn_fld
    cmp [pn_cur], ch
    jae .ret
    call pn_del
    jmp pn_draw
.left:
    cmp byte [pn_cur], 0
    je .ret
    dec byte [pn_cur]
    jmp pn_draw
.right:
    call pn_fld
    cmp [pn_cur], ch
    jae .ret
    inc byte [pn_cur]
    jmp pn_draw
.up:
    cmp byte [pn_f], 2
    jne .upf
    cmp byte [pn_cur], 30   ; Note: one box row up, or to Name from the first row
    jb .upf
    sub byte [pn_cur], 30
    jmp pn_draw
.upf:
    mov al, [pn_f]
    dec al
    jnz .g
    cmp byte [pn_mode], 0   ; edit mode: Name has nothing above it
    jne .ret
.g:
    jmp pn_goto
.down:
    cmp byte [pn_f], 2
    jne .enter
    mov al, [pn_cur]        ; Note: one box row down, never past the end of the text
    call pn_row30
    mov bl, al
    mov al, [pn_dlen]
    call pn_row30
    cmp bl, al
    jae .ret                ; already on the last row
    mov al, [pn_cur]
    add al, 30
    cmp al, [pn_dlen]
    jbe .d
    mov al, [pn_dlen]
.d:
    mov [pn_cur], al
    jmp pn_draw
.enter:
    cmp byte [pn_f], 2
    je .fin
    cmp byte [pn_nlen], 0   ; Name: an empty name stays
    je .ret
    mov al, 2
    jmp pn_goto
.fin:
    mov si, pm_push
    call disp_show
    mov byte [pn_msg], 1
    ret

pn_row30:                   ; AL = AL / 30
    xor ah, ah
    mov cl, 30
    div cl
    ret

pn_fld:                     ; the current text field -> SI = buffer, CL = max, CH = length
    mov si, pn_name
    mov cl, 12
    cmp byte [pn_f], 1
    je .l
    mov si, pn_note
    mov cl, 120
.l:
    mov bl, [pn_f]
    xor bh, bh
    mov ch, [pn_lens + bx]
    ret

pn_ins:                     ; AL = char: insert at the cursor if there is room
    push ax
    call pn_fld
    cmp ch, cl
    jb .ok
    pop ax
    ret
.ok:
    mov bl, [pn_cur]
    xor bh, bh
    add bx, si              ; BX = insert point
    mov al, ch
    xor ah, ah
    add si, ax
    mov di, si              ; DI = end + 1
    dec si
    mov cx, di
    sub cx, bx              ; bytes to move
    push es
    push ds
    pop es
    std
    rep movsb
    cld
    pop es
    pop ax
    mov [bx], al
    inc byte [pn_cur]
    mov bl, [pn_f]
    xor bh, bh
    inc byte [pn_lens + bx]
    ret

pn_del:                     ; remove the char at the cursor (cursor < length)
    call pn_fld
    mov bl, [pn_cur]
    xor bh, bh
    lea di, [si + bx]
    mov al, ch
    xor ah, ah
    add si, ax
    mov cx, si
    sub cx, di
    dec cx                  ; bytes after the removed one
    mov si, di
    inc si
    push es
    push ds
    pop es
    cld
    rep movsb
    pop es
    mov byte [di], ' '
    mov bl, [pn_f]
    xor bh, bh
    dec byte [pn_lens + bx]
    ret

pn_make:                    ; F1: write the label (new: open the table / edit: back to the cabinet)
    cmp byte [pn_nlen], 0
    jne .ok
    mov al, 1               ; no name yet: Name gets the cursor, the display says why
    call pn_goto
    mov si, pm_name
    call disp_show
    mov byte [pn_msg], 1
    ret
.ok:
    cmp byte [pn_usb], 0    ; from USB: the data sectors first (WORK_SEG -> disk)
    jne .usb
    cmp byte [pn_mode], 0   ; s37: new Data: its first sector = 00 (a deleted drawer keeps its old bytes)
    jne .lbl
    push es
    push ds
    pop es
    mov di, sector_buf
    xor ax, ax
    mov cx, 256
    cld
    rep stosw
    pop es
    mov al, [cab_no]
    mov dl, 10
    mul dl
    add al, [cab_sel]
    add al, 2
    mov ah, al
    xor al, al              ; LBA = (d + 2) * 256
    call disk_write
    jc .werr
    jmp .lbl
.usb:
    mov ax, [pn_szlo]
    add ax, 511
    mov cl, 9
    shr ax, cl
    mov [pn_wn], ax
    mov byte [pn_wi], 0
.ws:
    mov al, [pn_wi]
    xor ah, ah
    cmp ax, [pn_wn]
    jae .lbl
    call tbl_wsec
    jc .werr
    inc byte [pn_wi]
    jmp .ws
.werr:
    mov si, msg_werr
    call disp_show
    mov byte [pn_msg], 1
    ret
.lbl:
    mov bl, [cab_sel]
    call cab_label_read     ; sector_buf = the label as it is
    push es
    push ds
    pop es
    cld
    cmp byte [pn_mode], 0
    jne .ed
    mov di, sector_buf      ; new: a clean label
    xor ax, ax
    mov cx, 256
    rep stosw
.ed:
    mov di, sector_buf
    mov si, pn_name
    mov cx, 12
    rep movsb               ; name (SI is now at pn_note)
    cmp byte [pn_mode], 0
    jne .keep
    mov al, [pn_type]
    stosb
    mov ax, [pn_szlo]
    stosw
    mov ax, [pn_szhi]
    stosw
    jmp .nt
.keep:
    add di, 5               ; edit: kind and size stay
.nt:
    mov cx, 120
    rep movsb               ; note
    pop es
    call lbl_write
    jnc .wok
    jmp .werr
.wok:
    cmp byte [pn_mode], 0
    je .new
    jmp pn_leave            ; edit: saved, back to the cabinet (the list shows the new Name)
.new:
    call cab_list_rows      ; the cabinet shows the new Data at once
    mov bl, [cab_sel]
    call cab_label_read     ; sector_buf = the new label
    call disp_clear
    call leg_clear
    mov byte [focus], 1
    jmp tbl_open

pn_row:                     ; AL = screen row -> DI = its col 15 cell, 33 cells blanked
    push cx
    xor ah, ah
    mov cl, 80
    mul cl
    add ax, 15
    shl ax, 1
    mov di, ax
    mov cx, 33
    mov ax, (ATTR_DEFAULT << 8) | ' '
    cld
    push di
    rep stosw
    pop di
    pop cx
    ret

pn_copy:                    ; CX chars from SI -> ES:DI, white
    mov ah, ATTR_DEFAULT
.l:
    lodsb
    stosw
    loop .l
    ret

pn_draw:                    ; draw the whole panel and the cursor. ES = VRAM
    mov al, 14
    call pn_row
    mov ah, ATTR_DEFAULT
    mov al, [cab_no]
    add al, '0'
    stosw
    mov al, [cab_sel]
    add al, '0'
    stosw
    mov si, s_pcol
    call put_text
    mov ax, [pn_szlo]
    mov dx, [pn_szhi]
    call put_dec32
    mov si, s_pbytes
    call put_text
    mov ax, [pn_szlo]       ; KB, rounded up
    mov dx, [pn_szhi]
    add ax, 1023
    adc dx, 0
    mov cl, 10
    shr ax, cl
    mov cl, 6
    shl dx, cl
    or ax, dx
    xor dx, dx
    call put_dec32
    mov si, s_pkb
    call put_text
    mov al, 16
    call pn_row
    mov si, s_ptype
    call put_text
    mov ah, ATTR_DEFAULT
    cmp byte [pn_f], 0
    jne .a
    mov ah, ATTR_SEL        ; the chosen type is gray / blue while Type has the focus
.a:
    mov si, s_ti
    cmp byte [pn_type], 3
    je .b
    mov si, s_tb            ; s36: B (edit Data Info only)
    cmp byte [pn_type], 4
    je .b
    mov si, s_tt
    cmp byte [pn_type], 1
    je .pp
    cmp byte [pn_usb], 0    ; s38: a Text from USB
    je .b
    mov si, s_ttu
    jmp .b
.pp:
    mov si, s_tp
    cmp byte [pn_usb], 0
    je .b
    mov si, s_tpu
.b:
    call put_text_a
    mov al, 17
    call pn_row
    mov si, s_pname
    call put_text
    mov si, pn_name
    mov cx, 12
    call pn_copy
    mov al, 18
    call pn_row
    mov si, s_pnote
    call put_text
    mov si, pn_note
    mov bl, 19
.n:
    mov al, bl
    call pn_row
    mov cx, 30
    call pn_copy
    inc bl
    cmp bl, 23
    jb .n
    ; fall into pn_cursor

pn_cursor:                  ; paint the block cursor (Name / Note only)
    mov al, [pn_cur]
    xor ah, ah
    cmp byte [pn_f], 1
    jb .ret
    jne .note
    add ax, 17 * 80 + 22
    jmp .go
.note:
    mov cl, 30
    div cl                  ; AL = box row, AH = box column
    mov dl, ah
    xor dh, dh
    xor ah, ah
    mov cl, 80
    mul cl
    add ax, dx
    add ax, 19 * 80 + 15
.go:
    shl ax, 1
    mov di, ax
    mov al, ATTR_DEFAULT
    cmp byte [tx_blink], 0
    je .w
    mov al, ATTR_SEL
.w:
    mov [es:di + 1], al
.ret:
    ret

pn_blink_poll:              ; idle: flip the cursor every TX_BLINK ticks
    xor ah, ah
    int 0x1A
    mov ax, dx
    sub ax, [tx_tick]
    cmp ax, TX_BLINK
    jb .ret
    mov [tx_tick], dx
    xor byte [tx_blink], 1
    jmp pn_cursor
.ret:
    ret

leg_make:       db "[F1]  Make this Data", 0
leg_nomake:     db "[F3]  Go to Cabinet without Making", 0
leg_save:       db "[F1]  Save this Data Info", 0
leg_nosave:     db "[F3]  Go to Cabinet without Saving", 0
s_pcol:         db ":    ", 0
s_pbytes:       db " bytes (", 0
s_pkb:          db " KB)", 0
s_ptype:        db "Type:  ", 0
s_pname:        db "Name:  ", 0
s_pnote:        db "Note:", 0
s_tp:           db "P (Program)", 0
s_tt:           db "T (Text)", 0
s_ti:           db "I (Internal)", 0
s_tb:           db "B (BASIC)", 0           ; s36
s_tpu:          db "Program from USB", 0
s_ttu:          db "Text from USB", 0           ; s38

pt_type:
    db 0
    db "Select Data Type", 0
    db 0
    db "  (Program / Text)", 0
    db 0
    db "Use  ", 0x1B, "  ", 0x1A, "  and  [Enter]", 0
    db 0
    db "To load from USB,", 0             ; s38: (tkx86p or tkx86t)
    db "   Push  [F8]", 0
    db 0xFF
pt_name:
    db 0, 0
    db "Input Data name", 0
    db 0
    db "(Max 12 characters)", 0
    db 0xFF
pt_note:
    db 0
    db "Input note about Data", 0
    db 0
    db "(Max 120 characters)", 0
    db 0
    db "* If not needed,", 0
    db "  just leave empty", 0
    db 0
    db "[Enter] when done", 0
    db 0xFF
pe_name:
    db 0, 0
    db "Edit Data name", 0
    db 0
    db "(Max 12 characters)", 0
    db 0xFF
pe_note:
    db 0
    db "Edit note about Data", 0
    db 0
    db "(Max 120 characters)", 0
    db 0
    db "* If not needed,", 0
    db "  just leave empty", 0
    db 0
    db "[Enter] when done", 0
    db 0xFF
pm_name:
    db 0, 0, 0
    db "Name is empty", 0
    db 0
    db "Input Data name first", 0
    db 0xFF
pm_push:
    db 0, 0, 0
    db "Push [F1] Make this Data", 0
    db 0xFF

; ===== UNIT: usb (新規, ここだけ変更可) =====
; F8 in the new-Data panel (Type field): take a Program from USB. Read only: TKx86 never writes to USB.
; The stick is read through the BIOS (INT 13h, AH=42h if the BIOS has it, else CHS AH=02h), so it
; must be in before power on. FAT16 / FAT32, 512-byte sectors, MBR with a partition or no MBR.
; s35: tkx86p.txt or tkx86p.bin in the top folder. Only one there: it is taken. Both: the log asks
;   "T = .txt / B = .bin" (t / b too; other keys do nothing; Esc = no USB load, back to Type).
;   tkx86p.bin is never looked into: always BIN (no BOM skip). tkx86p.txt as below.
; File: tkx86p.txt in the top folder. What it holds is found by itself:
;   a byte outside 20h-7Eh / TAB CR LF 1Ah (a UTF-8 BOM at the start is skipped) -> BIN (copied as it is),
;   else HEX: hex digits in pairs; space TAB CR LF "," 1Ah between them; anything else = file type error.
;   Max 65,024 bytes loaded (a HEX file: max 1 MB). Loaded to WORK_SEG:0000, the rest of its last sector = 00.
; The display shows a log line by line (dos_print). Taken: the cursor goes to Name at once, the log
; stays until the first key (pn_msg). An error: Enter goes back to Type (pn_uw, unit panel).
; Drives 80h-83h are looked at, except usb_self = the boot drive (set at start).
; s38: tkx86t.txt too (a Text: taken in as it is, as T). Found 1: taken. 2 or 3: the log lists them with
;   their numbers (1 = tkx86p.txt, 2 = tkx86p.bin, 3 = tkx86t.txt); only those keys work, Esc = no load.
;   tkx86t.txt: 20h-7Eh, CR, LF (a lone LF becomes CR LF), TAB (becomes a space), 1Ah (the end); a UTF-8 BOM
;   at the start is skipped; any other byte = file type error (line N). Max 65,024 bytes after the change.
;   The Type becomes "Text from USB" (T, locked); F1 writes it like a Program from USB.
USB_MAX         equ 65024

usb_self        db 0xFF     ; the TKx86 disk (the boot drive, set at start)
usb_drv         db 0
usb_ext         db 0        ; 1 = INT 13h AH=42h works
usb_spt         dw 0        ; CHS: sectors per track
usb_heads       dw 0
usb_f32         db 0        ; 1 = FAT32
usb_spc         db 0        ; sectors per cluster
usb_fat         dw 0, 0     ; LBA of the first FAT
usb_root        dw 0, 0     ; FAT16: LBA of the top folder
usb_rootn       dw 0        ; FAT16: its sectors
usb_data        dw 0, 0     ; LBA of cluster 2
usb_rclus       dw 0, 0     ; FAT32: first cluster of the top folder
usb_dap         db 16, 0    ; INT 13h AH=42h packet: 1 sector -> usb_buf
                dw 1
                dw usb_buf
usb_dap_seg     dw 0
usb_dap_lba     dw 0, 0, 0, 0
usb_name        db "TKX86P  TXT"
usb_nameb       db "TKX86P  BIN"    ; s35
ul_tf           db 0        ; s35: 1 = tkx86p.txt found (ul_t*: first cluster lo / hi, size lo / hi)
ul_tclo         dw 0, 0, 0, 0
ul_bf           db 0        ; s35: 1 = tkx86p.bin found (ul_b*)
ul_bclo         dw 0, 0, 0, 0
ul_isb          db 0        ; s35: 1 = the file taken is tkx86p.bin
usb_namet       db "TKX86T  TXT"    ; s38
ul_xf           db 0        ; s38: 1 = tkx86t.txt found (ul_x*)
ul_xclo         dw 0, 0, 0, 0
ul_ist          db 0        ; s38: 1 = the file taken is tkx86t.txt
ul_prev         db 0        ; s38: tkx86t.txt: the byte put before

ul_clo          dw 0        ; walker: cluster now
ul_chi          dw 0
ul_sidx         db 0        ; sector in the cluster
ul_rlo          dw 0        ; bytes left
ul_rhi          dw 0
ul_fclo         dw 0        ; the file: first cluster, size
ul_fchi         dw 0
ul_fslo         dw 0
ul_fshi         dw 0
ul_first        db 0        ; 1 = the next sector is the first of the file (BOM check)
ul_bin          db 0        ; 1 = BIN, 0 = HEX
ul_out          dw 0        ; bytes loaded
ul_nib          db 0        ; HEX: first digit of a pair (0FFh = none)
ul_line         dw 0        ; HEX: line number
ul_secs         dw 0        ; sectors of the file (for the dots)
ul_sdone        dw 0
ul_dots         db 0
ul_drow         db 0        ; display row of "Loading"

usb_take:                   ; F8: the log. Taken: the cursor on Name. Error: pn_uw = 1. ES = VRAM
    xor ax, ax              ; what was taken before is gone
    mov [pn_usb], al
    mov [pn_szhi], ax
    mov byte [pn_type], 1
    mov word [pn_szlo], 8
    call pn_draw
    call disp_clear
    mov byte [dos_row], 0
    mov byte [dos_lim], 10
    mov si, s_u_read
    call ul_say
    call usb_find
    mov si, s_u_nodev
    jc .err
    mov si, s_u_chk
    call ul_say
    call usb_open
    mov si, s_u_rerr
    cmp al, 2
    je .err
    cmp al, 1
    je .nof
    call usb_pick           ; s35: .txt / .bin (both: asks). CF = 1: Esc
    jnc .pk
    mov byte [pn_uw], 0     ; Esc: no USB load, back to the Type text
    call pn_show
    jmp pn_draw
.pk:
    mov si, s_u_empty       ; an empty file
    mov ax, [ul_fslo]
    or ax, [ul_fshi]
    jz .err
    cmp word [ul_fshi], 0x10
    jae .big                ; 1 MB or more
    cmp byte [ul_ist], 0    ; s38: tkx86t.txt: a Text
    je .p0
    mov si, s_u_ftxt
    jmp .fb2
.p0:
    cmp byte [ul_isb], 0    ; s35: tkx86p.bin: BIN, not looked into
    je .det
    mov byte [ul_bin], 1
    jmp .fb
.det:
    call ul_detect
    mov si, s_u_rerr
    jc .err
    mov si, s_u_fhex
    cmp byte [ul_bin], 0
    je .f
.fb:
    mov si, s_u_fbin
.fb2:
    call ul_say
    cmp word [ul_fshi], 0
    jne .big
    cmp word [ul_fslo], USB_MAX
    ja .big
    jmp .ld
.f:
    call ul_say
.ld:
    mov ax, [ul_fslo]       ; sectors of the file = ceil(size / 512)
    mov dx, [ul_fshi]
    add ax, 511
    adc dx, 0
    mov cx, 9
.sh:
    shr dx, 1
    rcr ax, 1
    loop .sh
    mov [ul_secs], ax
    mov si, s_u_load
    call dos_print
    mov al, [dos_row]
    dec al
    mov [ul_drow], al
    cmp byte [ul_ist], 0    ; s38
    je .lp
    call ul_tload
    jmp .lr
.lp:
    call ul_load
.lr:
    cmp al, 0
    je .ok
    mov si, s_u_rerr
    cmp al, 3
    je .err
    cmp al, 1
    je .big
    mov si, s_u_type        ; + "(line N)"
    call ul_say
    mov di, ul_txt
    mov si, s_u_line
    call ul_cpy
    mov ax, [ul_line]
    call ul_num
    mov byte [di], ')'
    mov byte [di + 1], 0
    mov si, ul_txt
    call dos_print
    jmp .back
.nof:                       ; s36: "tkx86p" one under the other (s38: 3 lines)
    mov si, s_u_nof
    call dos_print
    mov si, s_u_nof2
    call dos_print
    mov si, s_u_nof3
    jmp .err
.big:
    mov si, s_u_big
    call ul_say
    mov si, s_u_max
.err:
    call dos_print
.back:
    inc byte [dos_row]
    mov si, s_u_back
    call dos_print
    mov byte [pn_uw], 1
    ret
.ok:
    mov al, 10              ; (the dots show the real progress; the last ones if the count fell short)
    call ul_dotto
    mov di, ul_txt          ; "  - N bytes loaded"
    mov si, s_u_pre
    call ul_cpy
    mov ax, [ul_out]
    call ul_num
    mov si, s_u_bytes
    call ul_cpy
    mov byte [di], 0
    mov si, ul_txt
    call ul_say
    mov si, s_u_taken
    mov al, 1               ; s38: P, or T (tkx86t.txt)
    cmp byte [ul_ist], 0
    je .tk
    mov si, s_u_ttaken
    mov al, 2
.tk:
    mov [pn_type], al
    call dos_print
    mov byte [pn_usb], 1
    mov ax, [ul_out]
    mov [pn_szlo], ax
    mov word [pn_szhi], 0
    mov byte [pn_f], 1      ; straight to Name (the log stays until the first key)
    mov al, [pn_nlen]
    mov [pn_cur], al
    mov byte [pn_msg], 1
    call tx_blink_reset
    jmp pn_draw

ul_say:                     ; SI = a log line, then a pause (0.5 s) to read it
    call dos_print
    mov bx, 9
    jmp wait_ticks

ul_cpy:                     ; SI = string -> [DI] (without its 0)
    lodsb
    or al, al
    jz .r
    mov [di], al
    inc di
    jmp ul_cpy
.r:
    ret

ul_num:                     ; AX = 0-65535 -> decimal at [DI]
    push bx
    push cx
    push dx
    mov bx, 10
    xor cx, cx
.d:
    xor dx, dx
    div bx
    push dx
    inc cx
    or ax, ax
    jnz .d
.o:
    pop ax
    add al, '0'
    mov [di], al
    inc di
    loop .o
    pop dx
    pop cx
    pop bx
    ret

ul_dot:                     ; AL = n -> "." n cells after "Loading " (row ul_drow)
    push ax
    push dx
    push di
    mov dl, al
    xor dh, dh
    mov al, [ul_drow]
    inc al
    mov ah, 80
    mul ah
    add ax, dx
    add ax, 15 + 8
    shl ax, 1
    mov di, ax
    mov word [es:di], (ATTR_CRT << 8) | '.'
    pop di
    pop dx
    pop ax
    ret

ul_dotto:                   ; AL = dots wanted (0-10)
    cmp al, 10
    jbe .l
    mov al, 10
.l:
    cmp [ul_dots], al
    jae .r
    push ax
    mov al, [ul_dots]
    call ul_dot
    inc byte [ul_dots]
    pop ax
    jmp .l
.r:
    ret

; ---- disk: INT 13h

usb_find:                   ; a FAT volume on a drive 80h-83h (not usb_self). CF = 1: none
    mov dl, 0x80
.l:
    cmp dl, [usb_self]
    je .n
    push dx
    call usb_probe
    pop dx
    jnc .r
.n:
    inc dl
    cmp dl, 0x84
    jb .l
    stc
.r:
    ret

usb_probe:                  ; DL = drive -> CF = 0: a FAT16 / FAT32 volume, usb_* set
    mov [usb_drv], dl
    mov byte [usb_ext], 0
    mov ah, 0x41            ; LBA functions?
    mov bx, 0x55AA
    int 0x13
    jc .chs
    cmp bx, 0xAA55
    jne .chs
    test cl, 1
    jz .chs
    mov byte [usb_ext], 1
.chs:
    push es                 ; geometry (for CHS)
    mov ah, 0x08
    mov dl, [usb_drv]
    xor di, di
    int 0x13
    pop es
    jc .nogeo
    mov al, cl
    and ax, 0x003F
    mov [usb_spt], ax
    mov al, dh
    xor ah, ah
    inc ax
    mov [usb_heads], ax
    cmp word [usb_spt], 0
    jne .rd0
.nogeo:
    cmp byte [usb_ext], 0
    je .no
.rd0:
    xor ax, ax
    xor dx, dx
    call usb_rd             ; sector 0
    jc .no
    call usb_isvbr
    jnc .vbr                ; no MBR: the volume starts at 0
    cmp word [usb_buf + 510], 0xAA55
    jne .no
    mov si, usb_buf + 446   ; MBR: the first FAT16 / FAT32 partition
    mov cx, 4
.pt:
    mov al, [si + 4]
    cmp al, 0x04
    je .pf
    cmp al, 0x06
    je .pf
    cmp al, 0x0E
    je .pf
    cmp al, 0x0B
    je .pf
    cmp al, 0x0C
    je .pf
    add si, 16
    loop .pt
    jmp .no
.pf:
    mov ax, [si + 8]
    mov dx, [si + 10]
    call usb_rd
    jc .no
    call usb_isvbr
    jc .no
.vbr:                       ; DX:AX = first sector of the volume, usb_buf = its boot sector
    add ax, [usb_buf + 14]  ; + reserved sectors = the first FAT
    adc dx, 0
    mov [usb_fat], ax
    mov [usb_fat + 2], dx
    mov bl, [usb_buf + 13]
    mov [usb_spc], bl
    mov cl, [usb_buf + 16]  ; number of FATs (1-2)
    xor ch, ch
    mov si, [usb_buf + 22]  ; FAT size, FAT16
    xor di, di
    mov byte [usb_f32], 0
    or si, si
    jnz .f16
    mov byte [usb_f32], 1   ; FAT32: FAT size and the top folder's cluster
    mov si, [usb_buf + 36]
    mov di, [usb_buf + 38]
    mov bx, [usb_buf + 44]
    mov [usb_rclus], bx
    mov bx, [usb_buf + 46]
    mov [usb_rclus + 2], bx
    jmp .fats
.f16:
    cmp word [usb_buf + 54], 'FA'
    jne .fats
    cmp word [usb_buf + 56], 'T1'
    jne .fats
    cmp byte [usb_buf + 58], '2'
    je .no                  ; FAT12 is not read
.fats:
    add ax, si
    adc dx, di
    loop .fats              ; DX:AX = after the FATs
    cmp byte [usb_f32], 0
    jne .d
    mov [usb_root], ax      ; FAT16: the top folder, then the data
    mov [usb_root + 2], dx
    mov bx, [usb_buf + 17]  ; entries in the top folder
    add bx, 15
    mov cl, 4
    shr bx, cl
    mov [usb_rootn], bx
    add ax, bx
    adc dx, 0
.d:
    mov [usb_data], ax
    mov [usb_data + 2], dx
    clc
    ret
.no:
    stc
    ret

usb_isvbr:                  ; usb_buf = a FAT boot sector with 512-byte sectors? CF = 1: no. Keeps AX
    push ax
    cmp word [usb_buf + 510], 0xAA55
    jne .no
    cmp word [usb_buf + 11], 512
    jne .no
    mov al, [usb_buf + 13]  ; sectors per cluster: 1, 2, 4 .. 128
    or al, al
    jz .no
    mov ah, al
    dec ah
    test al, ah
    jnz .no
    cmp word [usb_buf + 14], 0
    je .no
    mov al, [usb_buf + 16]
    dec al
    cmp al, 1
    ja .no
    pop ax
    clc
    ret
.no:
    pop ax
    stc
    ret

usb_rd:                     ; DX:AX = LBA -> usb_buf (3 tries). CF = 1: error. Keeps the registers
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    mov di, 3
.try:
    cmp byte [usb_ext], 0
    je .chs
    mov [usb_dap_lba], ax
    mov [usb_dap_lba + 2], dx
    mov [usb_dap_seg], cs
    push ax
    push dx
    mov si, usb_dap
    mov dl, [usb_drv]
    mov ah, 0x42
    int 0x13
    pop dx
    pop ax
    jnc .ok
    jmp .again
.chs:
    push ax
    push dx
    mov cx, [usb_spt]       ; DX:AX / spt -> track, sector
    push ax
    mov ax, dx
    xor dx, dx
    div cx
    mov bx, ax
    pop ax
    div cx
    inc dx
    mov si, dx              ; SI = sector (1-63)
    mov dx, bx              ; DX:AX = track
    mov cx, [usb_heads]     ; track / heads -> cylinder, head
    push ax
    mov ax, dx
    xor dx, dx
    div cx
    mov bx, ax
    pop ax
    div cx                  ; BX:AX = cylinder, DX = head
    or bx, bx
    jnz .big
    cmp ax, 1024
    jae .big
    mov ch, al
    mov cl, ah
    ror cl, 1
    ror cl, 1
    and cl, 0xC0
    mov bx, si
    or cl, bl
    mov dh, dl
    mov dl, [usb_drv]
    push cs
    pop es
    mov bx, usb_buf
    mov ax, 0x0201
    int 0x13
    pop dx
    pop ax
    jnc .ok
    jmp .again
.big:                       ; past CHS
    pop dx
    pop ax
    stc
    jmp .out
.again:
    dec di
    jz .fail
    push ax
    push dx
    xor ah, ah
    mov dl, [usb_drv]
    int 0x13                ; reset, try again
    pop dx
    pop ax
    jmp .try
.fail:
    stc
    jmp .out
.ok:
    clc
.out:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---- FAT

usb_clba:                   ; DX:AX = cluster -> DX:AX = LBA of its first sector. Keeps BX, CX
    push cx
    sub ax, 2
    sbb dx, 0
    mov cl, [usb_spc]
.s:
    shr cl, 1
    jz .a
    shl ax, 1
    rcl dx, 1
    jmp .s
.a:
    add ax, [usb_data]
    adc dx, [usb_data + 2]
    pop cx
    ret

usb_fatnext:                ; DX:AX = cluster -> DX:AX = the next one. CF = 1: read error. Keeps BX, CX
    push bx
    push cx
    cmp byte [usb_f32], 0
    jne .f32
    mov bl, al              ; FAT16: 256 entries per sector
    xor bh, bh
    shl bx, 1
    mov al, ah
    xor ah, ah
    xor dx, dx
    jmp .rd
.f32:
    mov bl, al              ; FAT32: 128 entries per sector
    and bl, 0x7F
    xor bh, bh
    shl bx, 1
    shl bx, 1
    mov cx, 7
.sh:
    shr dx, 1
    rcr ax, 1
    loop .sh
.rd:
    add ax, [usb_fat]
    adc dx, [usb_fat + 2]
    call usb_rd
    jc .r
    mov ax, [usb_buf + bx]
    mov dx, [usb_buf + bx + 2]
    cmp byte [usb_f32], 0
    jne .m
    xor dx, dx
.m:
    and dx, 0x0FFF
    clc
.r:
    pop cx
    pop bx
    ret

usb_eoc:                    ; DX:AX = cluster. CF = 1: end of the chain (or not a data cluster)
    cmp byte [usb_f32], 0
    je .c
    cmp dx, 0x0FFF
    jne .z
    cmp ax, 0xFFF8
    jae .e
.z:
    or dx, dx
    jnz .ok
.c:
    cmp ax, 0xFFF8
    jae .e
    cmp ax, 2
    jb .e
.ok:
    clc
    ret
.e:
    stc
    ret

usb_fnext:                  ; next sector of the walker -> usb_buf, CX = its bytes (0 = no more). CF = 1: error
    mov ax, [ul_rlo]
    or ax, [ul_rhi]
    jz .end
    mov al, [ul_sidx]
    cmp al, [usb_spc]
    jb .rd
    mov ax, [ul_clo]        ; the cluster is done: the next one
    mov dx, [ul_chi]
    call usb_fatnext
    jc .ret
    call usb_eoc
    jc .end
    mov [ul_clo], ax
    mov [ul_chi], dx
    mov byte [ul_sidx], 0
.rd:
    mov ax, [ul_clo]
    mov dx, [ul_chi]
    call usb_eoc
    jc .end
    call usb_clba
    mov bl, [ul_sidx]
    xor bh, bh
    add ax, bx
    adc dx, 0
    call usb_rd
    jc .ret
    inc byte [ul_sidx]
    mov cx, 512
    cmp word [ul_rhi], 0
    jne .sub
    cmp [ul_rlo], cx
    jae .sub
    mov cx, [ul_rlo]
.sub:
    sub [ul_rlo], cx
    sbb word [ul_rhi], 0
    clc
    ret
.end:
    xor cx, cx
    clc
.ret:
    ret

usb_scan:                   ; usb_buf = 16 folder entries -> AL = 0 go on, 2 end. s35: both names (ul_tf / ul_bf)
    push es
    push ds
    pop es
    cld
    mov si, usb_buf
    mov bx, 16
.e:
    mov al, [si]
    or al, al
    jz .end
    cmp al, 0xE5            ; deleted
    je .n
    test byte [si + 11], 0x18   ; folder, volume name, long name
    jnz .n
    push si
    mov di, usb_name
    mov cx, 11
    repe cmpsb
    pop si
    jne .nt
    mov di, ul_tclo         ; tkx86p.txt
    mov byte [ul_tf], 1
    call .keep
    jmp .n
.nt:
    push si
    mov di, usb_nameb
    mov cx, 11
    repe cmpsb
    pop si
    jne .nb
    mov di, ul_bclo         ; tkx86p.bin
    mov byte [ul_bf], 1
    call .keep
    jmp .n
.nb:                        ; s38: tkx86t.txt
    push si
    mov di, usb_namet
    mov cx, 11
    repe cmpsb
    pop si
    jne .n
    mov di, ul_xclo
    mov byte [ul_xf], 1
    call .keep
.n:
    add si, 32
    dec bx
    jnz .e
    xor al, al
    jmp .r
.end:
    mov al, 2
.r:
    pop es
    ret
.keep:                      ; the entry SI -> [DI]: first cluster lo, hi, size lo, hi
    mov ax, [si + 26]
    mov [di], ax
    xor ax, ax
    cmp byte [usb_f32], 0
    je .h
    mov ax, [si + 20]
.h:
    mov [di + 2], ax
    mov ax, [si + 28]
    mov [di + 4], ax
    mov ax, [si + 30]
    mov [di + 6], ax
    ret

usb_open:                   ; s35: tkx86p.txt / .bin in the top folder -> AL = 0 found (one or both), 1 none, 2 read error
    mov byte [ul_tf], 0
    mov byte [ul_bf], 0
    mov byte [ul_xf], 0     ; s38
    cmp byte [usb_f32], 0
    jne .f32
    mov ax, [usb_root]
    mov dx, [usb_root + 2]
    mov cx, [usb_rootn]
.l16:
    jcxz .nf
    call usb_rd
    jc .re
    push ax
    push cx
    push dx
    call usb_scan
    mov bl, al
    pop dx
    pop cx
    pop ax
    cmp bl, 2
    je .nf
    add ax, 1
    adc dx, 0
    dec cx
    jmp .l16
.f32:
    mov ax, [usb_rclus]
    mov [ul_clo], ax
    mov ax, [usb_rclus + 2]
    mov [ul_chi], ax
    mov byte [ul_sidx], 0
    mov word [ul_rlo], 0xFFFF
    mov word [ul_rhi], 0xFFFF
.l32:
    call usb_fnext
    jc .re
    jcxz .nf
    call usb_scan
    cmp al, 2
    je .nf
    jmp .l32
.nf:                        ; the end of the folder: found or not
    mov al, [ul_tf]
    or al, [ul_bf]
    or al, [ul_xf]          ; s38
    jz .none
    xor al, al
    ret
.none:
    mov al, 1
    ret
.re:
    mov al, 2
    ret

usb_pick:                   ; s38: ul_tf / ul_bf / ul_xf -> ul_isb, ul_ist, ul_f*. 2 or 3: the log asks
    mov al, [ul_tf]         ;   by number (1 p.txt, 2 p.bin, 3 t.txt). CF = 1: Esc
    add al, [ul_bf]
    add al, [ul_xf]
    cmp al, 1
    ja .ask
    xor al, al              ; only one
    cmp byte [ul_tf], 0
    jne .set
    inc al
    cmp byte [ul_bf], 0
    jne .set
    inc al
    jmp .set
.ask:
    add al, '0'             ; "  - 2 files found"
    mov [s_u_nfn], al
    mov si, s_u_nf
    call dos_print
    mov si, s_u_c1
    cmp byte [ul_tf], 0
    je .a2
    call dos_print
.a2:
    mov si, s_u_c2
    cmp byte [ul_bf], 0
    je .a3
    call dos_print
.a3:
    mov si, s_u_c3
    cmp byte [ul_xf], 0
    je .a4
    call dos_print
.a4:
    mov si, s_u_which
    call dos_print
.k:
    xor ah, ah
    int 0x16
    call led_key
    cmp al, 0x1B
    je .esc
    sub al, '1'
    cmp al, 2
    ja .k                   ; other keys: nothing
    mov bl, al
    xor bh, bh
    shl bx, 1
    mov di, [ul_fltbl + bx] ; not found: the key does nothing
    cmp byte [di], 0
    je .k
.set:
    mov bl, al
    xor bh, bh
    mov byte [ul_isb], 0
    mov byte [ul_ist], 0
    cmp al, 1
    jne .s2
    mov byte [ul_isb], 1
.s2:
    cmp al, 2
    jne .s3
    mov byte [ul_ist], 1
.s3:
    shl bx, 1
    mov si, [ul_ftbl + bx]
    push es
    push ds
    pop es
    mov di, ul_fclo         ; ul_fclo, ul_fchi, ul_fslo, ul_fshi (in this order)
    mov cx, 4
    cld
    rep movsw
    pop es
    clc
    ret
.esc:
    stc
    ret

ul_ftbl         dw ul_tclo, ul_bclo, ul_xclo    ; s38: the 3 files: first cluster lo, hi, size lo, hi
ul_fltbl        dw ul_tf, ul_bf, ul_xf          ; s38: their "found" flags

ul_rewind:                  ; the walker back to the start of the file
    mov ax, [ul_fclo]
    mov [ul_clo], ax
    mov ax, [ul_fchi]
    mov [ul_chi], ax
    mov ax, [ul_fslo]
    mov [ul_rlo], ax
    mov ax, [ul_fshi]
    mov [ul_rhi], ax
    mov byte [ul_sidx], 0
    mov byte [ul_first], 1
    ret

ul_bom:                     ; CX = bytes in usb_buf -> SI = usb_buf (past a UTF-8 BOM at the file start)
    mov si, usb_buf
    cmp byte [ul_first], 0
    je .r
    mov byte [ul_first], 0
    cmp byte [ul_isb], 0    ; s35: tkx86p.bin: no BOM skip
    jne .r
    cmp cx, 3
    jb .r
    cmp word [si], 0xBBEF
    jne .r
    cmp byte [si + 2], 0xBF
    jne .r
    add si, 3
    sub cx, 3
.r:
    ret

ul_detect:                  ; the whole file -> ul_bin (1 = BIN). CF = 1: read error
    call ul_rewind
    mov byte [ul_bin], 0
    cld
.l:
    call usb_fnext
    jc .r
    jcxz .r
    call ul_bom
    jcxz .l
.b:
    lodsb
    cmp al, 0x20
    jb .c
    cmp al, 0x7E
    jbe .n
    jmp .bin
.c:
    cmp al, 0x09
    je .n
    cmp al, 0x0A
    je .n
    cmp al, 0x0D
    je .n
    cmp al, 0x1A
    je .n
.bin:
    mov byte [ul_bin], 1
    clc
    ret
.n:
    loop .b
    jmp .l
.r:
    ret

ul_load:                    ; the file -> WORK_SEG:0000. AL = 0 ok, 1 too large, 2 type error, 3 read error
    call ul_rewind
    xor ax, ax
    mov [ul_out], ax
    mov [ul_sdone], ax
    mov [ul_dots], al
    mov byte [ul_nib], 0xFF
    mov word [ul_line], 1
.l:
    call usb_fnext
    jc .re
    or cx, cx
    jnz .go
    jmp .end
.go:
    call ul_bom
    push es
    mov ax, WORK_SEG
    mov es, ax
    mov di, [ul_out]
    cld
    jcxz .sd
    cmp byte [ul_bin], 0
    je .hex
    rep movsb               ; BIN (its size was checked before)
    jmp .sd
.hex:
    lodsb
    call hex_val            ; BL = 0-15, CF = 0
    jnc .dig
    cmp al, 0x0A
    jne .h1
    inc word [ul_line]
.h1:
    cmp al, ' '
    je .sep
    cmp al, 0x09
    je .sep
    cmp al, 0x0A
    je .sep
    cmp al, 0x0D
    je .sep
    cmp al, ','
    je .sep
    cmp al, 0x1A
    jne .bad
.sep:
    cmp byte [ul_nib], 0xFF
    jne .bad                ; a digit alone
    jmp .hn
.dig:
    mov ah, [ul_nib]
    cmp ah, 0xFF
    jne .two
    mov [ul_nib], bl
    jmp .hn
.two:
    cmp di, USB_MAX
    jae .big
    push cx
    mov cl, 4
    shl ah, cl
    pop cx
    or ah, bl
    mov al, ah
    stosb
    mov byte [ul_nib], 0xFF
.hn:
    loop .hex
.sd:
    mov [ul_out], di
    pop es
    inc word [ul_sdone]
    mov ax, [ul_out]        ; LED: the last byte loaded
    or ax, ax
    jz .nl
    dec ax
    mov si, ax
    call tx_peek
    mov dl, al
    mov ax, si
    call led_set
.nl:
    mov ax, [ul_sdone]      ; dots: 10 for the whole file
    mov cx, 10
    mul cx
    div word [ul_secs]
    call ul_dotto
    jmp .l
.end:
    cmp byte [ul_nib], 0xFF
    jne .bad2               ; a digit alone at the end
    mov di, [ul_out]
    or di, di
    jz .bad2                ; nothing in it
    push es                 ; the rest of the last sector = 00
    mov ax, WORK_SEG
    mov es, ax
    xor al, al
.z:
    test di, 511
    jz .zd
    stosb
    jmp .z
.zd:
    pop es
    xor al, al
    ret
.big:
    pop es
    mov al, 1
    ret
.bad:
    pop es
.bad2:
    mov al, 2
    ret
.re:
    mov al, 3
    ret

ul_tload:                   ; s38: tkx86t.txt -> WORK_SEG:0000 as a Text. AL = 0 ok, 1 too large, 2 type error, 3 read error
    call ul_rewind
    xor ax, ax
    mov [ul_out], ax
    mov [ul_sdone], ax
    mov [ul_dots], al
    mov [ul_prev], al
    mov word [ul_line], 1
.l:
    call usb_fnext
    jc .re
    or cx, cx
    jnz .go
    jmp .end
.go:
    call ul_bom
    push es
    mov ax, WORK_SEG
    mov es, ax
    mov di, [ul_out]
    cld
    jcxz .sd
.c:
    lodsb
    cmp al, 0x1A            ; the end of the text
    je .eof
    cmp al, 0x09            ; TAB -> a space
    jne .c1
    mov al, ' '
.c1:
    cmp al, 0x0A
    jne .c2
    cmp byte [ul_prev], 0x0D
    je .put
    cmp di, USB_MAX         ; a lone LF: CR first
    jae .big
    push ax
    mov al, 0x0D
    stosb
    pop ax
    jmp .put
.c2:
    cmp al, 0x0D
    je .put
    cmp al, 0x20
    jb .bad
    cmp al, 0x7E
    ja .bad
.put:
    cmp di, USB_MAX
    jae .big
    stosb
    mov [ul_prev], al
    cmp al, 0x0A
    jne .nx
    inc word [ul_line]
.nx:
    loop .c
.sd:
    mov [ul_out], di
    pop es
    inc word [ul_sdone]
    mov ax, [ul_out]        ; LED: the last byte put
    or ax, ax
    jz .nl
    dec ax
    mov si, ax
    call tx_peek
    mov dl, al
    mov ax, si
    call led_set
.nl:
    mov ax, [ul_sdone]      ; dots: 10 for the whole file
    mov cx, 10
    mul cx
    div word [ul_secs]
    call ul_dotto
    jmp .l
.eof:
    mov [ul_out], di
    pop es
.end:
    mov di, [ul_out]        ; the rest of the last sector = 00
    push es
    mov ax, WORK_SEG
    mov es, ax
    xor al, al
.z:
    test di, 511
    jz .zd
    stosb
    jmp .z
.zd:
    pop es
    xor al, al
    ret
.big:
    pop es
    mov al, 1
    ret
.bad:
    pop es
    mov al, 2
    ret
.re:
    mov al, 3
    ret

s_u_read        db "Reading USB...", 0
s_u_chk         db "Checking USB", 0             ; s36
s_u_fhex        db "  - data found (HEX)", 0
s_u_fbin        db "  - data found (BIN)", 0
s_u_load        db "Loading ", 0
s_u_pre         db "  - ", 0
s_u_bytes       db " bytes loaded", 0
s_u_taken       db "Program is taken in", 0
s_u_back        db "Push [Enter] to go back", 0
s_u_nodev       db "  - No FAT16/32 USB found", 0     ; (also an exFAT / NTFS stick)
s_u_empty       db "  - file is empty", 0
s_u_nof         db "  - No  tkx86p.txt", 0       ; s36: 2 lines
s_u_nof2        db "    nor tkx86p.bin", 0
s_u_nof3        db "    nor tkx86t.txt", 0     ; s38
s_u_nf          db "  - "                       ; s38: "  - 2 files found"
s_u_nfn         db "2 files found", 0
s_u_c1          db "1 = tkx86p.txt (P)", 0
s_u_c2          db "2 = tkx86p.bin (P)", 0
s_u_c3          db "3 = tkx86t.txt (T)", 0
s_u_which       db "Which one?", 0
s_u_ftxt        db "  - text found", 0
s_u_ttaken      db "Text is taken in", 0
s_u_big         db "  - file size too large", 0
s_u_max         db "    (max 65,024 bytes)", 0
s_u_type        db "  - file type error", 0
s_u_line        db "    (line ", 0
s_u_rerr        db "  - USB read error", 0

; ===== UNIT: reader (ここだけ変更可) =====
; CardReader (focus 3): the left box, cols 0-11. Opened by F3 in Hx Mode (s34: F1 there = Go to Cabinet).
;   Set     : thick frame, 0.5 s, the card rises one line (tape starts at byte 0, no blue line),
;             0.5 s, the lamp (the dot of the reader) red 0.5 s, off 0.5 s, red until the load ends.
;   Wait    : "PunchCard is set"  F1 = Go to Table, F4 = Start Loading (ESC = F1). (s34: was F2)
;   Loading : the numbers (SECTOR / ADDRESS / bar / %) run with the time; no key works.
;             ADDRESS = the byte reached (5000:0000 .. 5000:size), SECTOR = the sector being read (001 at once).
;             The tape moves at a constant speed (1 line per 2 ticks) over the first LT = min(size, 42)
;             bytes, then 3 blank paper lines, then no paper. Time T = max(18, 2 * LT) ticks (max 5 s).
;             The sectors are really read (disk -> WORK_SEG) as the numbers pass them.
;   Done    : the load screen stays, "Load Completed" / "Start Program  [F5]" below it.
;             F1 = Go to Table, F5 = Run (rd_run: control goes to the program at 5000:0000). (s34: was F3)
;   Run     : P: mode 03h first / I (Internal): the TKx86 screen stays. IVT, PIC mask and a checksum of
;             TKx86 are kept. INT 20h or Ctrl+Break (INT 1Bh) -> rd_ret: checksum OK -> IVT, timer, screen
;             back, the table of the drawer (read again from the disk, the same row). Not OK -> restart.
;             s33: rd_ret also cleans up what a program may leave: IRQs still "in service" (EOI), bytes
;             left in the 8042, the speaker, the BIOS Shift / Ctrl / Alt state and its key buffer.
;   Ctrl+R  : (hidden) qrun: read the selected P / I drawer and run at once; back to where it was
;             pressed (the cabinet, or the table for the table / the CardReader). s33: it waits until
;             Ctrl is released before the program starts (else the BIOS never hears the release).
;   s36 B   : F4 in Tx Mode of a B drawer sets the card (the text itself). No Load / Run: the display says
;             "Type cload in BASIC", F4 / F5 give a hint. BASIC cload takes the card in (rd_cload_anim);
;             csave gives a new card out (rd_csave_anim; an old card is pushed down and away). After either
;             the card is not set; leaving DOS goes back to the table.
RD_OFF          equ 0x08    ; dark gray: the reader when it is off
RD_LAMP         equ (1 * 80 + 9) * 2 + 1    ; attribute of the lamp (small dot) of the reader

rd_state        db 0        ; 1 = waiting for F4, 2 = loading, 3 = done
rd_b            db 0        ; s36: 1 = the card set is a B card (from Tx Mode)
rd_msg          db 0        ; 1 = a message is on the display
rd_len          dw 0        ; program size in bytes (rows * 8)
rd_lt           dw 0        ; tape lines that show real bytes (min(size, 42))
rd_l            dw 0        ; the whole card: rd_lt + 3 blank paper lines (max 45)
rd_T            dw 0        ; load time in ticks
rd_ts           dw 0        ; sectors to load
rd_pos          dw 0        ; tape lines already taken in
rd_t0           dw 0
rd_last         dw 0
rd_e            dw 0        ; elapsed ticks
rd_done         dw 0        ; sectors done

rd_thick:
    xor di, di
    mov dx, (25 << 8) | 12
    mov si, thick_tbl
    jmp frame_xlat
rd_thin:
    xor di, di
    mov dx, (25 << 8) | 12
    mov si, thin_tbl
    jmp frame_xlat

rd_lampon:
    mov al, ATTR_LED
    jmp rd_lamp
rd_lampoff:
    mov al, RD_OFF
rd_lamp:
    mov [es:RD_LAMP], al
    ret

rd_flush:                   ; throw away the keys pressed meanwhile
    mov ah, 0x01
    int 0x16
    jz .d
    xor ah, ah
    int 0x16
    jmp rd_flush
.d:
    ret

rd_params:                  ; rd_len, rd_lt, rd_T, rd_ts from the open drawer
    mov ax, [tbl_rows]
    mov cl, 3
    shl ax, cl
    call tbl_istx           ; s36: Tx Mode (B): the text as it is now
    jne .p
    mov ax, [tx_size]
.p:
    mov [rd_len], ax
    cmp ax, 42
    jbe .lt
    mov ax, 42
.lt:
    mov [rd_lt], ax
    add ax, 3               ; + 3 blank paper lines
    mov [rd_l], ax
    shl ax, 1
    cmp ax, 18
    jae .t
    mov ax, 18
.t:
    mov [rd_T], ax
    mov ax, [rd_len]
    add ax, 511
    mov cl, 9
    shr ax, cl
    mov [rd_ts], ax
    ret

rd_open:                    ; Set
    call tbl_thin
    call rd_thick
    mov byte [focus], 3
    mov byte [rd_state], 0
    mov byte [rd_msg], 0
    mov byte [rd_b], 0      ; s36: a B card from Tx Mode
    cmp byte [tbl_kind], 4
    jne .nb
    mov byte [rd_b], 1
.nb:
    call disp_clear
    call leg_clear
    mov bx, 9
    call wait_ticks         ; 0.5 s
    call rd_params
    xor ax, ax
    mov [rd_pos], ax
    call rd_card            ; the card rises one line
    mov bx, 9
    call wait_ticks         ; 0.5 s
    call rd_lampon
    mov bx, 9
    call wait_ticks
    call rd_lampoff
    mov bx, 9
    call wait_ticks
    call rd_lampon          ; red until the load is complete
    call rd_wshow
    mov si, leg_rd2
    cmp byte [rd_b], 0
    je .lp
    call rd_bleg            ; s36: B: F1 / F10
    jmp .ls
.lp:
    call rd_leg
.ls:
    mov byte [rd_state], 1
    jmp rd_flush

rd_wshow:                   ; s36: the display while the card is set (P / I or B)
    mov si, rd_wait_text
    cmp byte [rd_b], 0
    je .s
    mov si, rd_bwait_text
.s:
    jmp disp_show

rd_bleg:                    ; s36: B card set: "[F1]  Go to Table" / "[F10] Go to DOS"
    call leg_clear
    mov di, (8 * 80 + 44) * 2
    mov si, leg_rd1
    call leg_put
    mov di, (10 * 80 + 44) * 2
    mov si, leg_rdb
    mov cx, 5
    jmp leg_putn

rd_leg:                     ; SI = the second legend; the first is always "F1 Go to Table"
    push si
    call leg_clear
    mov di, (8 * 80 + 44) * 2
    mov si, leg_rd1
    call leg_put
    pop si
    mov di, (10 * 80 + 44) * 2
    jmp leg_put

rd_key:                     ; AH = scan code (waiting or done)
    cmp byte [rd_msg], 0
    je .k
    mov byte [rd_msg], 0
    push ax
    cmp byte [rd_state], 1
    jne .d3
    call rd_wshow
    jmp .rs
.d3:
    call rd_donescr
.rs:
    pop ax
.k:
    cmp ah, 0x3B            ; F1
    je rd_back
    cmp ah, 0x01            ; ESC
    je rd_back
    cmp byte [rd_state], 1
    jne .s3
    cmp byte [rd_b], 0      ; s36: B: F4 / F5 only give a hint (cload in BASIC)
    je .pk
    cmp ah, 0x3E
    je .bh
    cmp ah, 0x3F
    jne .r
.bh:
    mov si, msg_bset
    jmp .say
.pk:
    cmp ah, 0x3E            ; s34: F4 (was F2)
    jne .f3
    jmp rd_load
.f3:
    cmp ah, 0x3F            ; s34: F5 before the load: a hint
    jne .r
    mov si, msg_notloaded
    jmp .say
.s3:
    cmp ah, 0x3F            ; s34: F5: Run (was F3)
    jne .r
    jmp rd_run
.say:
    call disp_show
    mov byte [rd_msg], 1
.r:
    ret

rd_back:                    ; Go to Table
    call rd_lampoff
    call rd_thin
    call card_clear
    call tbl_thick
    mov byte [focus], 1
    mov byte [rd_state], 0
    mov byte [rd_b], 0
    call tbl_show
    call tbl_legend
    call tbl_istx           ; s36: B (Tx Mode): the text and its card again
    jne .h
    call tx_setlim          ; s37: (chtype may have changed the kind)
    call tx_blink_reset
    jmp tx_refresh
.h:
    jmp tbl_draw

rd_frac:                    ; AX = value, CX = factor -> AX = value * factor / rd_T
    mul cx
    div word [rd_T]
    ret

rd_load:                    ; F4
    mov byte [rd_state], 2
    mov bx, 9               ; the reader and the computer take 0.5 s to start
    call wait_ticks
    call leg_clear
    mov si, rd_load_text
    call disp_show
    mov ax, [rd_ts]
    mov di, (4 * 80 + 31) * 2
    call rd_dec3
    xor ax, ax
    mov [rd_prev], ax
    xor ah, ah
    int 0x1A
    mov [rd_t0], dx
.tick:
    xor ah, ah
    int 0x1A
    mov [rd_last], dx
    mov ax, dx
    sub ax, [rd_t0]
    cmp ax, [rd_T]
    jbe .ok
    mov ax, [rd_T]
.ok:
    mov [rd_e], ax
    mov cx, [rd_l]
    call rd_frac            ; the tape: constant speed, the whole card is taken in at T
    mov [rd_pos], ax
    call rd_card
    call rd_status
    mov ax, [rd_e]
    cmp ax, [rd_T]
    jae .fin
.w:
    xor ah, ah
    int 0x1A
    cmp dx, [rd_last]
    je .w
    jmp .tick
.fin:
    mov bx, 9               ; 100 % stays a moment
    call wait_ticks
    call rd_lampoff
    call rd_doneadd         ; the load screen stays, 2 lines below it
    mov si, leg_rd3
    call rd_leg
    mov byte [rd_state], 3
    jmp rd_flush

rd_prev         dw 0
rd_byte         dw 0        ; bytes the load has reached (SECTOR / ADDRESS)

qrun:                       ; Ctrl+R (hidden, Manual only): the selected drawer, if P / I, is read from the
                            ;   disk and run, without the card. Works in the cabinet, Hx Mode (browse) and
                            ;   the CardReader (set / loaded); not in Hx edit, a Y/N question, Jump, panels, DOS.
                            ;   Back: the cabinet when it came from the cabinet, else the table (run_from).
    mov al, [focus]
    or al, al
    jnz .t
    cmp byte [cab_conf], 0  ; cabinet: not during the delete question
    jne .no
    mov byte [tbl_cur], 0   ; (the table row is not used: the cabinet comes back)
    mov byte [tbl_cur + 1], 0
    jmp .ok
.t:
    cmp al, 1
    jne .r
    call tbl_istx           ; table: Hx Mode, browse only (s36: not T / B)
    je .no
    cmp byte [tbl_conf], 0
    jne .no
    cmp byte [tbl_jump], 0
    jne .no
    cmp byte [tbl_mode], 0
    jne .no
    jmp .ok
.r:
    cmp al, 3               ; CardReader: set or loaded
    jne .no
    cmp byte [rd_state], 1
    je .ok
    cmp byte [rd_state], 3
    jne .no
.ok:
    mov bl, [cab_sel]
    call cab_label_read
    mov al, [sector_buf + 12]
    cmp al, 1
    je .k
    cmp al, 3
    jne .no                 ; T / empty: nothing
.k:
    mov [tbl_kind], al      ; rd_run: P = mode 03h, I = the screen stays
    mov ax, [sector_buf + 13]       ; sectors = ceil(size / 512), at most 127
    cmp word [sector_buf + 15], 0
    jne .max
    add ax, 511
    jc .max
    mov cl, 9
    shr ax, cl
    cmp ax, 127
    jbe .n
.max:
    mov ax, 127
.n:
    mov [qr_n], al
    xor al, al
.ld:
    cmp al, [qr_n]
    jae .go
    push ax
    call rd_rsec            ; sector AL of the drawer -> WORK_SEG
    pop ax
    inc al
    jmp .ld
.go:
.rel:                       ; s33: wait until Ctrl (from Ctrl+R) is released. The release must reach the
    push ds                 ;   BIOS now: once the program owns INT 9, the BIOS would think Ctrl is still down
    mov ax, 0x0040
    mov ds, ax
    mov al, [0x0017]
    pop ds
    test al, 0x04
    jnz .rel
    mov al, [focus]         ; 0 = back to the cabinet, else the table
    or al, al
    jz .f
    mov al, 1
.f:
    mov [run_from], al
    jmp rd_go
.no:
    ret

qr_n            db 0        ; Ctrl+R: sectors to read
run_from        db 1        ; Run: 0 = back to the cabinet (Ctrl+R there), 1 = back to the table

rd_run:                     ; F5 after the load. The program ends with INT 20h (back to TKx86, rd_ret)
    mov byte [run_from], 1  ;   or JMP FFFF:0000 (restart). Ctrl+Break: back too (INT 1Bh)
rd_go:                      ; (Ctrl+R comes in here)
    call led_uninstall
    mov ax, [tbl_cur]       ; the table row to come back to
    mov [run_cur], ax
    cmp byte [tbl_kind], 3  ; I (Internal): the TKx86 screen stays
    je .keep
    mov ax, 0x0003          ; P: mode 03h: font, palette, blink, cursor, screen back to standard
    int 0x10
.keep:
    call rd_flush           ; the F5 does not reach the program
    in al, 0x21             ; PIC mask, as it is now
    mov [run_pic], al
    push ds                 ; the IVT (0000:0000-03FF) -> run_ivt
    push es
    push cs
    pop es
    xor si, si
    mov ds, si
    mov di, run_ivt
    mov cx, 512
    cld
    rep movsw
    cli                     ; INT 20h -> rd_ret, INT 1Bh (Ctrl+Break) -> rd_brk
    mov word [0x20 * 4], rd_ret
    mov [0x20 * 4 + 2], cs
    mov word [0x1B * 4], rd_brk
    mov [0x1B * 4 + 2], cs
    sti
    mov ax, 0x0040          ; the Ctrl+Break flag off
    mov ds, ax
    and byte [0x0071], 0x7F
    pop es
    pop ds
    call rd_sum             ; the checksum of TKx86 (0100 .. bss_end), kept outside that area
    mov [run_sum], ax
    mov ax, WORK_SEG
    cli
    mov ss, ax              ; stack at the top of 5000 (first push -> 5000:FFFE,
    xor sp, sp              ;   above the program: at most 65,024 bytes)
    sti
    mov ds, ax              ; CS = DS = ES = SS = 5000
    mov es, ax
    push ax
    xor ax, ax
    push ax
    retf                    ; -> 5000:0000

rd_sum:                     ; AX = checksum of 1000:0100 .. bss_end (DS = CS). Uses CX, SI
    mov si, 0x0100
    mov cx, bss_end
    sub cx, si
    shr cx, 1
    xor ax, ax
    cld
.l:
    rol ax, 1
    add ax, [si]
    inc si
    inc si
    loop .l
    ret

rd_brk:                     ; INT 1Bh (Ctrl+Break), called from the keyboard interrupt: EOI first
    mov al, 0x20
    out 0x20, al
rd_ret:                     ; INT 20h: the program is done. Nothing of the program's stack is used
    cli
    mov ax, cs
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0xFFFE
    cld
    call rd_sum             ; TKx86 as it was?
    cmp ax, [run_sum]
    jne rd_broken
    xor di, di              ; the IVT back as before Run
    mov es, di
    mov si, run_ivt
    mov cx, 512
    rep movsw
    mov al, 0x36            ; timer 0 back to the standard 18.2 / s
    out 0x43, al
    xor al, al
    out 0x40, al
    out 0x40, al
    mov al, [run_pic]
    out 0x21, al
    ; --- s33: after a program: PIC / 8042 / speaker / BIOS keyboard state clean-up ---
    mov cx, 8               ; PIC: EOI for every IRQ still "in service"
.eoi:
    mov al, 0x0B            ; OCW3: read the in-service register
    out 0x20, al
    in al, 0x20
    or al, al
    jz .eoid
    mov al, 0x20            ; non-specific EOI
    out 0x20, al
    loop .eoi
.eoid:
    mov al, 0x0A            ; OCW3: back to reading IRR (the usual)
    out 0x20, al
    mov cx, 16              ; 8042: bytes left in the output buffer are thrown away
.kb:
    in al, 0x64
    test al, 1
    jz .kbd
    in al, 0x60
    loop .kb
.kbd:
    mov cx, 0xFFFF          ; 8042: wait until it can take a command, then keyboard on (AEh)
.ib:
    in al, 0x64
    test al, 2
    jz .ibd
    loop .ib
.ibd:
    mov al, 0xAE
    out 0x64, al
    in al, 0x61             ; PC speaker off (a program may leave it on)
    and al, 0xFC
    out 0x61, al
    push ds                 ; BIOS keyboard state
    mov ax, 0x0040
    mov ds, ax
    and byte [0x0017], 0xF0 ; Shift / Ctrl / Alt off (Caps / Num / Scroll / Insert stay)
    mov byte [0x0018], 0
    and byte [0x0096], 0xF0 ; E0 / E1 prefix, right Ctrl / Alt off
    mov ax, [0x001A]        ; key buffer empty (tail = head)
    mov [0x001C], ax
    pop ds
    sti
    push ds
    mov ax, 0x0040          ; the Ctrl+Break flag off
    mov ds, ax
    and byte [0x0071], 0x7F
    pop ds
    call scr_init           ; mode, fonts, colours, the whole screen (ES = VRAM)
    mov word [es:LAMP_OFS], (ATTR_PWR << 8) | CH_PWR
    mov byte [rd_state], 0
    cmp byte [run_from], 0
    jne .tbl
    mov al, [cab_no]        ; Ctrl+R in the cabinet: back to the cabinet, the same drawer
    add al, '0'
    mov ah, ATTR_EDIT
    mov [es:CAB_TITLE_OFS], ax
    mov byte [focus], 0
    call cab_open
    jmp .end
.tbl:
    call cab_refresh        ; cabinet number + list
    call tbl_thick
    mov byte [rd_state], 0
    mov byte [focus], 1
    mov bl, [cab_sel]       ; the table of the drawer, read again from the disk
    call cab_label_read
    call tbl_open
    mov ax, [run_cur]       ; the row before Run
    cmp ax, [tbl_rows]
    jb .c
    xor ax, ax
.c:
    mov [tbl_cur], ax
    call tbl_draw
.end:
    call rd_flush
    call led_install
    jmp main_loop

rd_broken:                  ; the program changed TKx86: say so, any key restarts the PC
    sti
    mov ax, 0x0003
    int 0x10
    mov ah, 0x01            ; hide cursor
    mov cx, 0x2607
    int 0x10
    mov ax, VRAM_SEG
    mov es, ax
    mov si, s_broken
    mov di, (11 * 80 + 20) * 2
    call put_text
    mov si, s_brokn2
    mov di, (13 * 80 + 20) * 2
    call put_text
    cli                     ; the keyboard is read by the ports (the IVT may be broken)
.f:
    in al, 0x64             ; old bytes away
    test al, 1
    jz .w
    in al, 0x60
    jmp .f
.w:
    in al, 0x64
    test al, 1
    jz .w
    in al, 0x60
    test al, 0x80           ; a key pressed (not released)
    jnz .w
    jmp 0xFFFF:0x0000

s_broken        db "TKx86 was changed by the program", 0
s_brokn2        db "Press any key to restart", 0

rd_donescr:                 ; the whole done screen again (after a message)
    mov si, rd_load_text
    call disp_show
    mov ax, [rd_ts]
    mov di, (4 * 80 + 31) * 2
    call rd_dec3
    call rd_status
rd_doneadd:                 ; "Load Completed" / "Start Program  [F5]" under the bar
    mov di, (9 * 80 + 15) * 2
    mov si, rd_done1
    mov ah, ATTR_CRT
    call put_text_a
    mov di, (10 * 80 + 15) * 2
    mov si, rd_done2
    mov ah, ATTR_CRT
    jmp put_text_a

rd_status:                  ; numbers for the elapsed time rd_e; reads the sectors passed
    mov ax, [rd_e]          ; LED: the byte the load has reached (rd_e * rd_len / rd_T)
    mov cx, [rd_len]
    call rd_frac
    cmp ax, [rd_len]
    jb .lb
    mov ax, [rd_len]
    dec ax
.lb:
    mov si, ax
    call tx_peek
    mov dl, al
    mov ax, si
    call led_set
    mov ax, [rd_e]
    mov cx, [rd_ts]
    call rd_frac
    mov [rd_done], ax
.rd:                        ; read the sectors rd_prev .. done-1
    mov ax, [rd_prev]
    cmp ax, [rd_done]
    jae .rdone
    call rd_rsec
    inc word [rd_prev]
    jmp .rd
.rdone:                     ; the numbers follow the byte the load has reached (also a 1-sector program moves)
    mov ax, [rd_e]          ; bytes = rd_e * rd_len / rd_T (0 .. rd_len)
    mov cx, [rd_len]
    call rd_frac
    mov [rd_byte], ax
    mov cl, 9               ; SECTOR = the sector being read = bytes / 512 + 1, at most rd_ts
    shr ax, cl
    inc ax
    cmp ax, [rd_ts]
    jbe .sn
    mov ax, [rd_ts]
.sn:
    mov di, (4 * 80 + 25) * 2
    call rd_dec3
    mov ax, [rd_byte]       ; ADDRESS = 5000:bytes
    mov di, (5 * 80 + 30) * 2
    push ax
    mov al, ah
    call rd_hex8
    pop ax
    call rd_hex8
    mov ax, [rd_e]          ; percent
    mov cx, 100
    call rd_frac
    mov di, (7 * 80 + 34) * 2           ; "] 29%" (digits from the left)
    push di
    xor dx, dx
    call put_dec32
    mov al, '%'
    mov ah, ATTR_CRT
    stosw
    pop bx
.pc:
    mov byte [es:bx + 1], ATTR_CRT
    add bx, 2
    cmp bx, di
    jb .pc
    mov ax, [rd_e]          ; bar: 16 cells
    mov cx, 16
    call rd_frac
    mov bl, al
    xor bh, bh
    mov cx, 16
    mov di, (7 * 80 + 16) * 2
    mov ah, ATTR_CRT
.b:
    mov al, 0xB0
    cmp bh, bl
    jae .e
    mov al, 0xDB
.e:
    stosw
    inc bh
    loop .b
    ret

rd_rsec:                    ; AL = sector index: disk -> WORK_SEG
    mov bl, al
    mov al, [cab_no]
    mov dl, 10
    mul dl
    add al, [cab_sel]
    add al, 2
    mov ah, al
    mov al, bl
    call disk_read
    mov al, bl
    xor ah, ah
    mov cl, 5
    shl ax, cl
    add ax, WORK_SEG
    push es
    mov es, ax
    mov si, sector_buf
    xor di, di
    mov cx, 256
    cld
    rep movsw
    pop es
    ret

rd_dec3:                    ; AX = 0-999 -> 3 digits (zero padded) at ES:DI, green
    mov cl, 100
    div cl
    mov dl, ah
    add al, '0'
    mov ah, ATTR_CRT
    stosw
    mov al, dl
    xor ah, ah
    mov cl, 10
    div cl
    mov dl, ah
    add al, '0'
    mov ah, ATTR_CRT
    stosw
    mov al, dl
    add al, '0'
    mov ah, ATTR_CRT
    stosw
    ret

rd_hex8:                    ; AL = byte -> 2 hex digits at ES:DI, green
    push ax
    mov cl, 4
    shr al, cl
    call rd_nib
    pop ax
rd_nib:
    and al, 0x0F
    add al, '0'
    cmp al, '9'
    jbe .d
    add al, 7
.d:
    mov ah, ATTR_CRT
    stosw
    ret

rd_card:                    ; the tape: top line = tape line rd_pos, 23 lines (rows 2-24). ES = VRAM
    cld
    xor bl, bl              ; BL = line 0-22
.ln:
    mov al, bl
    xor ah, ah
    add ax, 2
    mov cl, 80
    mul cl
    add ax, CARD_COL0
    shl ax, 1
    mov di, ax
    mov al, bl
    xor ah, ah
    add ax, [rd_pos]        ; AX = tape line
    mov dx, [rd_lt]
    cmp ax, dx
    jb .data
    add dx, 3
    cmp ax, dx
    jb .paper
    mov ax, (ATTR_DEFAULT << 8) | ' '   ; no paper
    jmp .fill
.paper:
    mov ax, (ATTR_PAPER << 8) | ' '     ; blank paper
.fill:
    mov cx, 8
    rep stosw
    jmp .next
.data:
    mov si, ax
    call tx_peek            ; AL = byte of the program
    mov bh, al
    mov cx, 8
.bit:
    shl bh, 1
    jc .one
    mov ax, (ATTR_PAPER << 8) | ' '
    jmp .put
.one:
    mov ax, (ATTR_PAPER << 8) | CH_HOLE
.put:
    stosw
    loop .bit
.next:
    inc bl
    cmp bl, 23
    jb .ln
    ret

; ---- s36: BASIC cload / csave: the card goes in / comes out (no key works meanwhile)

rd_cload_anim:              ; the B card set (rd_params done at rd_open) is taken in; the lamp goes off
    mov bx, 9               ; the reader takes 0.5 s to start
    call wait_ticks
    xor ah, ah
    int 0x1A
    mov [rd_t0], dx
.tick:
    xor ah, ah
    int 0x1A
    mov [rd_last], dx
    mov ax, dx
    sub ax, [rd_t0]
    cmp ax, [rd_T]
    jbe .ok
    mov ax, [rd_T]
.ok:
    mov [rd_e], ax
    mov cx, [rd_l]
    call rd_frac            ; the same speed as Start Loading
    mov [rd_pos], ax
    call rd_card
    cmp word [rd_len], 0    ; LED: the byte the card has reached
    je .nl
    mov ax, [rd_e]
    mov cx, [rd_len]
    call rd_frac
    cmp ax, [rd_len]
    jb .lb
    mov ax, [rd_len]
    dec ax
.lb:
    mov si, ax
    call tx_peek
    mov dl, al
    mov ax, si
    call led_set
.nl:
    mov ax, [rd_e]
    cmp ax, [rd_T]
    jae .fin
.w:
    xor ah, ah
    int 0x1A
    cmp dx, [rd_last]
    je .w
    jmp .tick
.fin:
    mov bx, 9
    call wait_ticks
    call rd_lampoff
    mov byte [rd_state], 0  ; no card now
    mov byte [rd_b], 0
    ret

; csave: the strip under the reader, from the top: the new card coming out (its last lines first),
; 2 lines of gap, the old card (if one was set) pushed down. cs_p = lines out (0 .. cs_P).
cs_P            dw 0        ; lines to come out: the new card (cs_lt + 3) + the gap (2 with an old card)
cs_p            dw 0
cs_lt           dw 0        ; new card: lines with bytes (min(size, 42)), then 3 blank paper lines
cs_old          db 0        ; 1 = an old card is set
cs_olt          dw 0        ; old card: lines with bytes (its bytes are in cs_obuf)
cs_drop         dw 0        ; 1 = everything one line lower (the last click)
cs_T            dw 0
cs_obuf         times 42 db 0

rd_csave_anim:              ; the new text is at WORK_SEG (tx_size). cs_old / cs_olt / cs_obuf are set
    mov ax, [tx_size]
    cmp ax, 42
    jbe .lt
    mov ax, 42
.lt:
    mov [cs_lt], ax
    add ax, 3
    cmp byte [cs_old], 0
    je .g
    add ax, 2               ; the gap
.g:
    mov [cs_P], ax
    shl ax, 1               ; 1 line per 2 ticks, at least 1 s
    cmp ax, 18
    jae .t
    mov ax, 18
.t:
    mov [cs_T], ax
    xor ax, ax
    mov [cs_p], ax
    mov [cs_drop], ax
    call rd_lampon
    cmp byte [cs_old], 0
    jne .od
    call card_clear         ; no card set: the area is empty first
    jmp .st
.od:
    mov bx, 9               ; the old card goes down one line (click)
    call wait_ticks
    call cs_draw
.st:
    mov bx, 9
    call wait_ticks
    xor ah, ah
    int 0x1A
    mov [rd_t0], dx
.tick:
    xor ah, ah
    int 0x1A
    mov [rd_last], dx
    mov ax, dx
    sub ax, [rd_t0]
    cmp ax, [cs_T]
    jbe .ok
    mov ax, [cs_T]
.ok:
    mov [rd_e], ax
    mul word [cs_P]
    div word [cs_T]
    mov [cs_p], ax
    call cs_draw
    mov ax, [rd_e]
    cmp ax, [cs_T]
    jae .fin
.w:
    xor ah, ah
    int 0x1A
    cmp dx, [rd_last]
    je .w
    jmp .tick
.fin:
    mov bx, 9
    call wait_ticks
    mov word [cs_drop], 1   ; all out: one line down (click), the lamp goes off
    call cs_draw
    mov bx, 9
    call wait_ticks
    call rd_lampoff
    mov byte [rd_state], 0  ; the card is not set
    mov byte [rd_b], 0
    ret

cs_draw:                    ; the strip -> rows 2-24, cols 2-9. ES = VRAM
    cld
    xor bl, bl              ; BL = line 0-22
.ln:
    mov al, bl
    xor ah, ah
    add ax, 2
    mov cl, 80
    mul cl
    add ax, CARD_COL0
    shl ax, 1
    mov di, ax
    mov al, bl
    xor ah, ah
    sub ax, [cs_drop]       ; AX = k (place in the strip)
    js .black
    mov dx, ax
    cmp dx, [cs_p]
    jae .old
    add ax, [cs_P]          ; out already: new card line = cs_P - cs_p + k
    sub ax, [cs_p]
    cmp ax, [cs_lt]
    jb .nb
    sub ax, [cs_lt]
    cmp ax, 3
    jb .paper
    jmp .black              ; the gap
.nb:
    mov si, ax
    call tx_peek
    mov bh, al
    jmp .holes
.old:
    cmp byte [cs_old], 0
    je .black
    mov ax, [cs_p]          ; the old card starts at max(1, cs_p)
    or ax, ax
    jnz .o1
    inc ax
.o1:
    sub dx, ax
    jb .black
    cmp dx, [cs_olt]
    jb .ob
    sub dx, [cs_olt]
    cmp dx, 3
    jb .paper
    jmp .black
.ob:
    mov si, dx
    mov bh, [cs_obuf + si]
    jmp .holes
.paper:
    mov ax, (ATTR_PAPER << 8) | ' '
    jmp .fill
.black:
    mov ax, (ATTR_DEFAULT << 8) | ' '
.fill:
    mov cx, 8
    rep stosw
    jmp .next
.holes:
    mov cx, 8
.bit:
    shl bh, 1
    mov ax, (ATTR_PAPER << 8) | ' '
    jnc .put
    mov al, CH_HOLE
.put:
    stosw
    loop .bit
.next:
    inc bl
    cmp bl, 23
    jb .ln
    ret

rd_wait_text:
    db 0
    db "PunchCard is set", 0
    db 0
    db "Start Loading  [F4]", 0
    db 0xFF
rd_load_text:
    db 0
    db "LOADING", 0
    db 0
    db "SECTOR:   000 / 000", 0
    db "ADDRESS:  5000:0000", 0
    db 0
    db "[                ]", 0
    db 0xFF
rd_done1        db "Load Completed", 0
rd_done2        db "Start Program  [F5]", 0
leg_rd1:        db "[F1]  Go to Table", 0
leg_rd2:        db "[F4]  Start Loading", 0
leg_rd3:        db "[F5]  Run Program", 0
leg_rdb:        db "[F10] Go to DOS", 0     ; s36: B card set
rd_bwait_text:                              ; s36: B card set
    db 0
    db "PunchCard is set", 0
    db 0
    db "Type cload in BASIC", 0
    db 0
    db "[F10] DOS", 0x1A, " basic", 0x1A, " cload", 0
    db 0xFF
msg_bset:                                   ; s36: F4 / F5 with a B card
    db 0, 0, 0, 0
    db "    B card is set", 0
    db "    Type cload in BASIC", 0
    db 0xFF
msg_notloaded:
    db 0, 0, 0, 0
    db "    Not loaded yet", 0
    db "    Push [F4]", 0
    db 0xFF

; ===== UNIT: main loop =====
focus           db 0        ; 0 = cabinet, 1 = table, 2 = new-Data panel, 3 = CardReader, 4 = DOS

main_loop:                  ; wait a key, hand it to the unit that has focus. ES = VRAM
    mov ah, 0x01
    int 0x16                ; key waiting? (ZF = 1: none)
    jnz .key
    cmp byte [focus], 4
    je .didle
    cmp byte [focus], 2     ; idle: only the Tx / panel cursor needs the time (blink)
    je .pidle
    cmp byte [focus], 0
    je .cidle
    cmp byte [focus], 1
    jne main_loop
    call tbl_idle
    jmp main_loop
.cidle:
    call cab_idle
    jmp main_loop
.pidle:
    call pn_blink_poll
    jmp main_loop
.didle:
    call dos_blink_poll
    jmp main_loop
.key:
    xor ah, ah
    int 0x16                ; AH = scan code, AL = ASCII (0 / E0 for arrow keys)
    call led_key            ; a key: the idle time starts again
    cmp ax, 0x1312          ; Ctrl+R (hidden): Run the selected P / I drawer at once
    jne .nr
    call qrun
    jmp main_loop
.nr:
    cmp ax, 0x3002          ; s37: Ctrl+B (hidden): straight to BASIC
    jne .nb
    call dos_ctrlb
    jmp main_loop
.nb:
    cmp ah, 0x44            ; F10: DOS (unit dos decides whether it opens)
    jne .nf
    call dos_f10
    jmp main_loop
.nf:
    cmp byte [focus], 0
    jne .table
    cmp ah, 0x01            ; ESC
    jne .ck
    cmp byte [cab_conf], 0  ; (during the delete question ESC = No)
    jne .ck
    call cab_esc            ; s37: ESC on the cabinet: "Safe to switch off PC"
    jmp main_loop
.ck:
    call cab_key
    jmp main_loop
.table:
    cmp byte [focus], 4
    je .dos
    cmp byte [focus], 2
    je .panel
    cmp byte [focus], 3
    je .reader
    call tbl_key
    jmp main_loop
.reader:
    call rd_key
    jmp main_loop
.panel:
    call pn_key
    jmp main_loop
.dos:
    call dos_key
    jmp main_loop

; ===== UNIT: table (ここだけ変更可) =====
; Hx Mode line (33 chars from col 15):  "> 00000│  07 03 82 89 0F BB B0 0A"
; 10 lines (screen rows 14-23, row 13 blank). The cursor line is the 6th (index 5);
; the data scrolls under it. Lines before the first / after the last row are blank.
; Drawer body (255 sectors) is loaded to WORK_SEG:0000 (= 5000:0000) on Enter.
; P drawers are shown in Hx Mode, T drawers in Tx Mode (unit: text). Empty drawers cannot be opened.
; s36: B drawers (kind 4, BASIC text) are Tx Mode too (tbl_istx). B: "[F4]  Set PunchCard" in the legend.
;
; Hx editing: two states (tbl_mode).
;   browse (0): Up/Down scroll. The first byte of the cursor line is blue (= blue line of
;               the card). Left / Right enter edit mode (Right: first byte, Left: last byte).
;               F1 / Tab leave the table (s37: ESC does nothing).
;   edit   (1): the cursor line works on a copy (edit_buf); the other 7 bytes turn yellow and
;               the selected byte is inverse (gray background, blue). Left / Right move the
;               selection (stop at both ends; the card follows). 0-9 A-F (a-f too) shift in a
;               digit calculator-style (00 -> 3 = 03 -> A = 3A -> 1 = A1). Enter writes the
;               row back to RAM and returns to browse mode. ESC drops the copy and returns
;               to browse mode. Up/Down and every other key are ignored.
;   The card shows the saved bytes only (it changes on Enter).
WORK_SEG        equ 0x5000
TBL_TITLE_OFS   equ (12 * 80 + 16) * 2      ; "[ Table Hx Mode ]" = 17 cells
TBL_LINE_ROW    equ 14
TBL_LINE_COL    equ 14                      ; inner left edge (text starts 1 cell later)
TBL_CURSOR      equ 5
TBL_BYTE0_CELL  equ 11                      ; first hex digit of a line (cell 0 = left margin)
ATTR_MARK       equ 0x09    ; bright blue on black (first byte of the cursor line, browse mode)
ATTR_EDIT       equ 0x0E    ; yellow on black (edit mode: bytes that are not selected)
ATTR_SEL        equ 0x71    ; blue on gray (selected byte; same as the blue hole of the card)

tbl_rows        dw 0        ; number of 8-byte rows in the open drawer (0 = nothing shown)
tbl_cur         dw 0        ; row under the cursor
tbl_mode        db 0        ; 0 = browse, 1 = edit
tbl_pos         db 0        ; selected byte 0-7 (always 0 in browse mode)
tbl_kind        db 0        ; kind of the open drawer: 1 = P / 3 = I (Hx Mode), 2 = T / 4 = B (Tx Mode)
tbl_conf        db 0        ; 1 = the Hx delete question is on the display (Y / N / ESC only)
tbl_jump        db 0        ; 1 = the Jump input is open (Hex digits / Enter / ESC only)
jmp_lo          dw 0        ; the typed address, 5 hex digits: jmp_hi (1 digit) + jmp_lo (4 digits)
jmp_hi          db 0
jmp_n           db 0        ; digits typed (0-5); the rest shows "_"
tbl_msg         db 0        ; 1 = a message is on the display (it goes after about 1 s or at the next key)
tbl_mtick       dw 0        ; timer tick when the message came
HX_MAXROWS      equ 8128    ; 127 sectors x 512 / 8 = 65,024 bytes (the last 512 bytes of a 64 KB segment: stack)

tbl_istx:                   ; s36: ZF = 1 when the open Data is shown in Tx Mode (T or B). Keeps registers
    cmp byte [tbl_kind], 2
    je .r
    cmp byte [tbl_kind], 4
.r:
    ret

tbl_key:                    ; AH = scan code, AL = ASCII (digits only matter in edit mode)
    cmp byte [tbl_msg], 0   ; a message is on the display: it goes, the text comes back
    je .nm
    push ax
    call tbl_show
    pop ax
.nm:
    call tbl_istx
    je tx_key               ; Tx Mode has its own keys (unit: text)
    cmp byte [tbl_conf], 0
    je .nc
    jmp hx_confkey
.nc:
    cmp byte [tbl_jump], 0
    je .nj
    jmp hx_jumpkey
.nj:
    cmp byte [tbl_mode], 0
    jne .edit
    cmp ah, 0x50            ; down
    je .down
    cmp ah, 0x48            ; up
    je .up
    cmp ah, 0x4D            ; right: edit mode, from the first byte
    je .right
    cmp ah, 0x4B            ; left: edit mode, from the last byte
    je .left
    cmp al, 0x01            ; Ctrl+A: add a line
    jne .n1
    jmp hx_add
.n1:
    cmp al, 0x04            ; Ctrl+D: delete the last line (asks first)
    jne .n2
    jmp hx_del
.n2:
    cmp al, 0x0A            ; Ctrl+J: jump to an address
    jne .n3
    cmp ah, 0x24
    jne .n3
    jmp hx_jump
.n3:
    cmp ah, 0x3D            ; s34: F3: Set PunchCard in CardReader
    jne .n4
    jmp rd_open
.n4:
    cmp ah, 0x3B            ; s34: F1 / Tab: back to the cabinet (everything is saved already)
    je .leave
    cmp ah, 0x0F            ; s37: ESC does nothing here
    jne .ret
.leave:
    call tbl_thin
    call cab_open
    mov byte [focus], 0
.ret:
    ret
.right:
    xor al, al              ; AL = start byte
    jmp .enter_edit
.left:
    mov al, 7
.enter_edit:
    cmp word [tbl_rows], 0
    je .ret                 ; nothing shown (T drawer): no editing
    mov [tbl_pos], al
    mov byte [tbl_mode], 1
    mov ax, [tbl_cur]
    call tbl_getrow         ; rowbuf = the cursor row -> edit_buf (the working copy)
    push es
    push ds
    pop es
    mov si, rowbuf
    mov di, edit_buf
    mov cx, 8
    cld
    rep movsb
    pop es
    jmp tbl_draw
.edit:
    call hex_val            ; BL = 0-15 if AL is a hex digit (CF = 0); AH is kept
    jnc .digit
    cmp ah, 0x4D            ; right
    je .eright
    cmp ah, 0x4B            ; left
    je .eleft
    cmp ah, 0x1C            ; Enter
    je .esave
    cmp ah, 0x01            ; ESC
    je .ecancel
    ret                     ; Up / Down / everything else: ignored in edit mode
.digit:                     ; shift the digit in: byte = (byte << 4) | digit
    mov al, [tbl_pos]
    xor ah, ah
    mov si, ax
    mov al, [edit_buf + si]
    mov cl, 4
    shl al, cl
    or al, bl
    mov [edit_buf + si], al
    jmp tbl_draw
.eright:
    cmp byte [tbl_pos], 7
    jae .ret
    inc byte [tbl_pos]
    jmp tbl_draw
.eleft:
    cmp byte [tbl_pos], 0
    je .ret
    dec byte [tbl_pos]
    jmp tbl_draw
.esave:                     ; RAM and disk (the sector of this row)
    mov ax, [tbl_cur]
    call tbl_putrow
    mov ax, [tbl_cur]
    mov cl, 6               ; 64 rows per sector
    shr ax, cl
    call tbl_wsec
    mov si, msg_saved
    jnc .ok
    mov si, msg_werr
.ok:
    push si
    call .ecancel
    pop si
    jmp tbl_say
.ecancel:
    mov byte [tbl_mode], 0
    mov byte [tbl_pos], 0
    jmp tbl_draw
.down:                      ; stop at the last row
    mov ax, [tbl_cur]
    inc ax
    cmp ax, [tbl_rows]
    jae .ret
    mov [tbl_cur], ax
    jmp tbl_draw
.up:                        ; stop at the first row
    mov ax, [tbl_cur]
    or ax, ax
    jz .ret
    dec ax
    mov [tbl_cur], ax
    jmp tbl_draw

tbl_open:                   ; the label of the selected drawer is in sector_buf
    mov si, msg_tbl_blank
    call tbl_clear
    mov word [tbl_rows], 0
    mov word [tbl_cur], 0
    mov word [tx_cur], 0    ; s37: (tbl_show of Tx Mode reads it)
    mov byte [tbl_mode], 0
    mov byte [tbl_pos], 0
    mov byte [tbl_conf], 0
    mov byte [tbl_msg], 0
    mov al, [sector_buf + 12]
    mov [tbl_kind], al
    mov ax, [sector_buf + 13]       ; Tx size, limit TX_MAX (65,024 bytes)
    cmp word [sector_buf + 15], 0
    je .sz
    mov ax, 0xFFFF
.sz:
    cmp ax, TX_MAX
    jbe .sz2
    mov ax, TX_MAX
.sz2:
    mov [tx_size], ax
    cmp byte [tbl_kind], 1
    je .go
    cmp byte [tbl_kind], 3  ; I: the same as P (Hx Mode)
    je .go
    cmp byte [tbl_kind], 4  ; s36: B: the same as T (Tx Mode)
    je .go
    cmp byte [tbl_kind], 2
    jne .ret                ; empty drawer: nothing to show
.go:
    mov ax, [sector_buf + 13]       ; rows = ceil(size / 8)
    mov dx, [sector_buf + 15]
    add ax, 7
    adc dx, 0
    mov cx, 3
.sh:
    shr dx, 1
    rcr ax, 1
    loop .sh
    mov [tbl_rows], ax
    mov ax, [sector_buf + 13]       ; sectors = ceil(size / 512)
    mov dx, [sector_buf + 15]
    add ax, 511
    adc dx, 0
    mov cl, 9
    shr ax, cl
    mov cl, 7
    shl dx, cl
    or ax, dx
    mov cx, ax
    call tbl_istx
    jne .nc
    cmp cx, 127             ; T / B: at most 127 sectors
    jbe .nc
    mov cx, 127
.nc:
    mov al, [cab_no]        ; BH = drawer + 2 (high byte of the LBA)
    mov dl, 10
    mul dl
    add al, [cab_sel]
    add al, 2
    mov bh, al
    xor bl, bl              ; BL = sector index
    jcxz .loaded
.ld:
    push cx
    mov ah, bh
    mov al, bl
    call disk_read          ; sector -> sector_buf
    mov al, bl              ; copy to WORK_SEG + index*32 paragraphs (= 512 bytes each)
    xor ah, ah
    mov cl, 5
    shl ax, cl
    add ax, WORK_SEG
    push es
    mov es, ax
    mov si, sector_buf
    xor di, di
    mov cx, 256
    cld
    rep movsw
    pop es
    mov al, bl
    call led_sec            ; LED: the sector just read
    pop cx
    inc bl
    loop .ld
.loaded:
    call tbl_show
    call tbl_legend
    call tbl_istx
    je tx_open
    mov si, msg_tbl_hx
    call tbl_title
    call tbl_draw
.ret:
    ret

tbl_show:                   ; the display text of the open Data (also drops a message)
    mov byte [tbl_msg], 0
    mov si, hx_text
    call tbl_istx
    jne .s
    mov si, tx_text
    cmp byte [tbl_kind], 4  ; s36: B
    jne .s
    mov si, tx_btext
.s:
    call disp_show
    call tbl_istx           ; s37: Tx Mode: Line / Col
    jne .r
    jmp tx_pos
.r:
    ret

tbl_legend:                 ; the F-key legend of the open Data
    call leg_clear
    call tbl_istx
    je .tx
    mov di, (8 * 80 + 44) * 2
    mov si, leg_hx1
    call leg_put
    mov di, (10 * 80 + 44) * 2
    mov si, leg_hx3
    jmp leg_put
.tx:
    mov di, (8 * 80 + 44) * 2
    mov si, leg_tx1
    call leg_put
    mov di, (9 * 80 + 44) * 2
    mov si, leg_tx2
    call leg_put
    cmp byte [tbl_kind], 4  ; s36: B: Set PunchCard, on the right of [F2]
    jne .t3
    mov di, (9 * 80 + 59) * 2           ; s37: ends at col 77 like [F1] / [F3]
    mov si, leg_tx4
    call leg_put
.t3:
    mov di, (10 * 80 + 44) * 2
    mov si, leg_tx3
    jmp leg_put

tbl_say:                    ; SI = message block: on the display for about 1 s (or until the next key)
    call disp_show
    mov byte [tbl_msg], 1
    xor ah, ah
    int 0x1A
    mov [tbl_mtick], dx
    ret

tbl_idle:                   ; main loop, nothing pressed: the message timer, the Tx cursor
    cmp byte [tbl_msg], 0
    je .b
    xor ah, ah
    int 0x1A
    mov ax, dx
    sub ax, [tbl_mtick]
    cmp ax, MSG_TICKS
    jb .b
    call tbl_show
.b:
    call tbl_istx
    jne .r
    jmp tx_blink_poll
.r:
    ret

tbl_wsec:                   ; AL = sector index of the open drawer: work RAM -> disk. CF = 1: failed
    call led_sec            ; LED: the sector being written
    mov bl, al
    mov al, [cab_no]
    mov dl, 10
    mul dl
    add al, [cab_sel]
    add al, 2
    mov bh, al              ; BH = drawer + 2
    mov al, bl
    xor ah, ah
    mov cl, 5
    shl ax, cl
    add ax, WORK_SEG
    push ds
    push es
    mov ds, ax
    push cs
    pop es
    xor si, si
    mov di, sector_buf
    mov cx, 256
    cld
    rep movsw
    pop es
    pop ds
    mov ah, bh
    mov al, bl
    jmp disk_write

lbl_setsize:                ; DX:AX = size -> the label of the open drawer (read, change, write). CF = 1: failed
    push ax
    push dx
    mov bl, [cab_sel]
    call cab_label_read
    pop dx
    pop ax
    mov [sector_buf + 13], ax
    mov [sector_buf + 15], dx
    jmp lbl_write

hx_zero:                    ; edit_buf = 8 zero bytes
    push es
    push ds
    pop es
    mov di, edit_buf
    xor ax, ax
    mov cx, 4
    cld
    rep stosw
    pop es
    ret

hx_add:                     ; Ctrl+A: one new line (00 x 8) after the last one; the cursor goes there
    cmp word [tbl_rows], HX_MAXROWS
    jb .a
    mov si, msg_full
    jmp tbl_say
.a:
    call hx_zero
    mov ax, [tbl_rows]
    call tbl_putrow
    inc word [tbl_rows]
    mov ax, [tbl_rows]
    dec ax
    mov [tbl_cur], ax
    mov byte [tbl_mode], 1  ; straight into edit mode, first byte (edit_buf = 00 x 8)
    mov byte [tbl_pos], 0
    mov word [hx_okmsg], msg_added
    jmp hx_commit

hx_okmsg        dw msg_saved

hx_commit:                  ; AX = the row whose sector changed: write it + the label size, redraw, hx_okmsg
    mov cl, 6
    shr ax, cl
    call tbl_wsec
    mov si, [hx_okmsg]
    mov word [hx_okmsg], msg_saved
    jnc .ok
    mov si, msg_werr
.ok:
    push si
    mov ax, [tbl_rows]      ; size = rows * 8
    mov dx, ax
    mov cl, 13
    shr dx, cl
    mov cl, 3
    shl ax, cl
    call lbl_setsize
    pop si
    jnc .s
    mov si, msg_werr
.s:
    push si
    call tbl_draw
    pop si
    jmp tbl_say

hx_del:                     ; Ctrl+D: jump to the last line, then ask
    cmp word [tbl_rows], 1
    ja .ask
    mov si, msg_one
    jmp tbl_say
.ask:
    mov ax, [tbl_rows]
    dec ax
    mov [tbl_cur], ax
    call tbl_draw
    mov di, (19 * 80 + 17) * 2 + 1  ; the last line: address and bytes red
    mov cx, 5
.ra:
    mov byte [es:di], ATTR_LED
    add di, 2
    loop .ra
    mov di, (19 * 80 + 25) * 2 + 1
    mov cx, 23
.rb:
    mov byte [es:di], ATTR_LED
    add di, 2
    loop .rb
    mov ax, [tbl_cur]       ; its address = row * 8 (5 hex digits) -> hx_dadr
    mov dx, ax
    mov cl, 13
    shr dx, cl
    mov cl, 3
    shl ax, cl
    mov bx, ax
    mov di, hx_dadr
    mov al, dl
    call hx_nib
    mov cl, 4
    mov al, bh
    shr al, cl
    call hx_nib
    mov al, bh
    call hx_nib
    mov al, bl
    shr al, cl
    call hx_nib
    mov al, bl
    call hx_nib
    mov byte [tbl_conf], 1
    call leg_clear
    mov si, hx_deltext
    jmp disp_show

hx_nib:                     ; AL = 0-15 -> one hex character at [DI]
    and al, 0x0F
    add al, '0'
    cmp al, '9'
    jbe .s
    add al, 7
.s:
    mov [di], al
    inc di
    ret

hx_confkey:                 ; the delete question is open: AL = ASCII
    cmp al, 'Y'
    je .y
    cmp al, 'y'
    je .y
    cmp al, 'N'
    je .n
    cmp al, 'n'
    je .n
    cmp al, 0x1B            ; ESC = No
    jne .ret
.n:
    mov byte [tbl_conf], 0
    call tbl_show
    call tbl_legend
    jmp tbl_draw            ; the red line back to normal
.y:
    mov byte [tbl_conf], 0
    mov word [hx_okmsg], msg_ldel
    call hx_zero
    mov ax, [tbl_rows]
    dec ax
    call tbl_putrow         ; the last line is cleared (RAM)
    mov [tbl_rows], ax      ; (AX = its row = the new number of rows)
    push ax
    dec ax
    mov [tbl_cur], ax
    call tbl_show
    call tbl_legend
    pop ax
    jmp hx_commit
.ret:
    ret

hx_jump:                    ; Ctrl+J: the input line (the blank first line of the table)
    mov byte [tbl_jump], 1
    xor ax, ax
    mov [jmp_lo], ax
    mov [jmp_hi], al
    mov [jmp_n], al
    call leg_clear
    mov si, hx_jtext
    call disp_show
hx_jdraw:                   ; "Jump to:" yellow, the 5 cells gray / blue ("_" = not typed yet)
    mov dl, 5
    sub dl, [jmp_n]         ; DL = cells still "_" (from the left)
    mov di, (13 * 80 + TBL_LINE_COL + 1) * 2
    mov si, s_jump
    mov ah, ATTR_EDIT
    call put_text_a
    mov al, [jmp_hi]
    call hx_jnib
    mov bx, [jmp_lo]
    mov cl, 4
    mov al, bh
    shr al, cl
    call hx_jnib
    mov al, bh
    call hx_jnib
    mov al, bl
    shr al, cl
    call hx_jnib
    mov al, bl
    jmp hx_jnib

hx_jnib:                    ; AL = 0-15 -> a digit cell, gray / blue (DL > 0: "_" instead)
    or dl, dl
    jz .h
    dec dl
    mov al, '_'
    jmp .d
.h:
    and al, 0x0F
    add al, '0'
    cmp al, '9'
    jbe .d
    add al, 7
.d:
    mov ah, ATTR_SEL
    stosw
    ret

hx_jumpkey:                 ; AL = ASCII
    call hex_val
    jnc .digit
    cmp al, 0x08            ; Backspace: the last digit goes (the rest moves right)
    je .bs
    cmp al, 0x0D
    je .go
    cmp al, 0x1B
    je .end
.r:
    ret
.bs:
    cmp byte [jmp_n], 0
    je .r
    dec byte [jmp_n]
    mov ax, [jmp_lo]
    mov cl, 4
    shr ax, cl
    mov dl, [jmp_hi]
    mov cl, 12
    xor dh, dh
    shl dx, cl
    or ax, dx
    mov [jmp_lo], ax
    mov byte [jmp_hi], 0
    jmp hx_jdraw
.digit:                     ; shift the digit in from the right (5 digits: stop)
    cmp byte [jmp_n], 5
    jae .r
    inc byte [jmp_n]
    mov ax, [jmp_lo]
    mov cl, 12
    mov dx, ax
    shr dx, cl
    mov al, [jmp_hi]
    mov cl, 4
    shl al, cl
    or al, dl
    and al, 0x0F
    mov [jmp_hi], al
    mov ax, [jmp_lo]
    shl ax, cl
    or al, bl
    mov [jmp_lo], ax
    jmp hx_jdraw
.go:                        ; row = address / 8, at most the last row ("_" = 0)
    mov ax, [jmp_lo]
    mov dl, [jmp_hi]
    xor dh, dh
    mov cx, 3
.s:
    shr dx, 1
    rcr ax, 1
    loop .s
    mov bx, [tbl_rows]
    dec bx
    or dx, dx
    jnz .c
    cmp ax, bx
    jbe .set
.c:
    mov ax, bx
.set:
    mov [tbl_cur], ax
.end:
    mov byte [tbl_jump], 0
    mov di, (13 * 80 + TBL_LINE_COL) * 2    ; the input line goes
    mov cx, 35
    mov ax, (ATTR_DEFAULT << 8) | ' '
    cld
    rep stosw
    call tbl_show
    call tbl_legend
    jmp tbl_draw

s_jump:         db "Jump to:  ", 0
hx_jtext:
    db 0
    db "Jump to address", 0
    db 0
    db "Input: hex digits (0-F)", 0
    db 0
    db "Jump  [Enter]", 0
    db 0
    db "Cancel  [Esc]", 0
    db 0xFF

hx_text:                    ; the display in Hx Mode
    db 0
    db "Edit a byte:  ", 0x1B, "  or  ", 0x1A, 0
    db "Input: hex digits (0-F)", 0
    db "Save:  [Enter]", 0
    db 0
    db "Jump to:          Ctrl+J", 0
    db "Add line:         Ctrl+A", 0
    db "Delete last line: Ctrl+D", 0
    db 0
    db "Max size: 65,024 bytes", 0
    db 0xFF

tx_text:                    ; the display in Tx Mode (s37: row 3 = Line / Col, tx_pos)
    db 0
    db "Edit Text", 0
    db 0
    db 0
    db 0
    db "Max size: 65,024 bytes", 0
    db 0xFF

tx_btext:                   ; s36: the display in Tx Mode, B
    db 0
    db "Edit BASIC Text", 0
    db 0
    db 0
    db 0
    db "Max size: 16,384 bytes", 0
    db 0xFF

hx_deltext:
    db "WARNING:", 0
    db 0
    db "Data in address "       ; s37: Data (was DATA)
hx_dadr:
    db "00000", 0           ; patched with the address
    db "  will be LOST!", 0
    db 0
    db "Proceed with Delete", 0
    db "  (Y/N)?", 0
    db 0
    db "Press Y for Yes", 0
    db "Press N for No", 0
    db 0xFF

msg_saved:
    db 0, 0, 0, 0
    db "       Data saved", 0     ; s37: saved (was Saved)
    db 0xFF
msg_added:
    db 0, 0, 0, 0
    db "       Line added", 0
    db 0xFF
msg_ldel:
    db 0, 0, 0, 0
    db "      Line deleted", 0
    db 0xFF
msg_full:
    db 0, 0, 0, 0
    db "    Max size reached", 0
    db 0xFF
msg_one:
    db 0, 0, 0, 0
    db " Can't delete the line", 0
    db 0xFF
msg_notsaved:               ; Tx, Esc / Tab with changes not saved
    db 0, 0, 0
    db "     Not saved yet", 0
    db 0
    db "Save & exit  [F1]", 0
    db 0
    db "Exit without saving  [F3]", 0
    db 0xFF
msg_werr:                   ; disk_write failed
    db 0, 0, 0, 0
    db "    Disk write error", 0
    db 0xFF

leg_hx1:        db "[F1]  Go to Cabinet", 0
leg_hx3:        db "[F3]  Set PunchCard in CardReader", 0
leg_tx1:        db "[F1]  Save changes & Go to Cabinet", 0
leg_tx2:        db "[F2]  Save", 0
leg_tx3:        db "[F3]  Go to Cabinet without Saving", 0
leg_tx4:        db "[F4]  Set PunchCard", 0     ; s36: B only

msg_tbl_blank   db "[ Table ]", 0
msg_tbl_info    db "[ Table Data Info ]", 0
msg_tbl_hx      db "[ Table Hx Mode ]", 0
msg_tbl_tx      db "[ Table Tx Mode ]", 0

tbl_title:                  ; SI = "[ Table xxx ]" (any length) -> top border, then the border line again. "xxx" yellow
    mov di, TBL_TITLE_OFS
    mov ah, ATTR_DEFAULT
    cld
.t:
    lodsb
    test al, al
    jz .e
    stosw
    jmp .t
.e:
    push di                 ; the end of the title
    mov al, ' '
    stosw
    mov ax, [es:(12 * 80 + 48) * 2]     ; the border line as it is now (thin or thick, its colour too)
.f:
    cmp di, (12 * 80 + 49) * 2
    jae .y
    stosw
    jmp .f
.y:
    pop cx
    sub cx, TBL_TITLE_OFS + 10 * 2      ; = cells of "xxx" * 2
    jbe .r
    shr cx, 1
    mov di, TBL_TITLE_OFS + 8 * 2 + 1
.c:
    mov byte [es:di], ATTR_EDIT
    add di, 2
    loop .c
.r:
    ret

tbl_clear:                  ; SI = title text. Blank title + rows 13-23 inside the frame + card
    call tbl_title
    call card_clear
    mov di, (13 * 80 + TBL_LINE_COL) * 2
    mov dx, 11
    mov ax, (ATTR_DEFAULT << 8) | ' '
    cld
.r:
    mov cx, 35
    push di
    rep stosw
    pop di
    add di, 160
    dec dx
    jnz .r
    ret

tbl_draw:                   ; draw the 10 lines around tbl_cur. ES = VRAM
    xor bl, bl              ; BL = line 0-9
.ln:
    mov al, bl              ; DI = ((TBL_LINE_ROW + line)*80 + TBL_LINE_COL)*2
    xor ah, ah
    add ax, TBL_LINE_ROW
    mov cl, 80
    mul cl
    add ax, TBL_LINE_COL
    shl ax, 1
    mov di, ax
    push di
    mov ax, (ATTR_DEFAULT << 8) | ' '
    mov cx, 35
    cld
    rep stosw               ; blank the line
    pop di
    mov al, bl              ; row r = tbl_cur + line - TBL_CURSOR
    xor ah, ah
    add ax, [tbl_cur]
    sub ax, TBL_CURSOR
    js .next                ; before the first row
    cmp ax, [tbl_rows]
    jae .next               ; after the last row
    call tbl_line
.next:
    inc bl
    cmp bl, 10
    jb .ln
    call card_draw          ; the punch card follows the table
    jmp led_hx              ; and the LEDs

tbl_line:                   ; AX = row r, BL = line, ES:DI = line start (blank)
    mov dx, ax
    push di                 ; line start, for tbl_colour
    add di, 2               ; left margin
    mov al, ' '
    mov ah, ATTR_DEFAULT
    cmp bl, TBL_CURSOR
    jne .m
    mov al, '>'
    mov ah, ATTR_EDIT       ; yellow: look here (the line stays, the data moves)
.m:
    stosw                   ; cursor mark
    mov ah, ATTR_DEFAULT
    mov al, ' '
    stosw
    mov ax, dx              ; address = r*8 (5 hex digits)
    mov cl, 13
    shr ax, cl
    call put_nib
    mov ax, dx
    mov cl, 3
    shl ax, cl
    push ax
    mov al, ah
    call put_hex8
    pop ax
    call put_hex8
    mov ah, RD_OFF          ; thin vertical line, dark gray (the address stands out)
    mov al, 0xB3
    stosw
    mov al, ' '
    stosw
    stosw
    mov ax, dx
    call tbl_getrow         ; rowbuf = the 8 bytes of row r
    mov si, rowbuf
    cmp bl, TBL_CURSOR
    jne .nb
    cmp byte [tbl_mode], 0
    je .nb
    mov si, edit_buf        ; edit mode: the cursor line shows the working copy
.nb:
    mov bh, 8
.b:
    lodsb
    call put_hex8
    dec bh
    jz .e                   ; no space after the last byte
    mov ah, ATTR_DEFAULT
    mov al, ' '
    stosw
    jmp .b
.e:
    pop di                  ; line start
    cmp bl, TBL_CURSOR
    jne .r
    call tbl_colour
.r:
    ret

tbl_colour:                 ; DI = start of the cursor line. Keeps regs. ES = VRAM
    push ax                 ; browse: first byte blue / edit: yellow, selected byte inverse
    push bx
    push di
    add di, TBL_BYTE0_CELL * 2 + 1      ; attribute of the first digit of byte 0
    cmp byte [tbl_mode], 0
    jne .edit
    mov al, ATTR_MARK
    mov [es:di], al
    mov [es:di + 2], al
    jmp .ret
.edit:
    xor bl, bl              ; BL = byte 0-7
.k:
    mov al, ATTR_EDIT
    cmp bl, [tbl_pos]
    jne .set
    mov al, ATTR_SEL
.set:
    mov [es:di], al
    mov [es:di + 2], al
    add di, 6               ; next byte = 3 cells
    inc bl
    cmp bl, 8
    jb .k
.ret:
    pop di
    pop bx
    pop ax
    ret

hex_val:                    ; AL = ASCII -> BL = 0-15, CF = 0. Not a hex digit: CF = 1. Keeps AL, AH
    mov bl, al
    cmp bl, '0'
    jb .no
    cmp bl, '9'
    jbe .num
    and bl, 0xDF            ; a-f -> A-F
    cmp bl, 'A'
    jb .no
    cmp bl, 'F'
    ja .no
    sub bl, 'A' - 10
    clc
    ret
.num:
    sub bl, '0'
    clc
    ret
.no:
    stc
    ret

tbl_getrow:                 ; AX = row -> rowbuf (8 bytes at WORK_SEG:0000 + row*8). Keeps regs
    push ax
    push cx
    push si
    push di
    push ds
    push es
    mov si, ax
    and si, 1
    mov cl, 3
    shl si, cl              ; SI = (row & 1) * 8
    shr ax, 1               ; paragraph = row / 2
    add ax, WORK_SEG
    push cs
    pop es
    mov ds, ax
    mov di, rowbuf
    mov cx, 8
    cld
    rep movsb
    pop es
    pop ds
    pop di
    pop si
    pop cx
    pop ax
    ret

tbl_putrow:                 ; AX = row, edit_buf (8 bytes) -> WORK_SEG:0000 + row*8. Keeps regs
    push ax
    push cx
    push si
    push di
    push es
    mov di, ax
    and di, 1
    mov cl, 3
    shl di, cl              ; DI = (row & 1) * 8
    shr ax, 1               ; paragraph = row / 2
    add ax, WORK_SEG
    mov es, ax
    mov si, edit_buf        ; DS = CS
    mov cx, 8
    cld
    rep movsb
    pop es
    pop di
    pop si
    pop cx
    pop ax
    ret

put_nib:                    ; AL = 0-15 -> one hex digit cell at ES:DI
    and al, 0x0F
    add al, '0'
    cmp al, '9'
    jbe .d
    add al, 7
.d:
    mov ah, ATTR_DEFAULT
    stosw
    ret

put_hex8:                   ; AL = byte -> two hex digit cells at ES:DI
    push ax
    mov cl, 4
    shr al, cl
    call put_nib
    pop ax
    call put_nib
    ret

; ===== UNIT: text (ここだけ変更可) =====
; s39: the wrap width TX_W is 33 (was 32).
; Tx Mode: a Notepad-like editor for T drawers. The text lives at WORK_SEG:0000, tx_size bytes
; (at most TX_MAX = 65,024, so every offset is one 16-bit word). A line break is the pair 0D 0A; the
; cursor never stops between them and Backspace / Delete remove both. A lone 0D or 0A, and any
; byte outside 20h-7Eh, is shown as ".". The window is 33 x 10 (screen col 15.., rows 14-23).
; s37: long lines are wrapped: a line of L bytes shows on ceil(L / TX_W) rows (at least 1), TX_W bytes
;   per row, nothing added to the text and no mark. Rows = "visible rows". A cursor at the end of a line
;   whose length is a multiple of TX_W stays on its last row, in the cell right of it (column TX_W).
; s39: TX_W = 33 (was 32): the text uses cols 15-47 of the 35 cells inside the frame (1 cell of room on
;   each side, as Hx Mode). 33 is not a power of 2, so the rows are found by DIV (tx_curpos, tx_prow).
;   Up / Down / PgUp / PgDn (10 rows) / Home / End go by visible rows; Ctrl+Home / Ctrl+End = the first /
;   the last byte. The display shows "Line: n   Col: n" (the visible row from the top, its column, 1 ..).
;   s38: "Line: 3     Col: 1": the numbers are left-aligned, the line number takes 3 cells at least.
; Keys: arrows, Backspace, Delete, Enter, printable ASCII (insert only), Tab = back to the cabinet
; (s37: ESC does nothing). Up/Down keep the wanted column. The cursor is a block (ATTR_SEL) that
; blinks about twice a second; any key turns it on again. Edits go straight to RAM. F1 / F2 save:
; data sectors first, then the label size.
; s37: Tab with changes not saved: "Not saved yet" stays (tx_ns) until F1 (save & exit), F3 (exit
;   without saving) or ESC / Enter (back to the text); other keys do nothing.
TX_MAX          equ 65024   ; 127 sectors
TX_W            equ 33          ; s39: chars per visible row (was 32)
TX_H            equ 10
TX_COL0         equ 15      ; first screen column of the text window
TX_BLINK        equ 9       ; BIOS ticks per blink phase (about 0.5 s)
TX_BMAX         equ 16384   ; s36: B (BASIC text): at most 16 KB
TX_POS_OFS      equ (4 * 80 + 15) * 2   ; s37: display row 3: "Line:" (tx_pos)
; s36: B drawers use Tx Mode too, with the limit TX_BMAX (tx_lim) and F4 = Set PunchCard (unit reader).

tx_size         dw 0        ; text length in bytes
tx_cur          dw 0        ; cursor = offset of the byte under it (tx_size = after the last byte)
tx_top          dw 0        ; offset of the first visible row shown (always the start of a row)
tx_want         dw 0        ; wanted column for Up / Down (0-TX_W)
tx_crow         dw 0        ; cursor row in the window (0-9)
tx_ccol         dw 0        ; cursor column in the window (0-TX_W)
tx_tick         dw 0        ; timer tick of the last blink change
tx_blink        db 1        ; 1 = cursor lit
tx_dirty        db 0        ; 1 = changed since the last save
tx_ns           db 0        ; s37: 1 = "Not saved yet" is on the display
tx_scnt         dw 0
tx_sidx         dw 0
tx_ch           db 0        ; the typed character
tx_lim          dw TX_MAX   ; s36: the limit of the open Data (T: TX_MAX, B: TX_BMAX)

tx_open:                    ; the drawer body is loaded at WORK_SEG:0000, tx_size is set
    xor ax, ax
    mov [tx_cur], ax
    mov [tx_top], ax
    mov [tx_want], ax
    mov [tx_dirty], al
    mov [tx_ns], al
    call tx_setlim
    mov si, msg_tbl_tx
    call tbl_title
    call tx_blink_reset
    jmp tx_refresh

tx_setlim:                  ; s37: tx_lim by tbl_kind (T: TX_MAX, B: TX_BMAX)
    mov word [tx_lim], TX_MAX
    cmp byte [tbl_kind], 4
    jne .r
    mov word [tx_lim], TX_BMAX
.r:
    ret

tx_key:                     ; AH = scan code, AL = ASCII
    call tx_blink_reset
    cmp byte [tx_ns], 0     ; s37: "Not saved yet": only F1 / F3 / ESC / Enter
    je .k
    cmp ah, 0x3B
    je .nsx
    cmp ah, 0x3D
    je .nsx
    cmp al, 0x1B
    je .nsb
    cmp al, 0x0D
    jne .nothing
.nsb:
    mov byte [tx_ns], 0
    jmp tbl_show            ; the text of the display again (with Line / Col)
.nsx:
    mov byte [tx_ns], 0
.k:
    cmp al, 0x08            ; Backspace
    je .bs
    cmp al, 0x0D            ; Enter
    je .enter
    cmp al, 0x1B            ; s37: ESC: nothing (Tab goes to the cabinet)
    je .nothing
    cmp al, 0x20
    jb .ext
    cmp al, 0x7E
    jbe .char               ; printable ASCII
.ext:                       ; AL = 0 / E0 / control code: judge by the scan code
    cmp ah, 0x3B
    je .f1
    cmp ah, 0x3C
    je .f2
    cmp ah, 0x3D
    je .f3
    cmp ah, 0x3E            ; s36: F4 = Set PunchCard (B only)
    je .f4
    cmp ah, 0x0F            ; Tab / Shift+Tab: to the cabinet
    je .tab
    cmp ah, 0x4D
    je .right
    cmp ah, 0x4B
    je .left
    cmp ah, 0x48
    je .up
    cmp ah, 0x50
    je .down
    cmp ah, 0x53
    je .del
    cmp ah, 0x47            ; s37: Home / End / Ctrl+Home / Ctrl+End / PgUp / PgDn
    je .home
    cmp ah, 0x4F
    je .end
    cmp ah, 0x77
    je .top
    cmp ah, 0x75
    je .bot
    cmp ah, 0x49
    je .pgup
    cmp ah, 0x51
    je .pgdn
.nothing:
    ret
.tab:                       ; unsaved: no leaving, a hint instead (F1 / F3 decide; ESC / Enter: back)
    cmp byte [tx_dirty], 0
    je .leave
    mov si, msg_notsaved
    call disp_show
    mov byte [tx_ns], 1     ; s37: it stays (no timer)
    ret
.f3:
.leave:
    mov byte [tx_blink], 0
    call tx_cursor_apply
    call tbl_thin
    call cab_open
    mov byte [focus], 0
    ret
.f4:
    cmp byte [tbl_kind], 4
    jne .nothing
    mov byte [tx_blink], 0
    call tx_cursor_apply
    jmp rd_open
.f2:
    call tx_save
    mov si, msg_saved
    jnc .say
    mov si, msg_werr
.say:
    jmp tbl_say
.f1:
    call tx_save
    jnc .leave
    mov si, msg_werr
    jmp tbl_say
.full:
    mov si, msg_full
    jmp tbl_say
.char:
    mov [tx_ch], al
    mov cx, 1
    call tx_make_room
    jc .full
    mov byte [tx_dirty], 1
    mov si, [tx_cur]
    mov al, [tx_ch]
    call tx_poke
    inc word [tx_cur]
    jmp .typed
.enter:
    mov cx, 2
    call tx_make_room
    jc .full
    mov byte [tx_dirty], 1
    mov si, [tx_cur]
    mov al, 0x0D
    call tx_poke
    inc si
    mov al, 0x0A
    call tx_poke
    add word [tx_cur], 2
    jmp .typed
.bs:
    mov si, [tx_cur]
    or si, si
    jz .nothing
    call tx_preveol         ; CF = 1: a line break just before the cursor
    mov cx, 1
    jnc .bs1
    inc cx
.bs1:
    sub [tx_cur], cx
    mov byte [tx_dirty], 1
    call tx_delete
    jmp .typed
.del:
    mov si, [tx_cur]
    cmp si, [tx_size]
    jae .nothing
    call tx_iseol
    mov cx, 1
    jnc .del1
    inc cx
.del1:
    mov byte [tx_dirty], 1
    call tx_delete
.typed:
    call tx_setwant
    jmp tx_refresh
.home:                      ; s37: Home / End: the start / the end of the visible row
    call tx_curpos
    mov [tx_cur], bx
    jmp .typed
.end:
    call tx_curpos
    mov si, bx
    call tx_rowlen          ; CF = 1: the line goes on: stop on the last char of the row
    jnc .e1
    mov cx, TX_W - 1
.e1:
    add si, cx
    mov [tx_cur], si
    jmp .typed
.top:                       ; s37: Ctrl+Home / Ctrl+End: the first / the last byte of the text
    mov word [tx_cur], 0
    jmp .typed
.bot:
    mov ax, [tx_size]
    mov [tx_cur], ax
    jmp .typed
.right:
    mov si, [tx_cur]
    cmp si, [tx_size]
    jae .nothing
    call tx_iseol
    lea si, [si + 1]
    jnc .r1
    lea si, [si + 1]
.r1:
    mov [tx_cur], si
    jmp .typed
.left:
    mov si, [tx_cur]
    or si, si
    jz .nothing
    call tx_preveol
    lea si, [si - 1]
    jnc .l1
    lea si, [si - 1]
.l1:
    mov [tx_cur], si
    jmp .typed
.up:                        ; s37: one visible row up / down
    call tx_curpos
    mov si, bx
    call tx_prow
    jc .nothing
    call tx_gorow
    jmp tx_refresh
.down:
    call tx_curpos
    mov si, bx
    call tx_nrow
    jc .nothing
    call tx_gorow
    jmp tx_refresh
.pgup:                      ; s37: 10 visible rows; the window moves as much
    call tx_curpos
    mov si, bx
    mov cx, TX_H
    call tx_prown
    or dx, dx
    jz .nothing
    call tx_gorow
    mov si, [tx_top]
    mov cx, dx
    call tx_prown
    mov [tx_top], si
    jmp tx_refresh
.pgdn:
    call tx_curpos
    mov si, bx
    mov cx, TX_H
    call tx_nrown
    or dx, dx
    jz .nothing
    call tx_gorow
    mov si, [tx_top]
    mov cx, dx
    call tx_nrown
    mov [tx_top], si
    jmp tx_refresh

tx_save:                    ; text -> disk (data sectors first, then the label size). CF = 1: failed
    mov ax, [tx_size]
    mov dx, ax
    mov cl, 9
    shr ax, cl
    and dx, 511
    jz .a
    inc ax                  ; sectors = ceil(size / 512)
.a:
    mov [tx_scnt], ax
    xor ax, ax
    mov [tx_sidx], ax
.l:
    mov ax, [tx_sidx]
    cmp ax, [tx_scnt]
    jae .lbl
    call tbl_wsec
    jc .ret
    inc word [tx_sidx]
    jmp .l
.lbl:
    mov ax, [tx_size]
    xor dx, dx
    call lbl_setsize
    jc .ret
    mov byte [tx_dirty], 0
    clc
.ret:
    ret

tx_refresh:                 ; scroll if needed, draw the text, the cursor, the card, Line / Col
    call tx_fix
    call tx_draw
    call card_draw_tx
    call led_tx
    cmp byte [tbl_msg], 0   ; s37: not over a message, nor from DOS / BASIC
    jne .r
    cmp byte [tx_ns], 0
    jne .r
    cmp byte [focus], 1
    jne .r
    jmp tx_pos
.r:
    ret

tx_peek:                    ; SI = offset -> AL = byte. Keeps the other registers
    push ds
    push bx
    mov bx, WORK_SEG
    mov ds, bx
    mov al, [si]
    pop bx
    pop ds
    ret

tx_poke:                    ; SI = offset, AL = byte -> written. Keeps the registers
    push ds
    push bx
    mov bx, WORK_SEG
    mov ds, bx
    mov [si], al
    pop bx
    pop ds
    ret

tx_iseol:                   ; SI = offset. CF = 1 when 0D 0A are at SI, SI+1 (inside the text)
    push ax
    push si
    cmp si, 0xFFFF
    je .no
    mov ax, si
    inc ax
    cmp ax, [tx_size]
    jae .no
    call tx_peek
    cmp al, 0x0D
    jne .no
    inc si
    call tx_peek
    cmp al, 0x0A
    jne .no
    pop si
    pop ax
    stc
    ret
.no:
    pop si
    pop ax
    clc
    ret

tx_preveol:                 ; SI = offset. CF = 1 when a line break (0D 0A) is just before SI
    cmp si, 2
    jb .no
    lea si, [si - 2]
    call tx_iseol
    lea si, [si + 2]        ; (lea keeps CF)
    ret
.no:
    clc
    ret

tx_linestart:               ; SI = offset -> SI = start of its line
.l:
    call tx_preveol
    jc .done
    or si, si
    jz .done
    dec si
    jmp .l
.done:
    ret

tx_lineend:                 ; SI = offset -> SI = its line break, or tx_size on the last line
.l:
    cmp si, [tx_size]
    jae .done
    call tx_iseol
    jc .done
    inc si
    jmp .l
.done:
    ret

tx_make_room:               ; CX = n (1 or 2): open n bytes at tx_cur. CF = 1: no room (limit TX_MAX)
    mov ax, [tx_size]
    mov dx, ax              ; DX = old size
    add ax, cx
    jc .full
    cmp ax, [tx_lim]        ; s36: T or B
    ja .full
    mov [tx_size], ax
    mov bx, cx              ; BX = n
    mov cx, dx
    sub cx, [tx_cur]        ; CX = bytes from the cursor to the end
    jz .done
    mov si, dx
    dec si                  ; last byte
    lea di, [bx + si]
    push ds
    push es
    mov ax, WORK_SEG
    mov ds, ax
    mov es, ax
    std                     ; copy backwards
    rep movsb
    cld
    pop es
    pop ds
.done:
    clc
    ret
.full:
    stc
    ret

tx_delete:                  ; CX = n: remove n bytes at tx_cur
    mov si, [tx_cur]
    mov di, si
    add si, cx              ; source = just after the removed bytes
    mov dx, [tx_size]
    mov ax, dx
    sub ax, cx
    mov [tx_size], ax
    mov cx, dx
    sub cx, si              ; bytes after the removed ones
    jz .done
    push ds
    push es
    mov ax, WORK_SEG
    mov ds, ax
    mov es, ax
    cld
    rep movsb
    pop es
    pop ds
.done:
    ret

; ---- s37: visible rows (wrap at TX_W; s39: 33)

tx_curpos:                  ; the cursor -> BX = start of its visible row, DX = column (0-TX_W). Keeps the rest
    push ax
    push cx
    push si
    mov si, [tx_cur]
    call tx_linestart
    mov bx, si              ; BX = line start
    mov dx, [tx_cur]
    sub dx, bx              ; DX = column in the line
    mov ax, dx              ; s39: TX_W = 33 is not a power of 2: DIV (was AND)
    xor dx, dx
    mov si, TX_W
    div si                  ; AX = rows before it, DX = its column in the row
    mov cx, dx
    mul si                  ; AX = rows before it * TX_W
    or cx, cx
    jnz .n
    or ax, ax
    jz .n
    mov si, [tx_cur]        ; a multiple of TX_W at the end of its line: the cell right of the row before
    cmp si, [tx_size]
    jae .e
    call tx_iseol
    jnc .n
.e:
    sub ax, TX_W
    mov cx, TX_W
.n:
    add bx, ax
    mov dx, cx
    pop si
    pop cx
    pop ax
    ret

tx_rowlen:                  ; SI = start of a row -> CX = its bytes (0-TX_W), CF = 1: the line goes on below
    push ax
    push si
    xor cx, cx
.l:
    cmp cx, TX_W
    jae .full
    cmp si, [tx_size]
    jae .end
    call tx_iseol
    jc .end
    inc si
    inc cx
    jmp .l
.full:
    cmp si, [tx_size]
    jae .end
    call tx_iseol
    jc .end
    pop si
    pop ax
    stc
    ret
.end:
    pop si
    pop ax
    clc
    ret

tx_nrow:                    ; SI = start of a row -> SI = the next row. CF = 1: none (SI stays)
    push cx
    push si
    call tx_rowlen
    jc .c
    add si, cx              ; the line ends here: a line break, or the end of the text
    cmp si, [tx_size]
    jae .no
    add si, 2
    jmp .ok
.c:
    add si, cx
.ok:
    add sp, 2
    pop cx
    clc
    ret
.no:
    pop si
    pop cx
    stc
    ret

tx_prow:                    ; SI = start of a row -> SI = the row before. CF = 1: none (SI stays)
    push cx
    or si, si
    jz .no
    call tx_preveol         ; CF = 1: SI is the start of a line
    jc .pl
    sub si, TX_W            ; a row inside a line
    jmp .ok
.pl:
    sub si, 2               ; the line break of the line before
    mov cx, si
    call tx_linestart
    sub cx, si              ; CX = its length
    jcxz .ok
    dec cx                  ; s39: CX = ((length - 1) / TX_W) * TX_W (DIV, was AND)
    push ax
    push dx
    mov ax, cx
    xor dx, dx
    mov cx, TX_W
    div cx
    mul cx
    mov cx, ax
    pop dx
    pop ax
    add si, cx              ; its last row
.ok:
    pop cx
    clc
    ret
.no:
    pop cx
    stc
    ret

tx_nrown:                   ; SI = a row, CX = n -> SI up to n rows down, DX = rows moved. Keeps BX
    xor dx, dx
    jcxz .r
.l:
    call tx_nrow
    jc .r
    inc dx
    loop .l
.r:
    ret

tx_prown:                   ; the same, up
    xor dx, dx
    jcxz .r
.l:
    call tx_prow
    jc .r
    inc dx
    loop .l
.r:
    ret

tx_gorow:                   ; SI = start of a row -> tx_cur = there + min(tx_want, the last column). Keeps DX
    push ax
    push cx
    call tx_rowlen
    jnc .l
    mov cx, TX_W - 1        ; the line goes on: column TX_W would be the next row
.l:
    mov ax, [tx_want]
    cmp ax, cx
    jbe .s
    mov ax, cx
.s:
    add ax, si
    mov [tx_cur], ax
    pop cx
    pop ax
    ret

tx_setwant:                 ; the wanted column = the cursor column
    push bx
    push dx
    call tx_curpos
    mov [tx_want], dx
    pop dx
    pop bx
    ret

tx_fix:                     ; tx_top on a row start, the cursor row inside the 10 rows -> tx_crow, tx_ccol
    mov ax, [tx_cur]        ; tx_top -> the start of its row (an edit may have moved it)
    push ax
    mov ax, [tx_top]
    mov [tx_cur], ax
    call tx_curpos
    mov [tx_top], bx
    pop ax
    mov [tx_cur], ax
    call tx_curpos          ; BX = the cursor row, DX = its column
    mov [tx_ccol], dx
    cmp bx, [tx_top]
    jae .count
    mov [tx_top], bx        ; above the window: it becomes the top row
    xor cx, cx
    jmp .done
.count:
    mov si, [tx_top]        ; CX = rows from the top row to the cursor row
    xor cx, cx
.c:
    cmp si, bx
    jae .cd
    call tx_nrow
    jc .cd
    inc cx
    jmp .c
.cd:
    cmp cx, TX_H
    jb .done
    sub cx, TX_H - 1        ; below the window: scroll down by that many rows
    mov si, [tx_top]
.adv:
    call tx_nrow
    loop .adv
    mov [tx_top], si
    mov cx, TX_H - 1
.done:
    mov [tx_crow], cx
    ret

tx_draw:                    ; draw the 10 rows from tx_top, then the cursor. ES = VRAM
    mov si, [tx_top]
    xor bh, bh              ; BH = 1 when the text has ended (no more rows)
    xor bl, bl              ; BL = row 0-9
.row:
    mov al, bl              ; DI = ((TBL_LINE_ROW + row)*80 + TBL_LINE_COL)*2
    xor ah, ah
    add ax, TBL_LINE_ROW
    mov cl, 80
    mul cl
    add ax, TBL_LINE_COL
    shl ax, 1
    mov di, ax
    push di
    mov ax, (ATTR_DEFAULT << 8) | ' '
    mov cx, 35
    cld
    rep stosw               ; blank the row
    pop di
    add di, (TX_COL0 - TBL_LINE_COL) * 2
    test bh, bh
    jnz .next
    push si
    call tx_rowlen          ; CX = bytes of this row
    jcxz .nd
.ch:
    call tx_peek
    cmp al, 0x20
    jb .dot
    cmp al, 0x7E
    jbe .put
.dot:
    mov al, '.'
.put:
    mov ah, ATTR_DEFAULT
    stosw
    inc si
    loop .ch
.nd:
    pop si
    call tx_nrow
    jnc .next
    mov bh, 1               ; that was the last row
.next:
    inc bl
    cmp bl, TX_H
    jb .row
    jmp tx_cursor_apply

tx_pos:                     ; s37: display row 3: "Line:    12   Col:  5" (visible row from the top, its column)
    call tx_curpos          ; BX = the cursor row, DX = its column
    xor si, si
    mov cx, 1
.l:
    cmp si, bx
    jae .d
    call tx_nrow
    jc .d
    inc cx
    jmp .l
.d:                         ; s38: "Line: 3     Col: 1" (the line number takes 3 cells at least, left-aligned)
    mov di, TX_POS_OFS
    push dx
    push cx
    mov si, s_txln
    mov ah, ATTR_CRT
    call put_text_a
    pop ax
    mov cx, 3
    call tx_decl
    mov si, s_txcol
    mov ah, ATTR_CRT
    call put_text_a
    pop ax
    inc ax                  ; columns from 1
    mov cx, 1
    call tx_decl
    mov ax, (ATTR_CRT << 8) | ' '
.f:                         ; the rest of the row blank
    cmp di, (4 * 80 + 40) * 2
    jae .r
    stosw
    jmp .f
.r:
    ret

tx_decl:                    ; s38: AX = number -> ES:DI, left-aligned, green, then spaces up to CX cells
    push bx
    push dx
    push cx
    mov bx, 10
    xor cx, cx
.l:
    xor dx, dx
    div bx
    push dx
    inc cx
    or ax, ax
    jnz .l
    mov dx, cx              ; DX = digits
.o:
    pop ax
    add al, '0'
    mov ah, ATTR_CRT
    stosw
    loop .o
    pop cx
.p:
    cmp dx, cx
    jae .e
    mov ax, (ATTR_CRT << 8) | ' '
    stosw
    inc dx
    jmp .p
.e:
    pop dx
    pop bx
    ret

s_txln          db "Line: ", 0
s_txcol         db "   Col: ", 0

tx_cursor_apply:            ; paint the cursor cell: lit = ATTR_SEL (blue on gray), off = ATTR_DEFAULT
    mov al, [tx_crow]
    xor ah, ah
    add ax, TBL_LINE_ROW
    mov cl, 80
    mul cl
    add ax, TX_COL0
    add ax, [tx_ccol]
    shl ax, 1
    mov di, ax
    mov al, ATTR_DEFAULT
    cmp byte [tx_blink], 0
    je .w
    mov al, ATTR_SEL
.w:
    mov [es:di + 1], al
    ret

tx_blink_reset:             ; cursor lit, blink timer restarted. Keeps the registers
    push ax
    push cx
    push dx
    xor ah, ah
    int 0x1A                ; CX:DX = ticks
    mov [tx_tick], dx
    mov byte [tx_blink], 1
    pop dx
    pop cx
    pop ax
    ret

tx_blink_poll:              ; called while idle: flip the cursor every TX_BLINK ticks
    xor ah, ah
    int 0x1A
    mov ax, dx
    sub ax, [tx_tick]
    cmp ax, TX_BLINK
    jb .ret
    mov [tx_tick], dx
    xor byte [tx_blink], 1
    call tx_cursor_apply
.ret:
    ret

; ===== UNIT: card (ここだけ変更可) =====
; Punch card under the reader: 8 cells wide (cols 2-9), 22 lines (rows 3-24), row 2 is blank.
; The card is a tape of consecutive bytes, one byte per line, MSB on the left.
; The blue line (line 7, the 8th) is the selected byte: the first byte of the table's cursor
; row (address shown after the ">") in browse mode, byte tbl_pos of that row in edit mode
; (the tape moves one byte per Left / Right). 7 lines above it are the bytes just before,
; 14 lines below are the bytes after it. 1 = hole (small black circle, blue on the blue line); 0 = plain paper
; (a space on gray). Before the first / after the last byte the paper is blank.
CARD_ROW0       equ 3
CARD_COL0       equ 2
CARD_LINES      equ 22
CARD_CURSOR     equ 7       ; the blue line
ATTR_PAPER      equ 0x70    ; gray paper; black hole
ATTR_HOLE_CUR   equ 0x71    ; blue hole (blue line)
CH_HOLE         equ 0x07    ; small circle

card_clear:                 ; no card: rows 2-24, cols 2-9 back to black
    mov di, (2 * 80 + CARD_COL0) * 2
    mov dx, 23
    mov ax, (ATTR_DEFAULT << 8) | ' '
    cld
.r:
    mov cx, 8
    push di
    rep stosw
    pop di
    add di, 160
    dec dx
    jnz .r
    ret

card_draw:                  ; ES = VRAM. Needs tbl_cur / tbl_rows
    xor bl, bl              ; BL = card line 0-21
.ln:
    mov al, bl              ; DI = ((CARD_ROW0 + line)*80 + CARD_COL0)*2
    xor ah, ah
    add ax, CARD_ROW0
    mov cl, 80
    mul cl
    add ax, CARD_COL0
    shl ax, 1
    mov di, ax
    mov al, bl
    sub al, CARD_CURSOR
    cbw                     ; AX = byte offset from the blue line (-7..14)
    mov dl, [tbl_pos]       ; the selected byte is the blue line (tbl_pos = 0 in browse mode)
    xor dh, dh
    add ax, dx              ; AX = byte offset from the cursor row start (-7..21)
    mov dx, ax
    mov cl, 3
    sar ax, cl              ; row offset: -1 .. +2
    add ax, [tbl_cur]       ; AX = table row of this line
    js .blank
    cmp ax, [tbl_rows]
    jae .blank
    call tbl_getrow         ; rowbuf = 8 bytes of that row
    mov si, dx
    and si, 7               ; byte number in the row
    mov bh, [rowbuf + si]   ; BH = the byte
    mov dh, ATTR_PAPER      ; hole colour: blue only on the blue line
    cmp bl, CARD_CURSOR
    jne .nc
    mov dh, ATTR_HOLE_CUR
.nc:
    mov cx, 8
.bit:
    shl bh, 1
    jc .one
    mov ax, (ATTR_PAPER << 8) | ' '     ; no hole = plain paper
    jmp .put
.one:
    mov ah, dh
    mov al, CH_HOLE
.put:
    stosw
    loop .bit
    jmp .next
.blank:
    mov ax, (ATTR_PAPER << 8) | ' '
    mov cx, 8
    rep stosw
.next:
    inc bl
    cmp bl, CARD_LINES
    jb .ln
    ret

card_draw_tx:               ; Tx Mode: the tape is the text itself. ES = VRAM
    cld                     ; The blue line (line 7) is the byte under the cursor (tx_cur);
    xor bl, bl              ; 7 bytes before it above, 14 after it below, blank outside the text
.ln:
    mov al, bl              ; DI = ((CARD_ROW0 + line)*80 + CARD_COL0)*2
    xor ah, ah
    add ax, CARD_ROW0
    mov cl, 80
    mul cl
    add ax, CARD_COL0
    shl ax, 1
    mov di, ax
    mov si, [tx_cur]
    mov al, bl
    cmp al, CARD_CURSOR
    jb .above
    sub al, CARD_CURSOR
    xor ah, ah
    add si, ax              ; offset of this line's byte
    jc .blank
    jmp .have
.above:
    mov dl, CARD_CURSOR
    sub dl, al
    xor dh, dh
    sub si, dx
    jc .blank
.have:
    cmp si, [tx_size]
    jae .blank              ; after the last byte (also under a cursor at the very end)
    call tx_peek
    mov bh, al              ; BH = the byte
    mov dh, ATTR_PAPER      ; hole colour: blue only on the blue line
    cmp bl, CARD_CURSOR
    jne .nc
    mov dh, ATTR_HOLE_CUR
.nc:
    mov cx, 8
.bit:
    shl bh, 1
    jc .one
    mov ax, (ATTR_PAPER << 8) | ' '     ; no hole = plain paper
    jmp .put
.one:
    mov ah, dh
    mov al, CH_HOLE
.put:
    stosw
    loop .bit
    jmp .next
.blank:
    mov ax, (ATTR_PAPER << 8) | ' '
    mov cx, 8
    rep stosw
.next:
    inc bl
    cmp bl, CARD_LINES
    jb .ln
    ret

; ===== UNIT: led (ここだけ変更可) =====
; TKx86 panel LEDs: KEY (row 2, col 44) = scan code of the last key, ADDR (row 4, col 44) =
; low byte of the address (offset in 5000), DATA (row 3, col 62) = the byte at that address.
; 1 LED = 2 cells: on 80h 81h / off 82h 83h, bit 7 on the left.
; INT 1Ch (18.2 / s) draws the 3 rows every 2nd tick from led_adr / led_d (set by led_set).
; Idle (no key for 25-45 s, new random time for each run): only DATA runs Knight Rider, 1 LED, 2 round trips,
; then the last DATA value again. Any key stops it (led_key).
LED_K_OFS       equ (2 * 80 + 44) * 2
LED_L_OFS       equ (4 * 80 + 44) * 2
LED_D_OFS       equ (3 * 80 + 62) * 2
LED_IDLE_MIN    equ 455         ; 25 s (ticks)
LED_IDLE_RNG    equ 365         ; + 0 .. 20 s
led_lim         dw LED_IDLE_MIN ; ticks without a key before the next Knight Rider
led_seed        dw 0
LED_FRAMES      equ 29              ; 0..7..0..7..0 = 2 round trips, 1 frame per 2 ticks

led_old         dd 0        ; the old INT 1Ch
led_adr         dw 0        ; the low byte is shown (ADDR)
led_k           db 0        ; scan code of the last key (KEY)
led_d           db 0
led_cnt         db 0
led_idle        dw 0        ; ticks without a key
led_nr          db 0        ; Knight Rider frames left (0 = off)
led_pos         db 0
led_dir         db 1

led_install:                ; hook INT 1Ch (IVT 0000:0070)
    xor ah, ah
    int 0x1A
    mov [led_seed], dx      ; the random numbers start from the clock
    call led_newlim
    push ds
    xor ax, ax
    mov ds, ax
    cli
    mov ax, [0x70]
    mov [cs:led_old], ax
    mov ax, [0x72]
    mov [cs:led_old + 2], ax
    mov word [0x70], led_isr
    mov [0x72], cs
    sti
    pop ds
    ret

led_newlim:                 ; led_lim = 25 .. 45 s, at random. Uses AX, CX, DX
    mov ax, [led_seed]
    mov dx, 25173
    mul dx
    add ax, 13849
    mov [led_seed], ax
    xor dx, dx
    mov cx, LED_IDLE_RNG
    div cx
    add dx, LED_IDLE_MIN
    mov [led_lim], dx
    ret

led_uninstall:              ; INT 1Ch back as it was. Keeps registers
    push ax
    push ds
    xor ax, ax
    mov ds, ax
    cli
    mov ax, [cs:led_old]
    mov [0x70], ax
    mov ax, [cs:led_old + 2]
    mov [0x72], ax
    sti
    pop ds
    pop ax
    ret

led_key:                    ; a key was pressed (AH = scan code). Keeps registers
    mov [led_k], ah
    mov word [led_idle], 0
    mov byte [led_nr], 0
    ret

led_set:                    ; AX = address, DL = data
    mov [led_adr], ax
    mov [led_d], dl
    ret

led_sec:                    ; AL = sector index: address = index * 512, data = its first byte. Keeps regs
    push ax
    push cx
    push dx
    push si
    xor ah, ah
    mov cl, 9
    shl ax, cl
    mov si, ax
    call tx_peek
    mov dl, al
    mov ax, si
    call led_set
    pop si
    pop dx
    pop cx
    pop ax
    ret

led_hx:                     ; Hx: the byte of the blue line (edit mode: the working copy)
    cmp word [tbl_rows], 0
    je .r
    mov ax, [tbl_cur]
    mov cl, 3
    shl ax, cl
    mov bl, [tbl_pos]
    xor bh, bh
    add ax, bx
    mov si, ax
    call tx_peek
    cmp byte [tbl_mode], 0
    je .s
    mov al, [edit_buf + bx]
.s:
    mov dl, al
    mov ax, si
    jmp led_set
.r:
    ret

led_tx:                     ; Tx: the byte under the cursor (0 after the end)
    mov si, [tx_cur]
    xor dl, dl
    cmp si, [tx_size]
    jae .s
    call tx_peek
    mov dl, al
.s:
    mov ax, si
    jmp led_set

led_isr:                    ; INT 1Ch
    push ax
    push bx
    push cx
    push dx
    push di
    push ds
    push es
    push cs
    pop ds
    mov ax, VRAM_SEG
    mov es, ax
    cld
    cmp byte [led_nr], 0    ; idle time counts only while Knight Rider is off
    jne .t
    inc word [led_idle]
    mov ax, [led_idle]
    cmp ax, [led_lim]
    jb .t
    call led_newlim         ; the wait before the next one
    mov word [led_idle], 0
    mov byte [led_nr], LED_FRAMES
    mov byte [led_pos], 0
    mov byte [led_dir], 1
.t:
    inc byte [led_cnt]
    test byte [led_cnt], 1
    jnz .out                ; draw every 2nd tick
    mov al, [led_k]
    mov di, LED_K_OFS
    call led_row
    mov al, [led_adr]
    mov di, LED_L_OFS
    call led_row
    mov al, [led_d]
    cmp byte [led_nr], 0
    je .d
    mov cl, [led_pos]       ; Knight Rider: one LED at led_pos
    mov al, 0x80
    shr al, cl
    dec byte [led_nr]
    mov ah, [led_pos]
    add ah, [led_dir]
    mov [led_pos], ah
    cmp ah, 7
    je .f
    or ah, ah
    jnz .d
.f:
    neg byte [led_dir]
.d:
    mov di, LED_D_OFS
    call led_row
.out:
    pop es
    pop ds
    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    jmp far [cs:led_old]

pal_load:                   ; SI = DAC entries (register, R, G, B; 0-63), 0FFh at the end
    lodsb
    cmp al, 0xFF
    je .r
    xor bh, bh
    mov bl, al
    lodsb
    mov dh, al
    lodsb
    mov ch, al
    lodsb
    mov cl, al
    mov ax, 0x1010
    int 0x10
    jmp pal_load
.r:
    ret

pal_tkx:                    ; TKx86 colours: 39h light blue (09h), 3Ch LED on (0Ch), 04h LED off (04h)
    db 0x39, 8, 34, 63
    db 0x3C, 63, 6, 6
    db 0x04, 26, 3, 3
    db 0xFF

led_row:                    ; AL = byte -> 8 LEDs at ES:DI
    mov bl, al
    mov cx, 8
.b:
    mov ax, (ATTR_LED << 8) | CH_LON
    shl bl, 1
    jc .on
    mov ax, (ATTR_LOFF << 8) | CH_LOFF
.on:
    stosw
    inc al
    stosw
    loop .b
    ret

; ===== UNIT: dos (ここだけ変更可) =====
; Input lines: Left / Right move, chars are inserted, Backspace / Delete remove (DOS and BASIC).
; F10 opens a tiny DOS in the display (focus 4); not while a Y/N question, the Jump input or
; Hx edit mode is open (keys do nothing during a load anyway). "exit" or ESC (hidden) go back:
; the display, the F-key legend, the focus and the frames come back as they were.
; 10 rows x 25 chars from col 15, scrolls up. Commands (any case, no arguments):
;   ver dir cls help time date basic exit. Anything else: "Bad command or data name".
;   Hidden (not in help, Manual only): chtype = a drawer P <-> I (Internal: Run keeps the TKx86 screen),
;   s37: and T <-> B (T: at most 16 KB; not a B whose card is set in the CardReader).
;   s38: the cabinet list (and the preview) change at once; the table's display / legend on exit.
;   s37: Ctrl+B (hidden, Manual only) = F10 + "basic" (BASIC F4 / exit: straight back). The display frame
;   stays thin and white while DOS is open.
; time: "hh:mm" or "hh:mm:ss", date: "yyyy-mm-dd" (Enter alone = no change). RTC by INT 1Ah.
DISP_OFS        equ (0 * 80 + 13) * 2       ; display frame: rows 0-11, cols 13-40
DISP_DIM        equ (12 << 8) | 28
ATTR_CUR        equ 0xA0    ; the block cursor: black on light green

dos_prev        db 0        ; focus before F10
dos_lim         db 10       ; rows for text (BASIC: 9, row 10 = F-key bar)
dos_row         db 0        ; row 0-9 for the next output
dos_st          db 0        ; Enter means: 0 command, 1 dir cabinet, 2 new time, 3 new date,
                            ;   4 chtype drawer, 5 chtype Y/N
dos_chd         db 0        ; chtype: the drawer 0-99
dos_in          db 0        ; first input cell of the row
dos_len         db 0
dos_cur         db 0        ; cursor in the input (0 .. dos_len)
dos_max         db 0
dos_pre         dw 0        ; text to put in the next input (0 = none; BASIC edit)
dos_d           db 0        ; dir: first drawer
dos_list        db 0        ; 1 = draw the cabinet list on exit
dos_tx          db 0        ; s36: 1 = csave changed the table (Tx Mode drawn again on exit)
dos_kc          db 0        ; s37: 1 = chtype changed the kind of the open drawer
dos_i           db 0        ; dir: row 0-9

dos_ctrlb:                  ; s37: Ctrl+B (hidden, Manual only): DOS opens and goes straight into BASIC
    call dos_can            ; (the same places as F10)
    jc .no
    call dos_open0
    jmp bas_enter           ; F4 / exit there: straight back (dos_leave)
.no:
    ret

dos_can:                    ; s37: CF = 0 when DOS may open now (F10 / Ctrl+B)
    cmp byte [focus], 4
    je .no
    cmp byte [cab_conf], 0
    jne .no
    cmp byte [tbl_conf], 0
    jne .no
    cmp byte [tbl_jump], 0
    jne .no
    cmp byte [tbl_mode], 0
    jne .no
    cmp byte [rd_state], 2
    je .no
    clc
    ret
.no:
    stc
    ret

dos_f10:                    ; F10 pressed
    call dos_can
    jc .no
    call dos_open0
    mov si, dos_head
    call dos_lines
    jmp dos_prompt
.no:
    ret

dos_open0:                  ; s37: keep the screen, focus 4, the display empty (F10 / Ctrl+B)
    mov byte [dos_kc], 0
    mov al, [focus]
    mov [dos_prev], al
    mov byte [tx_blink], 0  ; the Tx / panel cursor goes dark
    cmp al, 2
    jne .t
    call pn_cursor
    jmp .s
.t:
    cmp al, 1
    jne .s
    call tbl_istx
    jne .s
    call tx_cursor_apply
.s:
    mov byte [focus], 4
    mov si, DISP_OFS        ; keep the display and the legend
    mov di, dos_sv_disp
    mov dx, 12
    mov bx, 28
    call dos_save
    mov si, (8 * 80 + 44) * 2
    mov di, dos_sv_leg
    mov dx, 3
    mov bx, 36
    call dos_save
    mov al, [dos_prev]      ; the old focus frame gets thin
    or al, al
    jnz .f1
    call cab_thin
    jmp .f
.f1:
    cmp al, 3
    je .f3
    call tbl_thin
    jmp .f
.f3:
    call rd_thin
.f:
    call leg_clear
    call disp_clear         ; s37: the display frame stays thin and white (the display is quiet)
    mov byte [dos_lim], 10
    mov byte [dos_row], 0
    ret

dos_leave:                  ; exit / ESC
    cmp byte [dos_list], 0  ; chtype changed a drawer: the cabinet list again (rows only)
    je .nl
    mov byte [dos_list], 0
    cmp byte [dos_prev], 0
    jne .lr
    call cab_draw_list      ; the cabinet had focus: the preview (Type) too
    jmp .nl
.lr:
    call cab_list_rows
.nl:
    mov si, dos_sv_disp
    mov di, DISP_OFS
    mov dx, 12
    mov bx, 28
    call dos_rest
    mov si, dos_sv_leg
    mov di, (8 * 80 + 44) * 2
    mov dx, 3
    mov bx, 36
    call dos_rest
    mov al, [dos_prev]
    cmp al, 3               ; s36: from the CardReader, and cload / csave took the card: the table
    jne .nr
    cmp byte [rd_state], 0
    jne .nr
    mov byte [dos_tx], 0
    mov byte [focus], 3
    call tx_blink_reset
    jmp rd_back
.nr:
    mov [focus], al
    or al, al
    jnz .f1
    call cab_thick
    jmp .f
.f1:
    cmp al, 3
    je .f3
    call tbl_thick
    jmp .f
.f3:
    call rd_thick
.f:
    call tx_blink_reset     ; the Tx / panel cursor lights again
    cmp byte [dos_tx], 0    ; s36: csave changed the table: its display, legend and text again
    je .f2
    mov byte [dos_tx], 0
    cmp byte [focus], 1
    jne .f2
    call tbl_show
    call tbl_legend
    jmp tx_open
.f2:
    cmp byte [dos_kc], 0    ; s37: chtype changed the open T / B: its display, legend, limit (the text stays)
    je .f4
    mov byte [dos_kc], 0
    cmp byte [focus], 1
    jne .f4
    call tbl_istx
    jne .f4
    call tx_setlim
    call tbl_show
    call tbl_legend
    jmp tx_refresh
.f4:
    mov al, [focus]
    cmp al, 2
    jne .t
    jmp pn_cursor
.t:
    cmp al, 1
    jne .r
    call tbl_istx
    jne .r
    jmp tx_cursor_apply
.r:
    ret

dos_save:                   ; VRAM SI (DX rows x BX cells) -> buffer DI
    push ds
    push es
    push es
    pop ds
    push cs
    pop es
    cld
.r:
    push si
    mov cx, bx
    rep movsw
    pop si
    add si, 160
    dec dx
    jnz .r
    pop es
    pop ds
    ret

dos_rest:                   ; buffer SI -> VRAM DI (DX rows x BX cells)
    cld
.r:
    push di
    mov cx, bx
    rep movsw
    pop di
    add di, 160
    dec dx
    jnz .r
    ret

dos_di:                     ; AL = cell 0-24 of row dos_row -> DI. Keeps AX, DX
    push ax
    push dx
    mov dl, al
    mov al, [dos_row]
    inc al
    mov ah, 80
    mul ah
    xor dh, dh
    add ax, dx
    add ax, 15
    shl ax, 1
    mov di, ax
    pop dx
    pop ax
    ret

dos_fit:                    ; past the last row (dos_lim): everything moves up one row
    mov al, [dos_lim]
    cmp [dos_row], al
    jb .r
    dec al
    mov [dos_row], al
    push ds
    push si
    push es
    pop ds
    cld
    mov di, (1 * 80 + 14) * 2
    mov dl, al
    xor dh, dh
.l:
    mov si, di
    add si, 160
    push di
    mov cx, 26
    rep movsw
    pop di
    add di, 160
    dec dx
    jnz .l
    mov cx, 26
    mov ax, (ATTR_CRT << 8) | ' '
    rep stosw
    pop si
    pop ds
.r:
    ret

dos_print:                  ; SI = string -> the next row (SI ends after its 0)
    call dos_fit
    xor al, al
    call dos_di
    mov ah, ATTR_CRT
    cld
.c:
    lodsb
    or al, al
    jz .e
    stosw
    jmp .c
.e:
    inc byte [dos_row]
    ret

dos_lines:                  ; SI = lines (0 each), 0FFh at the end
    cmp byte [si], 0xFF
    je .r
    call dos_print
    jmp dos_lines
.r:
    ret

dos_prompt:
    mov si, s_dprompt
    xor al, al
dos_ask:                    ; SI = text before the input, AL = dos_st
    mov [dos_st], al
    call dos_fit
    xor al, al
    call dos_di
    mov ah, ATTR_CRT
    xor cl, cl
    cld
.c:
    lodsb
    or al, al
    jz .e
    stosw
    inc cl
    jmp .c
.e:
    mov [dos_in], cl
    mov al, 24              ; the cursor stays inside the 25 cells
    sub al, cl
    mov [dos_max], al
    mov byte [dos_len], 0
    mov byte [dos_cur], 0
    call tx_blink_reset
    mov si, [dos_pre]       ; a text to start with (BASIC edit)
    or si, si
    jz dos_redraw           ; s38: the rest of the row is cleared (BASIC locate may have left text there)
    mov word [dos_pre], 0
.p:
    lodsb
    or al, al
    jz .pd
    mov bl, [dos_len]
    cmp bl, [dos_max]
    jae .pd
    xor bh, bh
    mov [dos_buf + bx], al
    inc byte [dos_len]
    jmp .p
.pd:
    mov al, [dos_len]
    mov [dos_cur], al
dos_redraw:                 ; the input text again, then the cursor
    mov al, [dos_in]
    call dos_di
    mov cl, [dos_len]
    xor ch, ch
    xor bx, bx
    mov ah, ATTR_CRT
    cld
.c:
    jcxz .b
    mov al, [dos_buf + bx]
    stosw
    inc bx
    dec cx
    jmp .c
.b:
    mov cl, 25
    sub cl, [dos_in]
    sub cl, [dos_len]
    mov ax, (ATTR_CRT << 8) | ' '
    rep stosw
dos_cursor:                 ; the block cursor (lit = black on green)
    mov al, [dos_in]
    add al, [dos_cur]
    call dos_di
    mov al, ATTR_CRT
    cmp byte [tx_blink], 0
    je .w
    mov al, ATTR_CUR
.w:
    mov [es:di + 1], al
    ret

dos_blink_poll:             ; idle: flip the cursor every TX_BLINK ticks
    xor ah, ah
    int 0x1A
    mov ax, dx
    sub ax, [tx_tick]
    cmp ax, TX_BLINK
    jb .r
    mov [tx_tick], dx
    xor byte [tx_blink], 1
    jmp dos_cursor
.r:
    ret

dos_key:                    ; AH = scan code, AL = ASCII
    call tx_blink_reset
    cmp al, 0x1B            ; ESC: back (hidden)
    jne .k
    jmp dos_leave
.k:
    cmp al, 0x0D
    je .ent
    jmp dos_edit
.ent:
    mov byte [tx_blink], 0
    call dos_cursor
    inc byte [dos_row]
    mov al, [dos_st]
    or al, al
    jnz .e1
    jmp dos_cmd
.e1:
    dec al
    jnz .e2
    jmp dos_dirgo
.e2:
    dec al
    jnz .e3
    jmp dos_timego
.e3:
    dec al
    jnz .e4
    jmp dos_datego
.e4:
    dec al
    jnz .e5
    jmp dos_chgo
.e5:
    jmp dos_chyn

dos_edit:                   ; AL / AH = a key on the input line (insert, Backspace, Delete, Left, Right)
    cmp al, 0x08
    je .bs
    cmp al, 0x20
    jb .x
    cmp al, 0x7E
    ja .x
    mov bl, [dos_len]       ; insert at the cursor
    cmp bl, [dos_max]
    jae .r
    xor bh, bh
.sh:
    cmp bl, [dos_cur]
    jbe .put
    mov ah, [dos_buf + bx - 1]
    mov [dos_buf + bx], ah
    dec bx
    jmp .sh
.put:
    mov [dos_buf + bx], al
    inc byte [dos_len]
    inc byte [dos_cur]
    jmp dos_redraw
.bs:
    cmp byte [dos_cur], 0
    je .r
    dec byte [dos_cur]
    jmp .rm
.x:
    cmp ah, 0x53            ; Delete
    je .del
    cmp ah, 0x4B            ; Left
    je .lf
    cmp ah, 0x4D            ; Right
    je .rt
.r:
    ret
.del:
    mov al, [dos_cur]
    cmp al, [dos_len]
    jae .r
.rm:                        ; remove the char at the cursor
    mov bl, [dos_cur]
    xor bh, bh
.dl:
    mov al, [dos_len]
    dec al
    cmp bl, al
    jae .dd
    mov ah, [dos_buf + bx + 1]
    mov [dos_buf + bx], ah
    inc bx
    jmp .dl
.dd:
    dec byte [dos_len]
    jmp dos_redraw
.lf:
    cmp byte [dos_cur], 0
    je .r
    dec byte [dos_cur]
    jmp dos_redraw
.rt:
    mov al, [dos_cur]
    cmp al, [dos_len]
    jae .r
    inc byte [dos_cur]
    jmp dos_redraw

dos_cmd:                    ; the typed line: trim spaces, lower case, look it up
    mov cl, [dos_len]
    xor ch, ch
    mov si, dos_buf
.ls:
    jcxz .empty
    cmp byte [si], ' '
    jne .tr
    inc si
    dec cx
    jmp .ls
.empty:
    jmp dos_prompt
.tr:
    mov bx, si
    add bx, cx
.ts:
    cmp byte [bx - 1], ' '
    jne .t0
    dec bx
    dec cx
    jmp .ts
.t0:
    mov byte [bx], 0
    push si
.lc:
    mov al, [si]
    cmp al, 'A'
    jb .n
    cmp al, 'Z'
    ja .n
    add byte [si], 32
.n:
    inc si
    loop .lc
    pop si
    mov di, dos_tbl
.f:
    cmp byte [di], 0
    je .bad
    push si
.cmp:
    mov al, [si]
    cmp al, [di]
    jne .ne
    or al, al
    jz .hit
    inc si
    inc di
    jmp .cmp
.ne:
    pop si
.sk:
    inc di                  ; skip the name, its 0 and the handler word
    cmp byte [di - 1], 0
    jne .sk
    add di, 2
    jmp .f
.hit:
    pop si
    jmp [di + 1]
.bad:
    mov si, s_dbad
    call dos_print
    jmp dos_prompt

dos_ver:
    mov si, s_dver
    call dos_print
    jmp dos_prompt

dos_cls:
    call disp_clear
    mov byte [dos_row], 0
    jmp dos_prompt

dos_help:
    mov si, dos_helptx
    call dos_lines
    jmp dos_prompt

dos_dir:
    mov si, s_dcab
    mov al, 1
    jmp dos_ask

dos_dirgo:                  ; one digit + Enter: the drawers with Data (blank ones not shown)
    cmp byte [dos_len], 1
    jne .bad
    mov al, [dos_buf]
    sub al, '0'
    cmp al, 9
    ja .bad
    mov dl, 10
    mul dl
    mov [dos_d], al
    mov byte [dos_i], 0
.l:
    mov ah, [dos_d]
    add ah, [dos_i]
    add ah, 2
    mov al, 0xFF            ; LBA of the label
    call disk_read
    mov al, [sector_buf + 12]
    cmp al, 1
    je .u
    cmp al, 3
    je .u
    cmp al, 4               ; s36: B
    je .u
    cmp al, 2
    jne .n
.u:
    call dos_dline
    mov si, dos_lb
    call dos_print
.n:
    inc byte [dos_i]
    cmp byte [dos_i], 10
    jb .l
    jmp dos_prompt
.bad:
    mov si, s_dinvc
    call dos_print
    jmp dos_prompt

dos_dline:                  ; sector_buf -> dos_lb "00 P Hello World     72" (23 chars)
    push es
    push ds
    pop es
    cld
    mov di, dos_lb
    mov al, [dos_d]
    add al, [dos_i]
    aam                     ; AH = tens, AL = ones
    xchg al, ah
    add ax, '00'
    stosw
    mov al, ' '
    stosb
    mov al, 'P'
    cmp byte [sector_buf + 12], 1
    je .k
    mov al, 'I'
    cmp byte [sector_buf + 12], 3
    je .k
    mov al, 'B'             ; s36
    cmp byte [sector_buf + 12], 4
    je .k
    mov al, 'T'
.k:
    stosb
    mov al, ' '
    stosb
    mov si, sector_buf
    mov cx, 12
    rep movsb
    mov al, ' '
    stosb
    mov ax, [sector_buf + 13]       ; size, 5 digits right-aligned
    cmp word [sector_buf + 15], 0
    je .s
    mov ax, 0xFFFF
.s:
    add di, 4
    mov bx, 10
    mov cx, 5
.d:
    xor dx, dx
    div bx
    add dl, '0'
    mov [di], dl
    dec di
    loop .d
    inc di
    mov cx, 4
.z:
    cmp byte [di], '0'      ; leading zeros -> spaces
    jne .zd
    mov byte [di], ' '
    inc di
    loop .z
.zd:
    mov byte [dos_lb + 23], 0
    pop es
    ret

dos_chtype:                 ; hidden: a drawer P <-> I
    mov si, s_dchd
    mov al, 4
    jmp dos_ask

dos_chgo:                   ; two digits + Enter
    cmp byte [dos_len], 2
    jne .bad
    mov ah, [dos_buf]       ; tens
    sub ah, '0'
    cmp ah, 9
    ja .bad
    mov al, [dos_buf + 1]   ; ones
    sub al, '0'
    cmp al, 9
    ja .bad
    aad                     ; AL = AH * 10 + AL
    mov [dos_chd], al
    call dos_chrd           ; the label -> sector_buf
    mov al, [sector_buf + 12]
    cmp al, 1
    je .ok
    cmp al, 3
    je .ok
    cmp al, 2               ; s37: T -> B: at most 16 KB (on the disk, and on the table if it is open)
    je .t
    cmp al, 4               ; s37: B -> T: not while its B card is set in the CardReader
    jne .nod
    mov si, s_dcard
    call dos_isopen
    jne .ok
    cmp byte [rd_b], 0
    je .ok
    cmp byte [rd_state], 1
    je .say
    jmp .ok
.t:
    mov si, s_bbig
    cmp word [sector_buf + 15], 0
    jne .say
    cmp word [sector_buf + 13], TX_BMAX
    ja .say
    call dos_isopen
    jne .ok
    call tbl_istx
    jne .ok
    cmp word [tx_size], TX_BMAX
    ja .say
    jmp .ok
.nod:
    push es                 ; "No Data in NN"
    push ds
    pop es
    mov di, dos_lb
    mov si, s_dnod
    call dos_cpy
    mov al, [dos_chd]
    aam
    xchg al, ah
    add ax, '00'
    stosw
    xor al, al
    stosb
    pop es
    mov si, dos_lb
.say:
    call dos_print
    jmp dos_prompt
.bad:
    mov si, s_dinvd2
    jmp .say
.ok:
    mov al, [dos_chd]       ; "05 P Paddle      72"
    mov [dos_d], al
    mov byte [dos_i], 0
    call dos_dline
    mov si, dos_lb
    call dos_print
    mov bl, [sector_buf + 12]       ; "Change from P to I" (s37: P <-> I, T <-> B)
    xor bh, bh
    mov al, [s_dkf + bx - 1]
    mov ah, [s_dkt + bx - 1]
    mov [s_dchg + 12], al
    mov [s_dchg + 17], ah
    mov si, s_dchg
    call dos_print
    mov si, s_dyn
    mov al, 5
    jmp dos_ask

dos_chyn:                   ; Y: P <-> I, the label written. Anything else: no change
    cmp byte [dos_len], 1
    jne .no
    mov al, [dos_buf]
    or al, 0x20
    cmp al, 'y'
    jne .no
    call dos_chrd
    mov al, [sector_buf + 12]
    xor al, 1 ^ 3           ; 1 <-> 3 (P / I)
    test al, 1
    jnz .x
    xor al, (1 ^ 3) ^ (2 ^ 4)       ; s37: 2 <-> 4 (T / B)
.x:
    mov [sector_buf + 12], al
    mov bl, al
    mov ah, [dos_chd]
    add ah, 2
    mov al, 0xFF
    call disk_write
    mov si, msg_dwerr
    jc .say
    call dos_isopen         ; the open drawer itself: its kind too
    jne .l
    mov [tbl_kind], bl
    mov byte [dos_kc], 1    ; s37: T / B: the table is drawn again on exit
.l:
    cmp byte [dos_prev], 0  ; s38: the cabinet list at once (it is not under the display)
    jne .lr
    call cab_draw_list      ; the cabinet had focus: the preview (Type) too
    jmp .ld
.lr:
    call cab_list_rows
.ld:
    mov si, s_dchd2
.say:
    call dos_print
.no:
    jmp dos_prompt

dos_isopen:                 ; s37: ZF = 1 when drawer dos_chd is the one open on the table (or in the CardReader)
    push ax
    push dx
    mov al, [dos_prev]
    cmp al, 1
    je .s
    cmp al, 3
    jne .r                  ; (ZF = 0)
.s:
    mov al, [cab_no]
    mov dl, 10
    mul dl
    add al, [cab_sel]
    cmp al, [dos_chd]
.r:
    pop dx
    pop ax
    ret

dos_chrd:                   ; the label of drawer dos_chd -> sector_buf
    mov ah, [dos_chd]
    add ah, 2
    mov al, 0xFF
    jmp disk_read

dos_time:
    mov ah, 0x02
    int 0x1A                ; CH = hour, CL = minute, DH = second (BCD)
    push es
    push ds
    pop es
    cld
    mov di, dos_lb
    mov si, s_dtime
    call dos_cpy
    mov al, ch
    call dos_bcd
    mov al, ':'
    stosb
    mov al, cl
    call dos_bcd
    mov al, ':'
    stosb
    mov al, dh
    call dos_bcd
    xor al, al
    stosb
    pop es
    mov si, dos_lb
    call dos_print
    mov si, s_dntime
    mov al, 2
    jmp dos_ask

dos_timego:                 ; "hh:mm" or "hh:mm:ss"
    mov al, [dos_len]
    or al, al
    jnz .g
    jmp dos_prompt
.g:
    cmp al, 5
    je .ok
    cmp al, 8
    jne .bad
.ok:
    mov si, dos_buf
    call dos_2d
    jc .bad
    cmp al, 0x23
    ja .bad
    mov ch, al
    lodsb
    cmp al, ':'
    jne .bad
    call dos_2d
    jc .bad
    cmp al, 0x59
    ja .bad
    mov cl, al
    xor dh, dh
    cmp byte [dos_len], 5
    je .set
    lodsb
    cmp al, ':'
    jne .bad
    call dos_2d
    jc .bad
    cmp al, 0x59
    ja .bad
    mov dh, al
.set:
    xor dl, dl
    mov ah, 0x03
    int 0x1A
    jmp dos_prompt
.bad:
    mov si, s_dinvt
    call dos_print
    jmp dos_prompt

dos_date:
    mov ah, 0x04
    int 0x1A                ; CH = century, CL = year, DH = month, DL = day (BCD)
    push es
    push ds
    pop es
    cld
    mov di, dos_lb
    mov si, s_ddate
    call dos_cpy
    mov al, ch
    call dos_bcd
    mov al, cl
    call dos_bcd
    mov al, '-'
    stosb
    mov al, dh
    call dos_bcd
    mov al, '-'
    stosb
    mov al, dl
    call dos_bcd
    mov al, ' '
    stosb
    mov al, '('
    stosb
    call dos_wday
    mov bl, al
    xor bh, bh
    mov si, bx
    shl si, 1
    add si, bx
    add si, s_wd
    movsb
    movsb
    movsb
    mov al, ')'
    stosb
    xor al, al
    stosb
    pop es
    mov si, dos_lb
    call dos_print
    mov si, s_dndate
    mov al, 3
    jmp dos_ask

dos_datego:                 ; "yyyy-mm-dd"
    mov al, [dos_len]
    or al, al
    jnz .g
    jmp dos_prompt
.g:
    cmp al, 10
    jne .bad
    mov si, dos_buf
    call dos_2d
    jc .bad
    mov ch, al
    call dos_2d
    jc .bad
    mov cl, al
    lodsb
    cmp al, '-'
    jne .bad
    call dos_2d
    jc .bad
    mov dh, al
    lodsb
    cmp al, '-'
    jne .bad
    call dos_2d
    jc .bad
    mov dl, al
    call dos_year           ; BX = year
    mov al, dh
    call dos_bin            ; AL = month
    or al, al
    jz .bad
    cmp al, 12
    ja .bad
    push bx
    mov bl, al
    xor bh, bh
    mov ah, [s_md + bx - 1] ; AH = days in the month
    pop bx
    cmp al, 2
    jne .dd
    push ax                 ; February: leap year?
    push cx
    push dx
    mov cx, 400
    mov ax, bx
    xor dx, dx
    div cx
    or dx, dx
    jz .lp
    mov cx, 100
    mov ax, bx
    xor dx, dx
    div cx
    or dx, dx
    jz .nl
    test bl, 3
    jnz .nl
.lp:
    pop dx
    pop cx
    pop ax
    inc ah
    jmp .dd
.nl:
    pop dx
    pop cx
    pop ax
.dd:
    mov bh, ah
    mov al, dl
    call dos_bin            ; AL = day
    or al, al
    jz .bad
    cmp al, bh
    ja .bad
    mov ah, 0x05
    int 0x1A
    jmp dos_prompt
.bad:
    mov si, s_dinvd
    call dos_print
    jmp dos_prompt

dos_year:                   ; CH, CL (BCD) -> BX = year
    mov al, ch
    call dos_bin
    mov bl, 100
    mul bl
    mov bx, ax
    mov al, cl
    call dos_bin
    xor ah, ah
    add bx, ax
    ret

dos_wday:                   ; CH CL DH DL (BCD) -> AL = 0 Sun .. 6 Sat. Keeps DI
    push di
    call dos_year
    mov di, bx              ; DI = year
    mov al, dh
    call dos_bin
    mov bl, al              ; BL = month
    mov al, dl
    call dos_bin
    mov bh, al              ; BH = day
    cmp bl, 3
    jae .m
    dec di
.m:
    mov si, di              ; Sakamoto: y + y/4 - y/100 + y/400 + t[m-1] + d
    mov ax, di
    shr ax, 1
    shr ax, 1
    add si, ax
    mov ax, di
    xor dx, dx
    mov cx, 100
    div cx
    sub si, ax
    shr ax, 1
    shr ax, 1
    add si, ax
    mov al, bh
    xor ah, ah
    add si, ax
    xor bh, bh
    mov al, [s_wt + bx - 1]
    add si, ax
    mov ax, si
    xor dx, dx
    mov cx, 7
    div cx
    mov al, dl
    pop di
    ret

dos_2d:                     ; SI = 2 digits -> AL = BCD, SI + 2. CF = 1: not digits. Keeps CX, DX
    lodsb
    sub al, '0'
    cmp al, 9
    ja .no
    mov ah, al
    lodsb
    sub al, '0'
    cmp al, 9
    ja .no
    push cx
    mov cl, 4
    shl ah, cl
    pop cx
    or al, ah
    clc
    ret
.no:
    stc
    ret

dos_bin:                    ; AL = BCD -> AL = 0-99. Keeps CX, DX
    push cx
    mov ah, al
    mov cl, 4
    shr ah, cl
    and al, 0x0F
    aad
    pop cx
    ret

dos_bcd:                    ; AL = BCD -> 2 chars at ES:DI. Keeps CX
    push cx
    mov ah, al
    mov cl, 4
    shr al, cl
    add al, '0'
    stosb
    mov al, ah
    and al, 0x0F
    add al, '0'
    stosb
    pop cx
    ret

dos_cpy:                    ; SI = string -> ES:DI (without its 0)
    lodsb
    or al, al
    jz .r
    stosb
    jmp dos_cpy
.r:
    ret

dos_tbl:                    ; name, 0, handler
    db "ver", 0
    dw dos_ver
    db "dir", 0
    dw dos_dir
    db "cls", 0
    dw dos_cls
    db "help", 0
    dw dos_help
    db "time", 0
    dw dos_time
    db "date", 0
    dw dos_date
    db "basic", 0
    dw bas_enter
    db "exit", 0
    dw dos_leave
    db "chtype", 0          ; (hidden)
    dw dos_chtype
    db 0

dos_head:
    db "TKx86 DOS", 0
    db 0
    db "Type HELP for commands", 0
    db 0xFF
dos_helptx:
    db "ver   Version", 0
    db "dir   List of Data", 0
    db "cls   Clear display", 0
    db "help  This list", 0
    db "time  Show / set time", 0
    db "date  Show / set date", 0
    db "basic BASIC", 0
    db "exit  Back to TKx86", 0
    db 0xFF
s_dprompt       db ">", 0
s_dver          db "TKx86 ver.1", 0
s_dbad          db "Bad command or data name", 0
s_dcab          db "Cabinet No. (0-9)? ", 0
s_dinvc         db "Invalid cabinet number", 0
s_dtime         db "Time is ", 0
s_dntime        db "New time: ", 0
s_dinvt         db "Invalid time", 0
s_ddate         db "Date is ", 0
s_dndate        db "New date: ", 0
s_dinvd         db "Invalid date", 0
s_dchd          db "Drawer No. (00-99)? ", 0
s_dinvd2        db "Invalid drawer number", 0
s_dnod          db "No Data in ", 0
s_dcard         db "PunchCard is set", 0        ; s37
s_dkf           db "PTIB"                       ; s37: chtype, kind 1-4: from
s_dkt           db "IBPT"                       ;   to
s_dchg          db "Change from P to I", 0     ; [12] / [17] patched
s_dyn           db "(Y/N)? ", 0
s_dchd2         db "Type changed", 0
msg_dwerr       db "Disk write error", 0
s_wd            db "SunMonTueWedThuFriSat"
s_wt            db 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4
s_md            db 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31

; ===== UNIT: basic (ここだけ変更可) =====
; TKx86 BASIC, written from scratch (the feature list follows bootBASIC by nanochess as an idea only).
; Opened by "basic" in DOS. Display rows 1-9 = text, row 10 = F-key bar (reversed green):
;   F1 list, F2 run, F3 stop (while running), F4 exit (straight back to TKx86). ESC = stop / exit.
; Lines 1-999 (s36: at most 500 of them in use, else "Out of memory"), a line up to 24 typed chars.
; Variables a-z (16-bit signed, 0 on run).
; Statements: print (items joined by ;), input, goto, if <cond> then <line|statement>, var=expr,
;   for v=a to b [step s] / next [v] (2 deep), end, run, list [a][-b], new, cls (screen), exit,
;   edit n (line n comes back on the input line; ESC on a line with text = cancel the line).
; Expr: + - * / ( ) rnd(n) = 0..n-1, compare = <> < > <= >= (true 1, false 0). Keywords any case.
; Errors: "Syntax error" / "Fatal error" (+ " in N" while running). "Break in N" on stop.
;   s36: cload / csave (direct only, no key works meanwhile; then "Ok"):
;   cload = the B card set in the CardReader is taken in: the program is wiped, then the text is read
;     line by line ("Unknown format (row N)" / "Line too long (row N)", "N lines not loaded").
;   csave = the program, as list writes it (CR LF), becomes the table text: the RAM at WORK_SEG, the drawer
;     on the HDD, and its kind (T -> B), all at once. A new card comes out of the CardReader.
; The program itself is in RAM (BAS_SEG) until power off; only csave writes it to the HDD (a drawer).
; s38: while a program runs the F-key bar goes (10 rows); it comes back with "Ok" (end, Break, error).
;   locate x,y   (run only) x 1-25, y 1-10: where the next print goes. Else "Fatal error".
;   print ... ;  a ";" at the end: no new line (the next print goes on in the same row).
;   get v        the key pressed (not waiting): its ASCII code, arrows -> 28 right, 29 left, 30 up,
;                31 down, other keys / none -> 0.
;   wait n       n x 0.1 s (0-32767). F3 / ESC stop it. Keys pressed meanwhile stay for get.
;   cls          the screen empty (was "clear").
;   "x"          in an expression: the code of the char x (if k="1" then ...).
;   scr(x,y)     (run only) the code of the char on the screen there (32 = space).
;   F3 / ESC (stop) are looked for in the BIOS key buffer, so the other keys stay there for get.
BAS_SEG         equ 0x8000  ; program: line n at n*24 (length byte + up to 23 chars)
BAS_SLOT        equ 24
BAS_MAXL        equ 500     ; s36: lines in use at most (500 x 29 bytes of text < 16 KB)

bas_sp          dw 0        ; stack at the input loop (errors come back here)
bas_on          db 0        ; 1 = the program area is set up
bas_run_f       db 0        ; 1 = running
bas_cur         dw 0        ; line being run
bas_nxt         dw 0        ; line to look for next
bas_fd          db 0        ; FOR depth 0-2
bas_fv          dw 0, 0     ; FOR: variable address
bas_fl          dw 0, 0     ;      limit
bas_fs          dw 0, 0     ;      step
bas_fn          dw 0, 0     ;      line of the FOR
bas_gm          db 0        ; getline: 0 direct, 1 input
bas_ol          db 0        ; output line length
bas_seed        dw 0
bas_cnt         dw 0        ; s36: lines in use
bas_cx          db 0        ; s38: cell 0-25 of the output in the row dos_row (0 = a new row)
bas_bar         db 0        ; s38: 1 = the F-key bar is off (a program runs)
bas_semi        db 0        ; s38: print: 1 = it ended with ";"
bas_nlf         db 0        ; s38: bas_outb: 1 = a new line after it
bas_wt          dw 0        ; s38: wait: the start tick
bas_vars        times 26 dw 0

bas_enter:                  ; DOS "basic"
    cmp byte [bas_on], 0
    jne .k
    call bas_wipe
    mov byte [bas_on], 1
.k:
    xor ah, ah
    int 0x1A
    mov [bas_seed], dx
    mov byte [dos_lim], 9
    mov byte [bas_bar], 0   ; s38
    call bas_cls
    mov si, s_bhead
    call dos_print
bas_ok:
    call bas_nl             ; s38: after "print ...;" the next row
    call bas_baron          ; s38: the F-key bar back (after a program)
    mov si, s_bok
    call dos_print
bas_in:
    mov [bas_sp], sp
    mov byte [bas_run_f], 0
    mov si, s_bnone
    xor bl, bl
    call bas_getline
    cmp al, 1
    jne .f2
    mov si, s_bnone         ; F1: list
    call b_list
    jmp bas_ok
.f2:
    cmp al, 2
    jne .f4
    call bas_run            ; F2: run
    jmp bas_ok
.f4:
    cmp al, 4
    jne .c5
    jmp bas_exit
.c5:
    cmp al, 5               ; ESC on a line with text: the line is dropped
    je bas_in
.ln:
    mov si, dos_buf
    call bas_skip
    cmp byte [si], 0
    je bas_in
    mov al, [si]
    sub al, '0'
    cmp al, 9
    ja .dir
    call bas_num            ; a program line
    cmp ax, 1
    jb .syn
    cmp ax, 999
    ja .syn
    call bas_skip
    mov di, si
    xor cx, cx
.len:
    cmp byte [di], 0
    je .st
    inc di
    inc cx
    jmp .len
.st:
    call bas_store
    jc .mem
    jmp bas_in
.mem:
    mov si, s_bmem          ; s36: the 501st line
    jmp bas_err
.syn:
    jmp bas_syn
.dir:
    mov di, bas_tb          ; direct: run the line from its own buffer
    push es
    push ds
    pop es
.cp:
    lodsb
    stosb
    or al, al
    jnz .cp
    pop es
    mov si, bas_tb
    call bas_exec
    jmp bas_ok

bas_exit:                   ; back to TKx86
    mov sp, [bas_sp]
    mov byte [bas_run_f], 0
    mov byte [bas_bar], 0   ; s38
    mov byte [bas_cx], 0
    mov byte [dos_lim], 10
    jmp dos_leave

bas_wipe:                   ; new: program area empty
    push es
    mov ax, BAS_SEG
    mov es, ax
    xor di, di
    xor ax, ax
    mov cx, 1000 * BAS_SLOT / 2
    cld
    rep stosw
    pop es
    mov [bas_cnt], ax       ; s36: no lines in use
    ret

bas_cls:                    ; text rows empty, F-key bar (s38: not while a program runs)
    call disp_clear
    mov byte [dos_row], 0
    mov byte [bas_cx], 0
    cmp byte [bas_bar], 0
    je bas_bardraw
    ret

bas_nl:                     ; s38: in the middle of a row (after "print ...;"): to the next row
    cmp byte [bas_cx], 0
    je .r
    mov byte [bas_cx], 0
    inc byte [dos_row]
.r:
    ret

bas_baroff:                 ; s38: run: the F-key bar goes, 10 rows for the program
    mov byte [bas_bar], 1
    mov byte [dos_lim], 10
    mov di, (10 * 80 + 14) * 2
    mov cx, 26
    mov ax, (ATTR_CRT << 8) | ' '
    cld
    rep stosw
    ret

bas_baron:                  ; s38: the F-key bar back (9 rows). A text on row 10 moves up first
    cmp byte [bas_bar], 0
    je .r
    mov byte [bas_bar], 0
    cmp byte [dos_row], 10
    jb .d
    call dos_fit            ; (dos_lim = 10: all 10 rows up one)
.d:
    mov byte [dos_lim], 9
    jmp bas_bardraw
.r:
    ret

bas_bardraw:                ; the F-key bar on row 10
    mov di, (10 * 80 + 14) * 2
    mov si, s_bbar
    mov cx, 26
    cld
.l:
    lodsb
    mov ah, ATTR_CRT
    cmp al, ' '
    je .p
    mov ah, ATTR_CUR
    cmp al, '_'
    jne .p
    mov al, ' '
.p:
    stosw
    loop .l
    ret

bas_getline:                ; SI = prompt, BL = 0 direct / 1 input -> dos_buf (0-terminated)
    mov [bas_gm], bl        ; AL: 0 Enter, 1 F1, 2 F2, 3 stop, 4 exit
    call bas_nl             ; s38: the input starts a new row
    xor al, al
    call dos_ask
.w:
    mov ah, 0x01
    int 0x16
    jnz .k
    call dos_blink_poll
    jmp .w
.k:
    xor ah, ah
    int 0x16
    call led_key
    call tx_blink_reset
    xor bl, bl
    cmp al, 0x0D
    je .end
    cmp byte [bas_gm], 0
    jne .in
    mov bl, 1
    cmp ah, 0x3B
    je .end
    mov bl, 2
    cmp ah, 0x3C
    je .end
    mov bl, 4
    cmp ah, 0x3E
    je .end
    cmp al, 0x1B
    jne .ed
    cmp byte [dos_len], 0   ; ESC: exit on an empty line, else drop the line
    je .end
    mov bl, 5
    jmp .end
.in:
    mov bl, 3
    cmp ah, 0x3D
    je .end
    cmp al, 0x1B
    je .end
.ed:
    call dos_edit
    jmp .w
.end:
    mov byte [tx_blink], 0
    call dos_cursor
    inc byte [dos_row]
    mov al, [dos_len]
    xor ah, ah
    mov di, ax
    mov byte [dos_buf + di], 0
    mov al, bl
    ret

bas_store:                  ; AX = line, SI = text, CX = length (0 = delete). s36: CF = 1: 500 lines full
    cmp cx, BAS_SLOT - 1
    ja bas_syn
    push es
    mov bx, BAS_SEG
    mov es, bx
    mov bx, BAS_SLOT
    mul bx
    mov di, ax
    cmp byte [es:di], 0     ; s36: count the lines in use
    jne .old
    jcxz .w                 ; empty -> empty
    cmp word [bas_cnt], BAS_MAXL
    jae .full
    inc word [bas_cnt]
    jmp .w
.old:
    or cx, cx
    jnz .w
    dec word [bas_cnt]      ; a line deleted
.w:
    mov al, cl
    cld
    stosb
    rep movsb
    pop es
    clc
    ret
.full:
    pop es
    stc
    ret

bas_slot:                   ; AX = line, DI = buffer -> its text (0-terminated). CF = 1: empty. Keeps AX
    push ax
    push cx
    push dx
    push si
    push ds
    push es
    push cs
    pop es
    mov cx, BAS_SLOT
    mul cx
    mov si, ax
    mov ax, BAS_SEG
    mov ds, ax
    cld
    lodsb
    mov cl, al
    xor ch, ch
    stc
    jcxz .e
    rep movsb
    mov byte [es:di], 0
    clc
.e:
    pop es
    pop ds
    pop si
    pop dx
    pop cx
    pop ax
    ret

bas_has:                    ; AX = line 1-999 with text? CF = 1: no. Keeps AX
    cmp ax, 1
    jl .no
    cmp ax, 999
    jg .no
    push ax
    push dx
    push ds
    mov dx, BAS_SLOT
    mul dx
    mov si, ax
    mov ax, BAS_SEG
    mov ds, ax
    cmp byte [si], 0
    pop ds
    pop dx
    pop ax
    je .no
    clc
    ret
.no:
    stc
    ret

bas_run:                    ; run from the first line
    call bas_rinit
    cmp byte [bas_run_f], 0
    jne .r                  ; "run" inside a program: start again from the top
    mov byte [bas_run_f], 1
    call bas_baroff         ; s38: the F-key bar goes (10 rows)
.l:
    call bas_brkchk         ; s38: F3 / ESC: stop (other keys stay for get)
    jc .brk
    mov ax, [bas_nxt]
    mov di, bas_tb
.f:
    cmp ax, 999
    ja .done
    call bas_slot
    jnc .go
    inc ax
    jmp .f
.go:
    mov [bas_cur], ax
    inc ax
    mov [bas_nxt], ax
    mov si, bas_tb
    call bas_exec
    cmp byte [bas_run_f], 0
    jne .l
.done:
    mov byte [bas_run_f], 0
.r:
    ret
.brk:
    mov si, s_bbrk
    jmp bas_err

bas_brkchk:                 ; s38: CF = 1 when ESC or F3 waits in the BIOS key buffer (then it is emptied)
    push ax                 ;   The other keys are not taken (get reads them). Keeps the registers
    push dx
    push si
    push di
    push ds
    mov ax, 0x0040
    mov ds, ax
    cli
    mov si, [0x001A]        ; head
    mov di, [0x001C]        ; tail
    mov dx, [0x0082]        ; the end of the buffer
    or dx, dx
    jnz .l
    mov dx, 0x003E
.l:
    cmp si, di
    je .no
    mov ax, [si]
    cmp al, 0x1B            ; ESC
    je .yes
    cmp ax, 0x3D00          ; F3
    je .yes
    add si, 2
    cmp si, dx
    jb .l
    mov si, [0x0080]        ; round to the start of the buffer
    or si, si
    jnz .l
    mov si, 0x001E
    jmp .l
.yes:
    mov [0x001A], di        ; the buffer empty
    sti
    pop ds
    pop di
    pop si
    pop dx
    pop ax
    stc
    ret
.no:
    sti
    pop ds
    pop di
    pop si
    pop dx
    pop ax
    clc
    ret

bas_rinit:                  ; variables 0, no FOR, from line 1
    push es
    push ds
    pop es
    mov di, bas_vars
    xor ax, ax
    mov cx, 26
    cld
    rep stosw
    pop es
    mov [bas_fd], al
    mov word [bas_nxt], 1
    ret

bas_syn:
    mov si, s_bsyn
    jmp bas_err
bas_fat:
    mov si, s_bfat
bas_err:                    ; SI = message (+ " in N" while running), back to the input loop
    call bas_nl             ; s38
    mov byte [bas_ol], 0
    call bas_ostr
    cmp byte [bas_run_f], 0
    je .p
    mov si, s_bin
    call bas_ostr
    mov ax, [bas_cur]
    call bas_onum
.p:
    call bas_oflush
    mov sp, [bas_sp]
    jmp bas_ok

bas_needrun:
    cmp byte [bas_run_f], 0
    je bas_fat
    ret

bas_skip:                   ; SI past spaces
    cmp byte [si], ' '
    jne .r
    inc si
    jmp bas_skip
.r:
    ret

bas_eol:                    ; nothing may follow
    call bas_skip
    cmp byte [si], 0
    jne bas_syn
    ret

bas_lc:                     ; AL -> lower case
    cmp al, 'A'
    jb .r
    cmp al, 'Z'
    ja .r
    add al, 32
.r:
    ret

bas_kw:                     ; DI = keyword (lower case) at SI? CF = 0: yes, SI after it
    push si
.l:
    mov ah, [di]
    or ah, ah
    jz .ok
    mov al, [si]
    call bas_lc
    cmp al, ah
    jne .no
    inc si
    inc di
    jmp .l
.ok:
    add sp, 2
    clc
    ret
.no:
    pop si
    stc
    ret

bas_var:                    ; SI = a-z -> BX = its address, SI + 1 (else Syntax error)
    call bas_skip
    mov al, [si]
    call bas_lc
    sub al, 'a'
    cmp al, 25
    ja bas_syn
    mov ah, [si + 1]        ; one letter only
    or ah, 0x20
    cmp ah, 'a'
    jb .ok
    cmp ah, 'z'
    jbe bas_syn
.ok:
    inc si
    xor ah, ah
    shl ax, 1
    add ax, bas_vars
    mov bx, ax
    ret

bas_num:                    ; SI = digits -> AX. CF = 1: no digit
    xor ax, ax
    mov cl, [si]
    sub cl, '0'
    cmp cl, 9
    ja .no
.l:
    mov cl, [si]
    sub cl, '0'
    cmp cl, 9
    ja .e
    mov bx, 10
    mul bx
    xor ch, ch
    add ax, cx
    inc si
    jmp .l
.e:
    clc
    ret
.no:
    stc
    ret

bas_expect:                 ; AL = the char that must come next
    call bas_skip
    cmp [si], al
    jne bas_syn
    inc si
    ret

; ---- expressions: AX = value (16-bit signed)
bas_expr:                   ; compare
    call bas_add
    call bas_skip
    xor bl, bl
    mov dl, [si]            ; (no compare: AX as it is)
    cmp dl, '='
    jne .n1
    mov bl, 1
    jmp .op1
.n1:
    cmp dl, '<'
    jne .n2
    mov bl, 3
    mov dl, [si + 1]
    cmp dl, '>'
    jne .n1b
    mov bl, 2
    jmp .op2
.n1b:
    cmp dl, '='
    jne .op1
    mov bl, 5
    jmp .op2
.n2:
    cmp dl, '>'
    jne .r
    mov bl, 4
    cmp byte [si + 1], '='
    jne .op1
    mov bl, 6
.op2:
    inc si
.op1:
    inc si
    push ax
    push bx
    call bas_add
    mov cx, ax
    pop bx
    pop dx                  ; DX = left, CX = right
    mov ax, 1
    dec bl
    jz .eq
    dec bl
    jz .ne
    dec bl
    jz .lt
    dec bl
    jz .gt
    dec bl
    jz .le
    cmp dx, cx              ; >=
    jge .r
    jmp .f
.eq:
    cmp dx, cx
    je .r
    jmp .f
.ne:
    cmp dx, cx
    jne .r
    jmp .f
.lt:
    cmp dx, cx
    jl .r
    jmp .f
.gt:
    cmp dx, cx
    jg .r
    jmp .f
.le:
    cmp dx, cx
    jle .r
.f:
    xor ax, ax
.r:
    ret

bas_add:
    call bas_mul
.l:
    call bas_skip
    cmp byte [si], '+'
    je .p
    cmp byte [si], '-'
    je .m
    ret
.p:
    inc si
    push ax
    call bas_mul
    pop cx
    add ax, cx
    jmp .l
.m:
    inc si
    push ax
    call bas_mul
    pop cx
    sub cx, ax
    mov ax, cx
    jmp .l

bas_mul:
    call bas_un
.l:
    call bas_skip
    cmp byte [si], '*'
    je .x
    cmp byte [si], '/'
    je .d
    ret
.x:
    inc si
    push ax
    call bas_un
    pop cx
    imul cx
    jmp .l
.d:
    inc si
    push ax
    call bas_un
    mov cx, ax
    pop ax
    or cx, cx
    jz .z
    cmp cx, -1
    jne .dv
    neg ax
    jmp .l
.dv:
    cwd
    idiv cx
    jmp .l
.z:
    jmp bas_fat             ; division by 0

bas_un:
    call bas_skip
    cmp byte [si], '-'
    jne bas_prim
    inc si
    call bas_un
    neg ax
    ret

bas_prim:
    call bas_skip
    mov al, [si]
    cmp al, '"'             ; s38: "x" = the code of the char x
    jne .p0
    mov al, [si + 1]
    or al, al
    jz .syn
    cmp al, '"'
    je .syn
    cmp byte [si + 2], '"'
    jne .syn
    xor ah, ah
    add si, 3
    ret
.syn:
    jmp bas_syn
.p0:
    cmp al, '('
    jne .n
    inc si
    call bas_expr
    push ax
    mov al, ')'
    call bas_expect
    pop ax
    ret
.n:
    sub al, '0'
    cmp al, 9
    ja .v
    jmp bas_num
.v:
    mov di, kw_rnd
    call bas_kw
    jc .scr
    mov al, '('             ; rnd(n) = 0 .. n-1
    call bas_expect
    call bas_expr
    push ax
    mov al, ')'
    call bas_expect
    pop cx
    cmp cx, 0
    jle bas_fat
    mov ax, [bas_seed]
    mov dx, 25173
    mul dx
    add ax, 13849
    mov [bas_seed], ax
    xor dx, dx
    div cx
    mov ax, dx
    ret
.scr:                       ; s38: scr(x,y) = the code of the char on the screen there (run only)
    mov di, kw_scr
    call bas_kw
    jc .var
    call bas_needrun
    mov al, '('
    call bas_expect
    call bas_expr
    push ax
    mov al, ','
    call bas_expect
    call bas_expr
    push ax
    mov al, ')'
    call bas_expect
    pop dx                  ; y
    pop cx                  ; x
    call bas_xy             ; CX = cell 0-24, DX = row 0-9 (else Fatal error)
    mov al, dl
    inc al
    mov ah, 80
    mul ah
    add ax, cx
    add ax, 15
    shl ax, 1
    mov bx, ax
    mov al, [es:bx]
    xor ah, ah
    ret
.var:
    call bas_var
    mov ax, [bx]
    ret

bas_xy:                     ; s38: CX = x (1-25), DX = y (1-10) -> CX = 0-24, DX = 0-9. Else Fatal error
    dec cx
    cmp cx, 24
    ja .f
    dec dx
    cmp dx, 9
    ja .f
    ret
.f:
    jmp bas_fat

; ---- statements
bas_exec:                   ; SI = one statement (0-terminated)
    call bas_skip
    cmp byte [si], 0
    je .r
    mov bx, bas_tbl
.t:
    cmp byte [bx], 0
    je .as
    mov di, bx
    call bas_kw
    jnc .hit
.s:
    inc bx
    cmp byte [bx - 1], 0
    jne .s
    add bx, 2
    jmp .t
.hit:
    jmp [di + 1]
.as:
    call bas_var            ; var = expr
    push bx
    mov al, '='
    call bas_expect
    call bas_expr
    pop bx
    mov [bx], ax
    jmp bas_eol
.r:
    ret

b_print:
    mov byte [bas_ol], 0
    mov byte [bas_semi], 0
.i:
    call bas_skip
    mov al, [si]
    or al, al
    jz .out
    mov byte [bas_semi], 0  ; s38: an item after the ";"
    cmp al, '"'
    je .str
    call bas_expr
    call bas_onum
    jmp .sep
.str:
    inc si
.sc:
    lodsb
    or al, al
    jz .syn
    cmp al, '"'
    je .sep
    call bas_och
    jmp .sc
.syn:
    jmp bas_syn
.sep:
    call bas_skip
    cmp byte [si], ';'
    jne .out
    inc si
    mov byte [bas_semi], 1  ; s38
    jmp .i
.out:
    call bas_eol
    cmp byte [bas_semi], 0  ; s38: ";" at the end: no new line
    je bas_oflush
    jmp bas_oflush_n

b_locate:                   ; s38: locate x,y (run only)
    call bas_needrun
    call bas_expr
    push ax
    mov al, ','
    call bas_expect
    call bas_expr
    push ax
    call bas_eol
    pop dx
    pop cx
    call bas_xy
    mov [bas_cx], cl
    mov [dos_row], dl
    ret

b_get:                      ; s38: get v (does not wait; 0 = no key)
    call bas_var
    push bx
    call bas_eol
    xor dx, dx
    mov ah, 0x01
    int 0x16
    jz .s
    xor ah, ah
    int 0x16
    call led_key
    xor dx, dx
    or al, al
    jz .x
    cmp al, 0xE0
    je .x
    mov dl, al              ; ASCII
    jmp .s
.x:                         ; arrows as MSX
    mov dl, 28
    cmp ah, 0x4D
    je .s
    mov dl, 29
    cmp ah, 0x4B
    je .s
    mov dl, 30
    cmp ah, 0x48
    je .s
    mov dl, 31
    cmp ah, 0x50
    je .s
    xor dl, dl
.s:
    pop bx
    mov [bx], dx
    ret

b_wait:                     ; s38: wait n: n x 0.1 s (ticks = n * 1.82). F3 / ESC: Break
    call bas_expr
    push ax
    call bas_eol
    pop ax
    or ax, ax
    jns .ok
    jmp bas_fat
.ok:
    mov cx, 182
    mul cx
    add ax, 50
    adc dx, 0
    mov cx, 100
    div cx
    mov bx, ax              ; BX = ticks
    xor ah, ah
    int 0x1A
    mov [bas_wt], dx
.l:
    call bas_brkchk
    jc .brk
    xor ah, ah
    int 0x1A
    sub dx, [bas_wt]
    cmp dx, bx
    jb .l
    ret
.brk:
    mov si, s_bbrk
    jmp bas_err

b_cls:                      ; s38: cls (was "clear")
    call bas_eol
    jmp bas_cls

b_input:
    call bas_var
    call bas_eol
    push bx
    mov si, s_bq
    mov bl, 1
    call bas_getline
    cmp al, 3
    jne .k
    mov si, s_bbrk
    jmp bas_err
.k:
    mov si, dos_buf
    call bas_expr
    call bas_eol
    pop bx
    mov [bx], ax
    ret

b_goto:
    call bas_needrun
    call bas_expr
    call bas_eol
bas_jump:                   ; AX = line that must exist
    call bas_has
    jc bas_fat
    mov [bas_nxt], ax
    ret

b_if:
    call bas_expr
    push ax
    call bas_skip
    mov di, kw_then
    call bas_kw
    pop ax
    jc .syn
    or ax, ax
    jz .r                   ; false: the rest is skipped
    call bas_skip
    mov al, [si]
    sub al, '0'
    cmp al, 9
    ja bas_exec             ; then <statement>
    call bas_needrun        ; then <line>
    call bas_num
    call bas_eol
    jmp bas_jump
.syn:
    jmp bas_syn
.r:
    ret

b_for:
    call bas_needrun
    call bas_var
    push bx
    mov al, '='
    call bas_expect
    call bas_expr
    pop bx
    mov [bx], ax
    push bx
    call bas_skip
    mov di, kw_to
    call bas_kw
    jc .syn
    call bas_expr
    push ax                 ; limit
    mov dx, 1
    call bas_skip
    mov di, kw_step
    call bas_kw
    jc .e
    call bas_expr
    mov dx, ax
.e:
    push dx
    call bas_eol
    pop dx                  ; step
    pop cx                  ; limit
    pop bx                  ; variable
    mov al, [bas_fd]        ; the same variable again: that frame is used again
    or al, al
    jz .new
    cmp [bas_fv], bx
    jne .a1
    xor al, al
    jmp .new
.a1:
    cmp al, 2
    jb .new
    cmp [bas_fv + 2], bx
    jne .full
    mov al, 1
.new:
    cmp al, 2
    jae .full
    xor ah, ah
    mov di, ax
    shl di, 1
    mov [bas_fv + di], bx
    mov [bas_fl + di], cx
    mov [bas_fs + di], dx
    mov bx, [bas_cur]
    mov [bas_fn + di], bx
    inc al
    mov [bas_fd], al
    ret
.full:
    jmp bas_fat             ; 3 deep
.syn:
    jmp bas_syn

b_next:
    call bas_needrun
    mov al, [bas_fd]
    or al, al
    jz .fat                 ; NEXT without FOR
    dec al
    xor ah, ah
    mov di, ax
    shl di, 1
    call bas_skip
    cmp byte [si], 0
    je .go
    push di
    call bas_var
    pop di
    cmp bx, [bas_fv + di]
    jne .fat
    call bas_eol
.go:
    mov bx, [bas_fv + di]
    mov ax, [bx]
    add ax, [bas_fs + di]
    mov [bx], ax
    cmp word [bas_fs + di], 0
    jl .dn
    cmp ax, [bas_fl + di]
    jg .end
    jmp .again
.dn:
    cmp ax, [bas_fl + di]
    jl .end
.again:
    mov ax, [bas_fn + di]
    inc ax
    mov [bas_nxt], ax
    ret
.end:
    dec byte [bas_fd]
    ret
.fat:
    jmp bas_fat

b_end:
    call bas_eol
    mov byte [bas_run_f], 0
    ret

b_run:
    call bas_eol
    jmp bas_run

b_list:                     ; list / list a / list a-b / list -b / list a-
    mov word [bas_la], 1
    mov word [bas_lb], 999
    call bas_skip
    cmp byte [si], '-'
    je .to
    call bas_num
    jc .go
    mov [bas_la], ax
    mov [bas_lb], ax
    call bas_skip
    cmp byte [si], '-'
    jne .go
    mov word [bas_lb], 999
.to:
    inc si
    call bas_skip
    call bas_num
    jc .go
    mov [bas_lb], ax
.go:
    call bas_eol
    mov ax, [bas_la]
.l:
    cmp ax, [bas_lb]
    ja .r
    cmp ax, 999
    ja .r
    mov di, bas_lt
    call bas_slot
    jc .n
    push ax
    mov byte [bas_ol], 0
    call bas_onum
    mov al, ' '
    call bas_och
    mov si, bas_lt
    call bas_ostr
    call bas_oflush
    pop ax
.n:
    inc ax
    jmp .l
.r:
    ret

b_new:
    call bas_eol
    call bas_wipe
    call bas_rinit
    mov byte [bas_run_f], 0
    ret

b_exit:
    call bas_eol
    jmp bas_exit

b_edit:                     ; edit n: "n text" on the next input line (s38: direct only)
    cmp byte [bas_run_f], 0
    je .d
    jmp bas_fat
.d:
    call bas_skip
    call bas_num
    jc .syn
    push ax
    call bas_eol
    pop ax
    call bas_has
    jc .fat
    mov di, bas_lt
    call bas_slot
    mov byte [bas_ol], 0
    call bas_onum
    mov al, ' '
    call bas_och
    mov si, bas_lt
    call bas_ostr
    mov bl, [bas_ol]
    xor bh, bh
    mov byte [bas_ob + bx], 0
    mov byte [bas_ol], 0
    mov word [dos_pre], bas_ob
    mov sp, [bas_sp]
    jmp bas_in
.syn:
    jmp bas_syn
.fat:
    jmp bas_fat

; ---- s36: cload / csave
cl_pos          dw 0        ; cload: offset of the next row in the text
cl_row          dw 0        ; row number (1 ..)
cl_err          dw 0        ; rows not loaded
cl_s0           dw 0
cl_ln           dw 0
cl_long         db 0        ; 1 = the row did not fit cl_buf (too long anyway)
cl_buf          times 34 db 0

b_cload:                    ; the B card in the CardReader -> the program
    call bas_eol
    cmp byte [bas_run_f], 0
    je .d
    jmp bas_fat             ; not inside a program
.d:
    mov si, s_bnocard
    cmp byte [rd_state], 1
    jne .say
    cmp byte [rd_b], 0
    je .say
    mov si, s_bbig
    cmp word [tx_size], TX_BMAX
    ja .say
    call rd_cload_anim      ; the card goes in
    call bas_wipe           ; the program goes (as MSX)
    call bas_rinit
    xor ax, ax
    mov [cl_pos], ax
    mov [cl_row], ax
    mov [cl_err], ax
.row:
    mov si, [cl_pos]
    cmp si, [tx_size]
    jb .r1
    jmp .end
.r1:
    inc word [cl_row]
    mov di, cl_buf          ; the row (up to LF) -> cl_buf
    xor cx, cx
    mov byte [cl_long], 0
.c:
    cmp si, [tx_size]
    jae .ce
    call tx_peek
    inc si
    cmp al, 0x0A
    je .ce
    cmp cx, 31
    jb .cs
    mov byte [cl_long], 1
    jmp .cn
.cs:
    mov [di], al
    inc di
.cn:
    inc cx
    jmp .c
.ce:
    mov [cl_pos], si
    mov byte [di], 0
    cmp byte [cl_long], 0   ; a CR at the end goes
    jne .t
    cmp di, cl_buf
    je .t
    cmp byte [di - 1], 0x0D
    jne .t
    mov byte [di - 1], 0
.t:
    mov si, cl_buf
    call bas_skip
    cmp byte [si], 0
    je .row                 ; an empty row: nothing
    mov al, [si]            ; the line number: 1-3 digits, 1-999
    sub al, '0'
    cmp al, 9
    ja .unk
    mov [cl_s0], si
    call bas_num
    mov bx, si
    sub bx, [cl_s0]
    cmp bx, 3
    ja .unk
    cmp ax, 1
    jb .unk
    cmp ax, 999
    ja .unk
    mov [cl_ln], ax
    call bas_skip
    cmp byte [cl_long], 0
    jne .long
    mov di, si
    xor cx, cx
.len:
    cmp byte [di], 0
    je .ld
    inc di
    inc cx
    jmp .len
.ld:
    cmp cx, BAS_SLOT - 1
    ja .long
    mov ax, [cl_ln]
    call bas_store
    jc .mem
    jmp .row
.unk:
    mov si, s_bunk
    jmp .bad
.long:
    mov si, s_blong
.bad:
    inc word [cl_err]
    mov byte [bas_ol], 0
    call bas_ostr
    mov ax, [cl_row]
    call bas_onum
    mov al, ')'
    call bas_och
    call bas_oflush
    jmp .row
.mem:
    call rd_flush
    mov si, s_bmem          ; the 501st line: stop (500 lines stay)
    jmp bas_err
.end:
    mov ax, [cl_err]
    or ax, ax
    jz .done
    mov byte [bas_ol], 0
    call bas_onum
    mov si, s_bnl1
    cmp word [cl_err], 1
    je .s1
    mov si, s_bnln
.s1:
    call bas_ostr
    call bas_oflush
.done:
    jmp rd_flush            ; keys pressed meanwhile are thrown away
.say:
    mov byte [bas_ol], 0
    call bas_ostr
    jmp bas_oflush

b_csave:                    ; the program -> the table text, the drawer (HDD), kind B, a new card
    call bas_eol
    cmp byte [bas_run_f], 0
    je .d
    jmp bas_fat
.d:
    mov al, [dos_prev]      ; a T / B on the table (the table or the CardReader had focus)
    cmp al, 1
    je .t
    cmp al, 3
    jne .no
.t:
    call tbl_istx
    je .ok
.no:
    mov si, s_bnotx
    mov byte [bas_ol], 0
    call bas_ostr
    jmp bas_oflush
.ok:
    mov byte [cs_old], 0    ; a B card set: it is pushed out (its bytes kept first)
    cmp byte [dos_prev], 3
    jne .b
    cmp byte [rd_state], 1
    jne .b
    mov byte [cs_old], 1
    mov cx, [rd_lt]
    mov [cs_olt], cx
    xor si, si
    mov di, cs_obuf
    jcxz .b
.cp:
    call tx_peek
    mov [di], al
    inc si
    inc di
    loop .cp
.b:
    call cs_build           ; the text -> WORK_SEG, tx_size
    mov ax, [tx_size]       ; the table: B, Tx Mode from the top
    add ax, 7
    mov cl, 3
    shr ax, cl
    mov [tbl_rows], ax
    mov byte [tbl_kind], 4
    xor ax, ax
    mov [tbl_cur], ax
    mov [tx_cur], ax
    mov [tx_top], ax
    mov [tx_want], ax
    mov word [tx_lim], TX_BMAX
    mov byte [dos_list], 1  ; the cabinet shows B on exit
    mov byte [dos_tx], 1    ; the table is drawn again on exit
    call rd_csave_anim      ; the new card comes out
    mov byte [tx_blink], 0  ; the table shows the new text at once (no cursor while in BASIC)
    call tx_fix
    call tx_draw
    call tx_save            ; data sectors, then the label size
    jc .we
    mov bl, [cab_sel]       ; the kind: B
    call cab_label_read
    mov byte [sector_buf + 12], 4
    call lbl_write
    jc .we
    call cab_list_rows      ; the cabinet shows B at once
    jmp rd_flush
.we:
    call rd_flush
    mov si, msg_dwerr
    jmp bas_err

cs_build:                   ; the program as "n text" CR LF lines -> WORK_SEG:0000, tx_size
    xor di, di              ; DI = offset in WORK_SEG
    mov ax, 1
.l:
    cmp ax, 999
    ja .e
    push di
    mov di, bas_lt
    call bas_slot           ; keeps AX. CF = 1: empty
    pop di
    jc .n
    push ax
    push di
    mov di, cl_buf          ; "n text" -> cl_buf
    call ul_num
    mov byte [di], ' '
    inc di
    mov si, bas_lt
.cp:
    lodsb
    mov [di], al
    inc di
    or al, al
    jnz .cp
    pop di
    mov si, cl_buf
.w:
    lodsb
    or al, al
    jz .cr
    push si
    mov si, di
    call tx_poke
    pop si
    inc di
    jmp .w
.cr:
    mov si, di
    mov al, 0x0D
    call tx_poke
    inc si
    mov al, 0x0A
    call tx_poke
    add di, 2
    pop ax
.n:
    inc ax
    jmp .l
.e:
    mov [tx_size], di
    ret

; ---- output line (25 chars at most)
bas_och:                    ; AL -> the output line
    push bx
    mov bl, [bas_ol]
    cmp bl, 25
    jae .r
    xor bh, bh
    mov [bas_ob + bx], al
    inc byte [bas_ol]
.r:
    pop bx
    ret

bas_ostr:                   ; SI = string -> the output line
    lodsb
    or al, al
    jz .r
    call bas_och
    jmp bas_ostr
.r:
    ret

bas_onum:                   ; AX = signed number -> the output line
    or ax, ax
    jns .p
    push ax
    mov al, '-'
    call bas_och
    pop ax
    neg ax
.p:
    xor cx, cx
    mov bx, 10
.d:
    xor dx, dx
    div bx
    push dx
    inc cx
    or ax, ax
    jnz .d
.o:
    pop ax
    add al, '0'
    call bas_och
    loop .o
    ret

bas_oflush:                 ; the output line -> the display, then a new line
    mov byte [bas_nlf], 1
    jmp bas_outb
bas_oflush_n:               ; s38: the same, no new line (print ...;)
    mov byte [bas_nlf], 0
bas_outb:                   ; s38: from cell bas_cx of row dos_row (a new row: scrolls if needed)
    mov bl, [bas_ol]
    xor bh, bh
    mov byte [bas_ob + bx], 0
    mov byte [bas_ol], 0
    cmp byte [bas_cx], 0
    jne .w
    call dos_fit
.w:
    mov al, [bas_cx]
    call dos_di
    mov si, bas_ob
    mov ah, ATTR_CRT
    cld
.c:
    cmp byte [bas_cx], 25   ; the rest of a long line is cut
    jae .e
    lodsb
    or al, al
    jz .e
    stosw
    inc byte [bas_cx]
    jmp .c
.e:
    cmp byte [bas_nlf], 0
    je .r
    inc byte [dos_row]
    mov byte [bas_cx], 0
.r:
    ret

bas_la          dw 0
bas_lb          dw 0
bas_tbl:
    db "print", 0
    dw b_print
    db "input", 0
    dw b_input
    db "goto", 0
    dw b_goto
    db "if", 0
    dw b_if
    db "for", 0
    dw b_for
    db "next", 0
    dw b_next
    db "end", 0
    dw b_end
    db "run", 0
    dw b_run
    db "list", 0
    dw b_list
    db "new", 0
    dw b_new
    db "cls", 0             ; s38 (was clear)
    dw b_cls
    db "locate", 0          ; s38
    dw b_locate
    db "get", 0             ; s38
    dw b_get
    db "wait", 0            ; s38
    dw b_wait
    db "exit", 0
    dw b_exit
    db "edit", 0
    dw b_edit
    db "cload", 0           ; s36
    dw b_cload
    db "csave", 0           ; s36
    dw b_csave
    db 0
kw_then         db "then", 0
kw_to           db "to", 0
kw_step         db "step", 0
kw_rnd          db "rnd", 0
kw_scr          db "scr", 0             ; s38
s_bhead         db "TKx86 BASIC", 0
s_bok           db "Ok", 0
s_bnone         db 0
s_bq            db "? ", 0
s_bsyn          db "Syntax error", 0
s_bfat          db "Fatal error", 0
s_bbrk          db "Break", 0
s_bin           db " in ", 0
s_bbar          db "  list  run_  stop  exit  "   ; 26 cells, "_" = a green space
s_bmem          db "Out of memory", 0           ; s36
s_bnocard       db "No B card in CardReader", 0
s_bbig          db "Text too large (max 16KB)", 0
s_bnotx         db "No Tx Mode Data on Table", 0
s_bunk          db "Unknown format (row ", 0
s_blong         db "Line too long (row ", 0
s_bnl1          db " line not loaded", 0
s_bnln          db " lines not loaded", 0

; ===== UNIT: frame (shared) =====
; Swap a window frame between thin and double-line by translating border chars.
; s34: the frame with the focus (thick) is yellow, a thin frame white. frame_xlat_keep takes the colour
; from fx_attr (the DOS display: thick but white). The arrows of the table are always yellow (scr_init);
; the thin line between them is yellow with the focus.
ATTR_FOCUS      equ 0x0E    ; yellow (= ATTR_EDIT)
fx_attr         db ATTR_DEFAULT
CAB_OFS         equ (12 * 80 + 51) * 2      ; cabinet frame: rows 12-24, cols 51-79
CAB_DIM         equ (13 << 8) | 29          ; height, width
TBL_OFS         equ (12 * 80 + 13) * 2      ; table frame:   rows 12-24, cols 13-49
TBL_DIM         equ (13 << 8) | 37

cab_thick:
    mov di, CAB_OFS
    mov dx, CAB_DIM
    mov si, thick_tbl
    jmp frame_xlat
cab_thin:
    mov di, CAB_OFS
    mov dx, CAB_DIM
    mov si, thin_tbl
    jmp frame_xlat
tbl_thick:
    mov di, TBL_OFS
    mov dx, TBL_DIM
    mov si, thick_tbl
    call frame_xlat
    mov di, (16 * 80 + 49) * 2  ; the 5 cells between the arrows stay thin
    mov cx, 5
.s:
    mov byte [es:di], 0xB3
    add di, 160
    loop .s
    ret
tbl_thin:
    mov di, TBL_OFS
    mov dx, TBL_DIM
    mov si, thin_tbl
    jmp frame_xlat

frame_xlat:                 ; in: DI = top-left cell, DH = height, DL = width, SI = table
    mov byte [fx_attr], ATTR_FOCUS      ; thick = yellow, thin = white
    cmp si, thick_tbl
    je frame_xlat_keep
    mov byte [fx_attr], ATTR_DEFAULT
frame_xlat_keep:            ; the same, the colour = fx_attr as it is
    push bp                 ; only the border cells change (the text inside stays as it is)
    mov bp, si
    mov ch, dh              ; CH = rows left
.row:
    push di
    mov cl, dl
    cmp ch, dh
    je .full                ; top row
    cmp ch, 1
    je .full                ; bottom row
    call .x                 ; left edge
    mov al, dl
    dec al
    xor ah, ah
    shl ax, 1
    add di, ax
    call .x                 ; right edge
    jmp .nr
.full:
    call .x
    add di, 2
    dec cl
    jnz .full
.nr:
    pop di
    add di, 160
    dec ch
    jnz .row
    pop bp
    ret
.x:                         ; the cell at ES:DI through the table
    mov al, [es:di]
    mov si, bp
    mov bx, 6
.f:
    cmp al, [si]
    je .h
    cmp al, [si + 1]        ; already the new char: only the colour
    je .a
    add si, 2
    dec bx
    jnz .f
    ret
.h:
    mov al, [si + 1]
    mov [es:di], al
.a:
    mov al, [fx_attr]
    mov [es:di + 1], al
    ret

thick_tbl:                  ; from, to (6 pairs)
    db 0xB3, 0xBA, 0xC4, 0xCD, 0xDA, 0xC9, 0xBF, 0xBB, 0xC0, 0xC8, 0xD9, 0xBC
thin_tbl:
    db 0xBA, 0xB3, 0xCD, 0xC4, 0xC9, 0xDA, 0xBB, 0xBF, 0xC8, 0xC0, 0xBC, 0xD9

; ===== UNIT: disk =====
; The TKx86 disk = the boot drive (DL from the boot sector, kept in dk_drv).
;   LBA 0 boot sector | 1-511 TKx86 | 512 + d*256 .. +255 drawer d (0-99), the last sector = its label.
; disk_read  AX = LBA -> sector_buf.  disk_write AX = LBA, sector_buf -> disk.  CF = 1: failed (3 tries).
; INT 13h AH=42h / 43h when the BIOS has them, else CHS AH=02h / 03h. A failed read leaves sector_buf = 00.
; Label sector: name 12 | kind 1 (1 = P, 2 = T, 3 = I, 4 = B, else empty) | size 4 | description 120 | 0 x 375.
dk_drv          db 0x80     ; the boot drive
dk_ext          db 0        ; 1 = AH=42h / 43h work
dk_op           db 0        ; 0 = read, 1 = write
dk_spt          dw 63       ; CHS geometry (only used without AH=42h)
dk_heads        dw 16
dk_dap          db 16, 0    ; AH=42h / 43h packet: 1 sector, sector_buf
                dw 1
                dw sector_buf
dk_dap_seg      dw 0
dk_dap_lba      dw 0, 0, 0, 0

disk_init:                  ; LBA functions? CHS geometry. dk_drv is set
    mov byte [dk_ext], 0
    mov ah, 0x41
    mov bx, 0x55AA
    mov dl, [dk_drv]
    int 0x13
    jc .c
    cmp bx, 0xAA55
    jne .c
    test cl, 1
    jz .c
    mov byte [dk_ext], 1
.c:
    push es
    mov ah, 0x08
    mov dl, [dk_drv]
    xor di, di
    int 0x13
    pop es
    jc .r
    mov al, cl
    and ax, 0x003F
    jz .r                   ; keep 63 / 16
    mov [dk_spt], ax
    mov al, dh
    xor ah, ah
    inc ax
    mov [dk_heads], ax
.r:
    ret

disk_read:
    mov byte [dk_op], 0
    jmp dk_rw
disk_write:
    mov byte [dk_op], 1
dk_rw:                      ; AX = LBA. Keeps the registers
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    mov di, 3               ; tries
.try:
    cmp byte [dk_ext], 0
    je .chs
    mov [dk_dap_lba], ax
    mov [dk_dap_seg], cs
    push ax
    mov si, dk_dap
    mov dl, [dk_drv]
    mov ah, 0x42
    add ah, [dk_op]         ; 42h read / 43h write
    xor al, al              ; (43h: no verify)
    int 0x13
    pop ax
    jnc .ok
    jmp .again
.chs:
    push ax
    xor dx, dx
    div word [dk_spt]
    inc dx
    mov cl, dl              ; sector
    xor dx, dx
    div word [dk_heads]     ; AX = cylinder, DX = head
    cmp ax, 1024
    jae .big
    mov ch, al
    mov bl, ah
    ror bl, 1
    ror bl, 1
    and bl, 0xC0
    or cl, bl
    mov dh, dl
    mov dl, [dk_drv]
    push cs
    pop es
    mov bx, sector_buf
    mov ah, 0x02
    add ah, [dk_op]         ; 02h read / 03h write
    mov al, 1
    int 0x13
    pop ax
    jnc .ok
    jmp .again
.big:
    pop ax
    jmp .fail
.again:
    dec di
    jz .fail
    push ax
    xor ah, ah
    mov dl, [dk_drv]
    int 0x13                ; reset, try again
    pop ax
    jmp .try
.fail:
    cmp byte [dk_op], 0
    jne .f1
    push cs                 ; a failed read: sector_buf = 00
    pop es
    mov di, sector_buf
    mov cx, 256
    xor ax, ax
    cld
    rep stosw
.f1:
    stc
    jmp .out
.ok:
    clc
.out:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

lbl_write:                  ; sector_buf -> the label of drawer cab_no*10 + cab_sel. CF = 1: failed
    mov al, [cab_no]
    mov dl, 10
    mul dl
    add al, [cab_sel]
    add al, 2               ; LBA = (d + 2) * 256 + 255
    mov ah, al
    mov al, 0xFF
    jmp disk_write

bss_clear:                  ; the .bss area = 00 (the boot sector does not clear memory)
    push es
    push ds
    pop es
    mov di, bss_start
    mov cx, bss_end - bss_start
    xor al, al
    cld
    rep stosb
    pop es
    ret

init_screen_data:   ; 25 rows x 80 cols, one row per line
    db 1,0xDA, 10,0xC4, 1,0xBF, 1,' ', 1,0xDA, 26,0xC4, 1,0xBF, 1,' ', 1,0xDA, 36,0xC4, 1,0xBF   ; 00
    db 1,0xB3, 1,0xDE, 7,0xF0, 1,0x07, 1,0xDD, 1,0xB3, 1,' ', 1,0xB3, 26,' ', 1,0xB3, 1,' ', 1,0xB3, 22,' ', 1,'[', 1,' ', 1,'T', 1,'K', 1,'x', 1,'8', 1,'6', 1,' ', 1,']', 5,' ', 1,0xB3   ; 01
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 26,' ', 1,0xB3, 1,' ', 1,0xB3, 1,' ', 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 19,' ', 1,0xB3   ; 02
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 26,' ', 1,0xB3, 1,' ', 1,0xB3, 1,' ', 1,0xC3, 3,0xC4, 1,0xC2, 4,0xC4, 1,0xC1, 2,0xC4, 1,0xC2, 2,0xC4, 1,0xB4, 2,' ', 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,' ', 1,0xB3   ; 03
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 26,' ', 1,0xB3, 1,' ', 1,0xB3, 1,' ', 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 1,0xD2, 1,0xD3, 2,' ', 2,'-', 1,'+', 3,'-', 1,'+', 3,'-', 1,'+', 3,'-', 1,'+', 1,'-', 1,' ', 1,0xB3   ; 04
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 26,' ', 1,0xB3, 1,' ', 1,0xC3, 18,0xC4, 1,0xC2, 5,0xC4, 1,0xC2, 7,0xC4, 1,0xC2, 1,0xC4, 1,0xC2, 1,0xC4, 1,0xB4   ; 05
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 26,' ', 1,0xB3, 1,' ', 1,0xC0, 18,0xC4, 1,0xC1, 5,0xC4, 1,0xC1, 7,0xC4, 1,0xC1, 1,0xC4, 1,0xC1, 1,0xC4, 1,0xD9   ; 06
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 26,' ', 1,0xB3, 39,' '   ; 07
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 26,' ', 1,0xB3, 39,' '   ; 08
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 26,' ', 1,0xB3, 39,' '   ; 09
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 26,' ', 1,0xB3, 39,' '   ; 10
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xC0, 26,0xC4, 1,0xD9, 39,' '   ; 11
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xDA, 1,0xC4, 1,' ', 1,'[', 1,' ', 1,'T', 1,'a', 1,'b', 1,'l', 1,'e', 9,' ', 1,']', 1,' ', 15,0xC4, 1,0xBF, 1,' ', 1,0xDA, 1,0xC4, 1,' ', 1,'[', 1,' ', 1,'C', 1,'a', 1,'b', 1,'i', 1,'n', 1,'e', 1,'t', 1,' ', 1,'N', 1,'o', 1,'.', 1,' ', 1,'0', 1,' ', 1,']', 1,' ', 7,0xC4, 1,0xBF   ; 12
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 37,' ', 1,0xB3, 27,' ', 1,0xB3   ; 13
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 35,' ', 1,0x18, 1,' ', 1,0xB3, 27,' ', 1,0xB3   ; 14
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 37,' ', 1,0xB3, 27,' ', 1,0xB3   ; 15
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 35,' ', 1,0xB3, 1,' ', 1,0xB3, 27,' ', 1,0xB3   ; 16
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 35,' ', 1,0xB3, 1,' ', 1,0xB3, 27,' ', 1,0xB3   ; 17
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 35,' ', 1,0xB3, 1,' ', 1,0xB3, 27,' ', 1,0xB3   ; 18
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 35,' ', 1,0xB3, 1,' ', 1,0xB3, 27,' ', 1,0xB3   ; 19
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 35,' ', 1,0xB3, 1,' ', 1,0xB3, 27,' ', 1,0xB3   ; 20
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 37,' ', 1,0xB3, 27,' ', 1,0xB3   ; 21
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 35,' ', 1,0x19, 1,' ', 1,0xB3, 27,' ', 1,0xB3   ; 22
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xB3, 37,' ', 1,0xB3, 27,' ', 1,0xB3   ; 23
    db 1,0xB3, 10,' ', 1,0xB3, 1,' ', 1,0xC0, 35,0xC4, 1,0xD9, 1,' ', 1,0xC0, 27,0xC4, 1,0xD9   ; 24
    db 0

font_tbl:                   ; first char, count, glyph data (0 = end)
    db 0xD0, 4
    dw custom_font_data
    db 0xBA, 3
    dw thick_ba
    db 0xC8, 2
    dw thick_c8
    db 0xCD, 1
    dw thick_cd
    db 0, 0

; thick frame: vertical 4 dots wide (cols 2-5), horizontal 3 dots high (rows 6-8)
thick_ba:                   ; vertical
    times 16 db 0x3C
thick_bb:                   ; top right
    times 6 db 0
    times 3 db 0xFC
    times 7 db 0x3C
thick_bc:                   ; bottom right
    times 6 db 0x3C
    times 3 db 0xFC
    times 7 db 0
thick_c8:                   ; bottom left
    times 6 db 0x3C
    times 3 db 0x3F
    times 7 db 0
thick_c9:                   ; top left
    times 6 db 0
    times 3 db 0x3F
    times 7 db 0x3C
thick_cd:                   ; horizontal
    times 6 db 0
    times 3 db 0xFF
    times 7 db 0

custom_font_data:           ; LED: a 12-dot circle in the middle of 2 cells (16 x 16), 2 dots of room around
; 0xD0: on, left half
led_on_left:
    db 0x00, 0x00, 0x03, 0x0F, 0x1F, 0x1F, 0x3F, 0x3F
    db 0x3F, 0x3F, 0x1F, 0x1F, 0x0F, 0x03, 0x00, 0x00

; 0xD1: on, right half
led_on_right:
    db 0x00, 0x00, 0xC0, 0xF0, 0xF8, 0xF8, 0xFC, 0xFC
    db 0xFC, 0xFC, 0xF8, 0xF8, 0xF0, 0xC0, 0x00, 0x00

; 0xD2: off, left half
led_off_left:
    db 0x00, 0x00, 0x03, 0x0C, 0x10, 0x10, 0x20, 0x20
    db 0x20, 0x20, 0x10, 0x10, 0x0C, 0x03, 0x00, 0x00

; 0xD3: off, right half
led_off_right:
    db 0x00, 0x00, 0xC0, 0x30, 0x08, 0x08, 0x04, 0x04
    db 0x04, 0x04, 0x08, 0x08, 0x30, 0xC0, 0x00, 0x00

section .bss
bss_start:
sector_buf      resb 512
rowbuf          resb 8
edit_buf        resb 8
pn_name         resb 12     ; panel: Name, then Note (contiguous; space-filled)
pn_note         resb 120
dos_buf         resb 26     ; DOS: the typed line
dos_lb          resb 26     ; DOS: a line to print
dos_sv_disp     resw 12 * 28    ; DOS: the display (with frame) before F10
dos_sv_leg      resw 3 * 36     ; DOS: the F-key legend before F10
bas_tb          resb 32     ; BASIC: the statement being run
bas_lt          resb 32     ; BASIC: a line for list
bas_ob          resb 26     ; BASIC: the output line
usb_buf         resb 512 + 2    ; USB: one sector (+2: FAT16 reads a word past the end)
ul_txt          resb 32         ; USB: a log line being built
run_ivt         resw 512        ; Run: the IVT before the program
run_cur         resw 1          ; Run: the table row
run_pic         resb 1          ; Run: PIC mask
bss_end:
run_sum         resw 1          ; Run: checksum of 0100 .. bss_end (outside the area it checks)
