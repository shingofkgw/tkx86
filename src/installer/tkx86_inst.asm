; =============================================================================
; TKx86 ver.1 Installer (inst.bin = 64 sectors: boot sector + installer program)
; Build : nasm -f bin tkx86_inst.asm -o inst.bin
;         nasm -f bin tkx86_setup.asm -o tkx86set.img   (inst.bin + tkx86.img)
;         nasm -f bin tkx86_iso.asm -o tkx86_setup.iso  (isolinux + memdisk + tkx86set.img)
; Image : LBA 0 boot sector (partition table: one active partition, type 7Fh, LBA 1 - end)
;         LBA 1-63 installer (loaded to 1000:0100)
;         LBA 64 - : tkx86.img as it is (26,112 sectors)
;         On the USB / CD the image is the file TKX86SET.IMG; MEMDISK puts it in memory as a disk
;         (the boot drive, DL). The real disks get the next numbers.
; Target: the first hard disk (80h-...) that is not the boot drive and not the installer USB
;         (a FAT volume with TKX86SET.IMG or LDLINUX.SYS in its top folder). No choice screen.
; Copy  : 64 sectors per transfer (AH=42h/43h), or 1 sector (CHS). Then read both back and compare.
; Screen: 80x25 text, black. A thick-framed box in the middle (Linux-installer style), 12 rows;
;         the text (6 lines at most) is centred up and down. Buttons: Left / Right select,
;         Enter push, Esc = Cancel. Confirm: "Do not install" is selected first.
; CPU 8086 only.
; =============================================================================
cpu 8086
[BITS 16]

INST_SEG        equ 0x1000
INST_SECS       equ 63
PAY_LBA         equ 64          ; tkx86.img starts here on the USB
PAY_SECS        equ 512 + 100 * 256     ; 26,112
TOTAL_SECS      equ PAY_LBA + PAY_SECS

; ===== boot sector (LBA 0) ====================================================
section boot start=0 vstart=0x7C00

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
    mov ah, 0x08            ; CHS geometry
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
    mov si, INST_SECS
    mov ax, 1               ; LBA 1
    mov bx, INST_SEG + 0x10 ; -> 1000:0100
.l:
    call b_read
    jc b_err
    inc ax
    add bx, 0x20
    dec si
    jnz .l
    mov dl, [b_drv]
    cli
    mov ax, INST_SEG
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0xFFFE
    sti
    jmp INST_SEG:0x0100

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
    mov cl, dl
    xor dx, dx
    div word [b_heads]
    mov ch, al
    ror ah, 1
    ror ah, 1
    and ah, 0xC0
    or cl, ah
    mov dh, dl
    mov dl, [b_drv]
    pop es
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
    int 0x13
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
    jmp .h

b_drv           db 0
b_ext           db 0
b_spt           dw 63
b_heads         dw 16
b_dap           db 16, 0
                dw 1
                dw 0
b_dseg          dw 0
b_dlba          dw 0, 0, 0, 0
b_msg           db "TKx86 Installer: disk read error", 0

    times 446 - ($ - $$) db 0
    db 0x80, 0x00, 0x02, 0x00       ; active, CHS start
    db 0x7F                         ; type
    db 0xFE, 0xFF, 0xFF             ; CHS end: beyond CHS
    dd 1
    dd TOTAL_SECS - 1
    times 510 - ($ - $$) db 0
    dw 0xAA55

; ===== installer (LBA 1-63, at 1000:0100) =====================================
section prog start=512 vstart=0x0100

VRAM_SEG        equ 0xB800
BUF1            equ 0x2000      ; 32 KB: from the USB
BUF2            equ 0x3000      ; 32 KB: read back from the hard disk
PBUF            equ 0x4000      ; 1 sector: looking into a disk (is_inst)
BLK             equ 64          ; sectors per transfer
NBLK            equ PAY_SECS / BLK      ; 408

A_W             equ 0x0F        ; white
A_R             equ 0x0C        ; red
A_SEL           equ 0x71        ; selected button: blue on gray

