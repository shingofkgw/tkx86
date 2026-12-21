;=====================================================================
;  hdd.inc - the TKx86 disk (read / write a sector)
;
;  A program is not told which drive TKx86 is on, so we find it:
;  TKx86 itself is loaded from LBA 1.. to 1000:0100, so the drive whose
;  LBA 1 starts with the same 256 bytes as 1000:0100 is the TKx86 disk.
;  (Only the first 256 bytes: they are code. Later in that sector TKx86
;  keeps a few variables, e.g. cab_no at 1000:02E0 in s39, which change.)
;  (Works with any TKx86 version, no change to TKx86 needed.)
;
;  Drawer d (0-99): LBA (d+2)*256 .. +254 = data, +255 = label.
;  Label: name 12 | kind 1 (1 P, 2 T, 3 I, 4 B) | size 4 | note 120 | 0
;=====================================================================
TKX_SEG equ     1000h

hd_drv          db 0
hd_ext          db 0            ; 1 = INT 13h AH=42h / 43h work
hd_op           db 0            ; 0 = read, 1 = write
hd_spt          dw 63
hd_heads        dw 16
hd_dap          db 16, 0
                dw 1
                dw secbuf
hd_dap_seg      dw 0
hd_dap_lba      dw 0, 0, 0, 0

; DL = drive: LBA functions? CHS geometry.
hd_init:
        mov     [hd_drv], dl
        mov     byte [hd_ext], 0
        mov     word [hd_spt], 63
        mov     word [hd_heads], 16
        mov     ah, 41h
        mov     bx, 55AAh
        int     13h
        jc      .c
        cmp     bx, 0AA55h
        jne     .c
        test    cl, 1
        jz      .c
        mov     byte [hd_ext], 1
.c:     push    es
        mov     ah, 08h
        mov     dl, [hd_drv]
        xor     di, di
        int     13h
        pop     es
        jc      .r
        mov     al, cl
        and     ax, 003Fh
        jz      .r
        mov     [hd_spt], ax
        mov     al, dh
        xor     ah, ah
        inc     ax
        mov     [hd_heads], ax
.r:     ret

; find the TKx86 disk among drives 80h-83h. CF = 1: not found
find_hdd:
        mov     dl, 80h
.l:     push    dx
        call    hd_init
        mov     ax, 1
        call    hd_read
        jc      .n
        push    ds
        push    es
        mov     ax, TKX_SEG
        mov     es, ax
        mov     si, secbuf
        mov     di, 0100h
        mov     cx, 128
        cld
        repe    cmpsw
        pop     es
        pop     ds
        jne     .n
        pop     dx
        clc
        ret
.n:     pop     dx
        inc     dl
        cmp     dl, 84h
        jb      .l
        stc
        ret

hd_read:                        ; AX = LBA -> secbuf. CF = 1: failed
        mov     byte [hd_op], 0
        jmp     hd_rw
hd_write:                       ; AX = LBA, secbuf -> disk
        mov     byte [hd_op], 1
hd_rw:                          ; keeps the registers (3 tries)
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di
        push    es
        mov     di, 3
.try:   cmp     byte [hd_ext], 0
        je      .chs
        mov     [hd_dap_lba], ax
        mov     [hd_dap_seg], cs
        push    ax
        mov     si, hd_dap
        mov     dl, [hd_drv]
        mov     ah, 42h
        add     ah, [hd_op]
        xor     al, al
        int     13h
        pop     ax
        jnc     .ok
        jmp     .again
.chs:   push    ax
        xor     dx, dx
        div     word [hd_spt]
        inc     dx
        mov     cl, dl
        xor     dx, dx
        div     word [hd_heads]
        cmp     ax, 1024
        jae     .big
        mov     ch, al
        mov     bl, ah
        ror     bl, 1
        ror     bl, 1
        and     bl, 0C0h
        or      cl, bl
        mov     dh, dl
        mov     dl, [hd_drv]
        push    cs
        pop     es
        mov     bx, secbuf
        mov     ah, 02h
        add     ah, [hd_op]
        mov     al, 1
        int     13h
        pop     ax
        jnc     .ok
        jmp     .again
.big:   pop     ax
        jmp     .fail
.again: dec     di
        jz      .fail
        push    ax
        xor     ah, ah
        mov     dl, [hd_drv]
        int     13h
        pop     ax
        jmp     .try
.fail:  stc
        jmp     .out
.ok:    clc
.out:   pop     es
        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

; AL = drawer 0-99 -> AX = LBA of its first sector
hd_dlba:
        add     al, 2
        mov     ah, al
        xor     al, al
        ret

        section .bss
secbuf  resb 512
        section .text