BOX_H           equ 12
BOX_W           equ 54
BOX_ROW         equ (25 - BOX_H) / 2
BOX_COL         equ (80 - BOX_W) / 2
BOX_OFS         equ (BOX_ROW * 80 + BOX_COL) * 2
BOX_DIM         equ (BOX_H << 8) | BOX_W
TXT_ROW         equ BOX_ROW + 2
TXT_COL         equ BOX_COL + 3
TXT_LINES       equ 6           ; text rows in the box
TXT_OFS         equ (TXT_ROW * 80 + TXT_COL) * 2
BTN_ROW         equ BOX_ROW + BOX_H - 3
IROW            equ TXT_ROW + 1 ; Installing: 4 lines, centred
COPY_OFS        equ (IROW * 80 + TXT_COL + 11) * 2          ; the dots after "Copying"
VER_OFS         equ ((IROW + 1) * 80 + TXT_COL) * 2         ; "Verifying"
VDOT_OFS        equ ((IROW + 1) * 80 + TXT_COL + 11) * 2    ; its dots

DLG_OFS         equ (9 * 80 + 23) * 2       ; the Cancel question: rows 9-15, cols 23-56
DLG_DIM         equ (7 << 8) | 34
DLG_TXT         equ (11 * 80 + 28) * 2
DLG_BTN_ROW     equ 13

B_BACK          equ 0
B_NEXT          equ 1
B_CANCEL        equ 2
B_INSTALL       equ 3
B_YES           equ 4
B_NO            equ 5
B_DONOT         equ 6

start:
    mov [src], dl           ; the boot drive = this image (MEMDISK) or the USB itself
    mov ax, 0x0003
    int 0x10
    mov ax, 0x1003          ; blink off
    xor bx, bx
    int 0x10
    mov ah, 0x01            ; hide cursor
    mov cx, 0x2607
    int 0x10
    mov ax, cs              ; thick frame chars (the same as TKx86)
    mov es, ax
    mov si, font_tbl
.fl:
    lodsw
    or ah, ah
    jz .fd
    mov dl, al
    xor dh, dh
    mov cl, ah
    xor ch, ch
    lodsw
    mov bp, ax
    push si
    mov bx, 0x1000
    mov ax, 0x1100
    int 0x10
    pop si
    jmp .fl
.fd:
    mov si, pal_tkx
    call pal_load
    mov ax, VRAM_SEG
    mov es, ax
    cld

    mov bx, src             ; the payload: can it be read?
    call dk_init
    mov word [x_seg], BUF1
    mov byte [x_cnt], 1
    mov byte [x_op], 0
    mov ax, PAY_LBA
    call xfer
    mov si, e_read
    jc err
    push ds
    mov ax, BUF1
    mov ds, ax
    cmp word [0x01FE], 0xAA55
    pop ds
    jne err
    call find_dst           ; the hard disk
    mov si, e_nodisk
    jc err
    mov bx, dst
    call dk_init
    call dst_size
    mov si, e_small
    jc err
    mov byte [scr], 0

; ---- the screens 1 - 5
show:                       ; draw screen [scr], its default button selected
    call ent
    mov si, [bx + 4]
    mov [cur_set], si
    mov al, [si + 1]
    mov [sel], al
    call draw_screen
key:
    xor ah, ah
    int 0x16
    cmp al, 0x1B
    je cancel_ask
    cmp al, 0x0D
    je .ent
    cmp ah, 0x4B
    je .lf
    cmp ah, 0x4D
    je .rt
    jmp key
.lf:
    cmp byte [sel], 0
    je key
    dec byte [sel]
    jmp .rb
.rt:
    mov al, [sel]
    inc al
    mov si, [cur_set]
    cmp al, [si]
    jae key
    mov [sel], al
.rb:
    mov si, [cur_set]
    mov al, BTN_ROW
    call draw_btns
    jmp key
.ent:
    call btn_id             ; AL = id of the selected button
    cmp al, B_NEXT
    je .next
    cmp al, B_BACK
    je .back
    cmp al, B_INSTALL
    je install
    cmp al, B_DONOT
    je canceled
    jmp cancel_ask          ; Cancel
.next:
    inc byte [scr]
    jmp show
.back:
    dec byte [scr]
    jmp show

btn_id:                     ; the selected button of [cur_set] -> AL = id
    mov bl, [sel]
    xor bh, bh
    shl bx, 1
    add bx, [cur_set]
    mov al, [bx + 2]
    ret

ent:                        ; BX = the table entry of screen [scr]
    mov bl, [scr]
    xor bh, bh
    mov cl, 3
    shl bx, cl
    add bx, scr_tbl
    ret

draw_screen:
    call cls
    call ent
    mov al, [bx + 6]
    mov [t_attr], al
    push bx
    mov si, [bx]
    mov di, BOX_OFS
    mov dx, BOX_DIM
    call box
    pop bx
    mov si, [bx + 2]
    call ptext
    mov si, [cur_set]
    mov al, BTN_ROW
    jmp draw_btns

; ---- Cancel
cancel_ask:
    mov byte [t_attr], A_W
    mov si, t_cancel
    mov di, DLG_OFS
    mov dx, DLG_DIM
    call box
    mov si, s_cask
    mov di, DLG_TXT
    call pstr
    mov si, set_D
    mov [cur_set], si
    mov al, [si + 1]
    mov [sel], al
.d:
    mov si, [cur_set]
    mov al, DLG_BTN_ROW
    call draw_btns
.k:
    xor ah, ah
    int 0x16
    cmp al, 0x1B
    je .no
    cmp al, 0x0D
    je .ent
    cmp ah, 0x4B
    je .lf
    cmp ah, 0x4D
    jne .k
    mov byte [sel], 1
    jmp .d
.lf:
    mov byte [sel], 0
    jmp .d
.ent:
    call btn_id
    cmp al, B_YES
    je canceled
.no:
    jmp show                ; back to the same screen

canceled:                   ; "Do not install", or Cancel -> Yes
    mov si, t_canceled
    mov al, A_W
    mov bx, cancel_text
    call final
    jmp halt

; ---- Install
install:
    mov si, t_installing
    mov al, A_W
    mov bx, inst_text
    call final
    mov word [blk], 0
.c:                         ; copy: USB -> hard disk
    mov word [x_seg], BUF1
    mov byte [x_cnt], BLK
    mov byte [x_op], 0
    mov bx, src
    call blk_lba
    add ax, PAY_LBA
    call xfer
    mov si, e_read
    jc err
    mov byte [x_op], 1
    mov bx, dst
    call blk_lba
    call xfer
    mov si, e_write
    jc err
    inc word [blk]
    mov ax, [blk]
    mov di, COPY_OFS
    call dots
    cmp word [blk], NBLK
    jb .c
    mov si, s_verify        ; verify: read both again and compare
    mov di, VER_OFS
    call pstr
    mov word [blk], 0
.v:
    mov word [x_seg], BUF1
    mov byte [x_op], 0
    mov bx, src
    call blk_lba
    add ax, PAY_LBA
    call xfer
    mov si, e_read
    jc err
    mov word [x_seg], BUF2
    mov bx, dst
    call blk_lba
    call xfer
    mov si, e_verify
    jc err
    push ds
    push es
    mov ax, BUF1
    mov ds, ax
    mov ax, BUF2
    mov es, ax
    xor si, si
    xor di, di
    mov cx, BLK * 256
    cld
    repe cmpsw
    pop es
    pop ds
    mov si, e_verify
    jne err
    inc word [blk]
    mov ax, [blk]
    mov di, VDOT_OFS
    call dots
    cmp word [blk], NBLK
    jb .v
    mov si, t_complete
    mov al, A_W
    mov bx, done_text
    call final
    jmp halt

blk_lba:                    ; AX = [blk] * BLK
    mov ax, [blk]
    mov cl, 6
    shl ax, cl
    ret

dots:                       ; AX = blocks done -> dots (10 for all) from DI
    mov cx, 10
    mul cx
    mov cx, NBLK
    div cx
    mov cx, ax
    jcxz .r
    mov ax, (A_W << 8) | '.'
    cld
    rep stosw
.r:
    ret

err:                        ; SI = message: the Error box, then stop
    push si
    mov si, t_error
    mov al, A_R
    mov bx, err_text
    call final
    pop si
    mov di, TXT_OFS         ; (err_text has 5 lines: its first row is the top text row)
    call pstr
halt:
    sti
    hlt
    jmp halt

final:                      ; a box without buttons: SI = title, AL = title attr, BX = text
    mov [t_attr], al
    push bx
    push si
    call cls
    pop si
    mov di, BOX_OFS
    mov dx, BOX_DIM
    call box
    pop si
    jmp ptext

; ---- drawing (ES = VRAM)
cls:                        ; blank screen
    xor di, di
    mov cx, 2000
    mov ax, (A_W << 8) | ' '
    cld
    rep stosw
    ret

pstr:                       ; SI = string -> ES:DI, white
    mov ah, A_W
    cld
.l:
    lodsb
    or al, al
    jz .r
    stosw
    jmp .l
.r:
    ret

ptext:                      ; SI = lines (0 each), 0FFh at the end: centred in the 6 text rows
    push si
    xor cx, cx              ; CX = lines
.c:
    cmp byte [si], 0xFF
    je .n
.s:
    lodsb
    or al, al
    jnz .s
    inc cx
    jmp .c
.n:
    pop si
    mov ax, TXT_LINES
    sub ax, cx
    jns .o
    xor ax, ax
.o:
    shr ax, 1               ; rows above the text
    add ax, TXT_ROW
    mov cl, 80
    mul cl
    add ax, TXT_COL
    shl ax, 1
    mov di, ax
plines:                     ; SI = lines -> from DI, one row each
    cmp byte [si], 0xFF
    je .r
    push di
    call pstr
    pop di
    add di, 160
    jmp plines
.r:
    ret

box:                        ; DI = top left, DH = height, DL = width, SI = title, [t_attr]
    cld
    mov [bx_top], di
    mov cl, dl
    xor ch, ch
    sub cx, 2
    mov [bx_in], cx
    mov ah, A_W
    push di
    mov al, 0xC9
    stosw
    mov al, 0xCD
    rep stosw
    mov al, 0xBB
    stosw
    pop di
    mov bl, dh
    sub bl, 2
.m:
    add di, 160
    push di
    mov al, 0xBA
    stosw
    mov cx, [bx_in]
    mov al, ' '
    rep stosw
    mov al, 0xBA
    stosw
    pop di
    dec bl
    jnz .m
    add di, 160
    mov al, 0xC8
    stosw
    mov cx, [bx_in]
    mov al, 0xCD
    rep stosw
    mov al, 0xBC
    stosw
    push si                 ; the title in the middle of the top line: " Title "
    xor cx, cx
.n:
    lodsb
    or al, al
    jz .nd
    inc cx
    jmp .n
.nd:
    pop si
    add cx, 2
    mov al, dl
    xor ah, ah
    sub ax, cx
    and al, 0xFE            ; (cells / 2) * 2 = bytes
    mov di, [bx_top]
    add di, ax
    mov ah, [t_attr]
    mov al, ' '
    stosw
.t:
    lodsb
    or al, al
    jz .te
    stosw
    jmp .t
.te:
    mov al, ' '
    stosw
    ret

draw_btns:                  ; SI = button set (count, default, (id, col) ...), AL = row. [sel]
    mov [bt_row], al
    lodsb
    mov cl, al
    xor ch, ch
    inc si                  ; (the default)
    xor bl, bl              ; BL = button index
.l:
    lodsb
    mov [bt_id], al
    lodsb
    mov [bt_col], al
    push si
    push cx
    mov al, [bt_row]
    mov ah, 80
    mul ah
    add al, [bt_col]
    adc ah, 0
    shl ax, 1
    mov di, ax
    mov dh, A_W
    cmp bl, [sel]
    jne .at
    mov dh, A_SEL
.at:
    mov al, [bt_id]
    xor ah, ah
    shl ax, 1
    mov si, ax
    mov si, [btn_lbl + si]
    mov ah, dh
.p:
    lodsb
    or al, al
    jz .pe
    stosw
    jmp .p
.pe:
    pop cx
    pop si
    inc bl
    loop .l
    ret

pal_load:                   ; SI = DAC entries (register, R, G, B), 0FFh at the end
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

; ---- disks: a drive = drv(1) ext(1) spt(2) heads(2) cyl(2)
find_dst:                   ; the first hard disk that is not the boot drive and not the installer USB
    push es                 ;   -> [dst]. CF = 1: none
    mov ah, 0x08
    mov dl, 0x80
    xor di, di
    int 0x13
    pop es
    jc .no
    mov [nhd], dl           ; number of hard disks
    or dl, dl
    jz .no
    mov byte [prb], 0x80
.l:
    mov al, [prb]
    cmp al, [src]
    je .n                   ; the boot drive (MEMDISK: this image)
    mov bx, prb
    call dk_init
    call is_inst
    jc .n                   ; the installer USB
    mov al, [prb]
    mov [dst], al
    clc
    ret
.n:
    inc byte [prb]
    dec byte [nhd]
    jnz .l
.no:
    stc
    ret

is_inst:                    ; BX = a drive (dk_init done). CF = 1: a FAT volume on it has TKX86SET.IMG
    push es                 ;   or LDLINUX.SYS in its top folder (= the installer USB: never written)
    mov ax, PBUF
    mov es, ax
    xor ax, ax
    xor dx, dx
    call rd1                ; sector 0
    jc .no
    call isvbr
    jnc .vbr                ; no MBR: the volume starts at 0
    cmp word [es:510], 0xAA55
    jne .no
    mov si, 446             ; MBR: the first FAT16 / FAT32 partition
    mov cx, 4
.pt:
    mov al, [es:si + 4]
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
    mov ax, [es:si + 8]
    mov dx, [es:si + 10]
    call rd1
    jc .no
    call isvbr
    jc .no
.vbr:                       ; DX:AX = the volume, PBUF = its boot sector
    add ax, [es:14]         ; + reserved sectors = the first FAT
    adc dx, 0
    mov cl, [es:16]         ; FATs
    xor ch, ch
    mov si, [es:22]         ; FAT size (FAT16)
    xor di, di
    or si, si
    jnz .f
    mov si, [es:36]         ; FAT32
    mov di, [es:38]
.f:
    add ax, si
    adc dx, di
    loop .f                 ; DX:AX = after the FATs
    cmp word [es:22], 0
    je .f32
    mov si, [es:17]         ; FAT16: the top folder is here, (entries * 32) / 512 sectors
    add si, 15
    shr si, 1
    shr si, 1
    shr si, 1
    shr si, 1
    mov cx, si
    jmp .cap
.f32:                       ; FAT32: the top folder's first cluster
    mov si, [es:44]
    mov di, [es:46]
    sub si, 2
    sbb di, 0
    mov cl, [es:13]         ; * sectors per cluster (a power of 2)
.m:
    shr cl, 1
    jz .ma
    shl si, 1
    rcl di, 1
    jmp .m
.ma:
    add ax, si
    adc dx, di
    mov cl, [es:13]
    xor ch, ch
.cap:
    cmp cx, 32
    jbe .sc
    mov cx, 32
.sc:
    jcxz .no
    mov [sc_n], cx
.sl:
    call rd1
    jc .no
    xor di, di
    mov bp, 16              ; 16 entries a sector
.e:
    mov cl, [es:di]
    or cl, cl
    jz .no                  ; the end of the folder
    cmp cl, 0xE5
    je .nx                  ; deleted
    test byte [es:di + 11], 0x08
    jnz .nx                 ; volume name / long name
    mov si, nm_set
    call .cmp
    je .yes
    mov si, nm_ldl
    call .cmp
    je .yes
.nx:
    add di, 32
    dec bp
    jnz .e
    add ax, 1
    adc dx, 0
    dec word [sc_n]
    jnz .sl
.no:
    pop es
    clc
    ret
.yes:
    pop es
    stc
    ret
.cmp:                       ; SI = an 11-char name, ES:DI = an entry. ZF = 1: the same. Keeps DI
    push di
    push cx
    mov cx, 11
    cld
    repe cmpsb
    pop cx
    pop di
    ret

isvbr:                      ; PBUF (ES) = a FAT boot sector with 512-byte sectors? CF = 1: no
    cmp word [es:510], 0xAA55
    jne .no
    cmp word [es:11], 512
    jne .no
    mov cl, [es:13]         ; sectors per cluster: 1, 2, 4 .. 128
    or cl, cl
    jz .no
    mov ch, cl
    dec ch
    test cl, ch
    jnz .no
    cmp word [es:14], 0
    je .no
    mov cl, [es:16]
    dec cl
    cmp cl, 1
    ja .no
    clc
    ret
.no:
    stc
    ret

rd1:                        ; BX = drive, DX:AX = LBA -> PBUF:0000. CF = 1: failed. Keeps the registers
    mov word [x_seg], PBUF
    mov byte [x_cnt], 1
    mov byte [x_op], 0
    mov [x_lhi], dx
    call xfer
    mov word [x_lhi], 0
    ret

dk_init:                    ; BX = drive: LBA functions? CHS geometry
    mov byte [bx + 1], 0
    push bx
    mov dl, [bx]
    mov ah, 0x41
    mov bx, 0x55AA
    int 0x13
    mov ax, bx
    pop bx
    jc .c
    cmp ax, 0xAA55
    jne .c
    test cl, 1
    jz .c
    mov byte [bx + 1], 1
.c:
    push bx
    push es
    mov dl, [bx]
    mov ah, 0x08
    xor di, di
    int 0x13
    pop es
    pop bx
    jc .r
    mov al, cl
    and ax, 0x003F
    jz .r                   ; keep 63 / 16
    mov [bx + 2], ax
    mov al, dh
    xor ah, ah
    inc ax
    mov [bx + 4], ax
    mov al, ch              ; cylinders = (CL bits 7-6 : CH) + 1
    mov ah, cl
    rol ah, 1
    rol ah, 1
    and ah, 3
    inc ax
    mov [bx + 6], ax
.r:
    ret

dst_size:                   ; the hard disk holds PAY_SECS sectors? CF = 1: too small
    cmp byte [dst + 1], 0
    je .chs
    mov word [dpb], 0x1A
    mov si, dpb
    mov dl, [dst]
    mov ah, 0x48
    int 0x13
    jc .chs
    mov ax, [dpb + 0x12]
    or ax, [dpb + 0x14]
    or ax, [dpb + 0x16]
    jnz .ok
    mov ax, [dpb + 0x10]
    or ax, ax
    jz .chs                 ; 0: the BIOS does not say
    cmp ax, PAY_SECS
    jae .ok
    stc
    ret
.chs:
    mov ax, [dst + 6]       ; cylinders * heads * spt
    mul word [dst + 4]
    or dx, dx
    jnz .ok
    mul word [dst + 2]
    or dx, dx
    jnz .ok
    cmp ax, PAY_SECS
    jae .ok
    stc
    ret
.ok:
    clc
    ret

xfer:                       ; BX = drive, [x_lhi]:AX = LBA, [x_cnt] sectors, [x_op] 0 read / 1 write,
    push ax                 ;   to / from [x_seg]:0000. CF = 1: failed (3 tries). Keeps the registers
    push bx
    push cx
    push dx
    push si
    push di
    push es
    mov [x_drv], bx
    mov [x_lba], ax
    cmp byte [bx + 1], 0
    je .chs
    mov di, 3
.et:
    mov ax, [x_lba]
    mov [dap_lba], ax
    mov ax, [x_lhi]
    mov [dap_lba + 2], ax
    mov al, [x_cnt]
    xor ah, ah
    mov [dap_cnt], ax
    mov ax, [x_seg]
    mov [dap_seg], ax
    mov si, dap
    mov bx, [x_drv]
    mov dl, [bx]
    mov ah, 0x42
    add ah, [x_op]
    xor al, al
    int 0x13
    jnc .ok
    call .reset
    dec di
    jnz .et
    jmp .fail
.chs:                       ; one sector at a time
    cmp word [x_lhi], 0
    jne .fail               ; past CHS
    mov al, [x_cnt]
    mov [x_left], al
    mov word [x_off], 0
.cl:
    mov di, 3
.ct:
    mov bx, [x_drv]
    mov ax, [x_lba]
    xor dx, dx
    div word [bx + 2]
    inc dx
    mov cl, dl
    xor dx, dx
    div word [bx + 4]       ; AX = cylinder, DX = head
    cmp ax, 1024
    jae .fail
    mov ch, al
    ror ah, 1
    ror ah, 1
    and ah, 0xC0
    or cl, ah
    mov dh, dl
    mov dl, [bx]
    mov ax, [x_seg]
    mov es, ax
    mov bx, [x_off]
    mov ah, 0x02
    add ah, [x_op]
    mov al, 1
    int 0x13
    jnc .cn
    call .reset
    dec di
    jnz .ct
    jmp .fail
.cn:
    inc word [x_lba]
    add word [x_off], 512
    dec byte [x_left]
    jnz .cl
.ok:
    clc
    jmp .out
.fail:
    stc
.out:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
.reset:
    push ax
    push bx
    push dx
    mov bx, [x_drv]
    xor ah, ah
    mov dl, [bx]
    int 0x13
    pop dx
    pop bx
    pop ax
    ret

; ---- data
src             db 0x80, 0
                dw 63, 16, 1024
dst             db 0x81, 0
                dw 63, 16, 1024
prb             db 0x80, 0          ; a disk being looked at (find_dst)
                dw 63, 16, 1024
nhd             db 0
sc_n            dw 0
nm_set          db "TKX86SETIMG"    ; the installer image file
nm_ldl          db "LDLINUX SYS"    ; Syslinux on the USB
dap             db 16, 0
dap_cnt         dw 0
                dw 0
dap_seg         dw 0
dap_lba         dw 0, 0, 0, 0
dpb             times 0x1E db 0     ; AH=48h result
x_drv           dw 0
x_lba           dw 0
x_lhi           dw 0
x_seg           dw 0
x_off           dw 0
x_cnt           db 0
x_op            db 0
x_left          db 0
blk             dw 0

scr             db 0
sel             db 0
t_attr          db A_W
cur_set         dw 0
bt_row          db 0
bt_id           db 0
bt_col          db 0
bx_top          dw 0
bx_in           dw 0

; screens: title, text, button set, title attr, 0
scr_tbl:
    dw t_inst, x_inst, set_A
    db A_W, 0
    dw t_this, x_this, set_B
    db A_W, 0
    dw t_warn, x_warn, set_B
    db A_R, 0
    dw t_notice, x_notice, set_B
    db A_W, 0
    dw t_confirm, x_confirm, set_C
    db A_W, 0

; button sets: count, default, (id, col) ...   (Cancel on the left, going on on the right)
set_A           db 2, 1, B_CANCEL, 28, B_NEXT, 42
set_B           db 3, 2, B_CANCEL, 21, B_BACK, 35, B_NEXT, 49
set_C           db 2, 0, B_DONOT, 17, B_INSTALL, 39     ; Confirm: "Do not install" first
set_D           db 2, 0, B_NO, 31, B_YES, 41            ; the Cancel question: No first

btn_lbl         dw l_back, l_next, l_cancel, l_install, l_yes, l_no, l_donot
l_back          db "[ < Back ]", 0
l_next          db "[ Next > ]", 0
l_cancel        db "[ Cancel ]", 0
l_install       db "[ I agree and Install ]", 0
l_yes           db "[ Yes ]", 0
l_no            db "[ No ]", 0
l_donot         db "[ Do not install ]", 0

t_inst          db "TKx86 ver.1 Installer", 0
t_this          db "About This Installer", 0
t_warn          db "Warning", 0
t_notice        db "Notice", 0
t_confirm       db "Confirm", 0
t_installing    db "Installing", 0
t_complete      db "Complete", 0
t_canceled      db "Canceled", 0
t_error         db "Error", 0
t_cancel        db "Cancel", 0

x_inst:
    db "In 1976, NEC released TK-80, a kit for learning", 0
    db "the 8080 CPU.", 0
    db "TKx86 brings this idea to the x86 PC.", 0
    db 0
    db "This OS turns this PC into a microcomputer board", 0
    db "to play with machine code.", 0
    db 0xFF
x_this:
    db "This USB is an installer", 0
    db "  (Not a live USB)", 0
    db 0
    db "TKx86 uses the whole PC by itself", 0
    db "  (No dual boot with other OSes)", 0
    db 0xFF
x_warn:
    db "All files and data (and also the OS) on this PC", 0
    db "will be erased", 0
    db 0
    db "All drives will be erased", 0
    db 0
    db "Back up the files you need before you install", 0
    db 0xFF
x_notice:
    db "When you stop using TKx86, you can install", 0
    db "another OS on this PC", 0
    db "(You need the OS media)", 0
    db 0xFF
x_confirm:
    db "Everything on the hard disk will be erased", 0
    db "This PC will become a TKx86-only machine", 0
    db 0xFF

s_cask          db "Cancel the installation?", 0

inst_text:                  ; 4 lines (IROW): the dots and "Verifying" are written into it
    db "Copying", 0
    db 0
    db 0
    db "Do not power off", 0
    db 0xFF
s_verify        db "Verifying", 0

done_text:
    db "Installed", 0
    db 0
    db "Power off and remove USB", 0
    db 0
    db "Then restart PC", 0
    db 0xFF
cancel_text:
    db "Install canceled", 0
    db 0
    db "Power off and remove USB", 0
    db 0xFF
err_text:                   ; 5 lines; row 0 = the message (written after)
    db 0
    db 0
    db "TKx86 is not installed", 0
    db 0
    db "Power off and remove USB", 0
    db 0xFF
e_nodisk        db "No hard disk found", 0
e_small         db "The hard disk is too small", 0
e_read          db "Cannot read the USB", 0
e_write         db "Cannot write to the hard disk", 0
e_verify        db "Verify error", 0

pal_tkx:                    ; the same colours as TKx86
    db 0x39, 8, 34, 63
    db 0x3C, 63, 6, 6
    db 0x04, 26, 3, 3
    db 0xFF

font_tbl:                   ; first char, count, glyph data (0 = end)
    db 0xBA, 3
    dw thick_ba
    db 0xC8, 2
    dw thick_c8
    db 0xCD, 1
    dw thick_cd
    db 0, 0
thick_ba:
    times 16 db 0x3C
thick_bb:
    times 6 db 0
    times 3 db 0xFC
    times 7 db 0x3C
thick_bc:
    times 6 db 0x3C
    times 3 db 0xFC
    times 7 db 0
thick_c8:
    times 6 db 0x3C
    times 3 db 0x3F
    times 7 db 0
thick_c9:
    times 6 db 0
    times 3 db 0x3F
    times 7 db 0x3C
thick_cd:
    times 6 db 0
    times 3 db 0xFF
    times 7 db 0

    times INST_SECS * 512 - ($ - $$) db 0   ; (an error here: the installer is larger than 63 sectors)
