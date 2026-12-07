;=====================================================================
;  usbrd.inc - the reader part for TKx86: the picture on a USB stick
;
;  Taken from TKx86 s39 (unit usb), read only: TKx86 never writes to USB.
;  BIOS INT 13h (AH=42h if there, else CHS AH=02h), so the stick must be
;  in before power on. FAT16 / FAT32, 512-byte sectors, MBR or no MBR.
;  Drives 80h-83h are looked at, except the TKx86 disk (hd_drv).
;  Files: TKX86PIC.JPG, .BMP and .GIF in the top folder (usb_open finds
;  them, usb_sel puts the reader at one).
;=====================================================================
usb_drv         db 0
usb_ext         db 0
usb_spt         dw 0
usb_heads       dw 0
usb_f32         db 0
usb_spc         db 0
usb_fat         dw 0, 0
usb_root        dw 0, 0
usb_rootn       dw 0
usb_data        dw 0, 0
usb_rclus       dw 0, 0
usb_dap         db 16, 0
                dw 1
                dw usb_buf
usb_dap_seg     dw 0
usb_dap_lba     dw 0, 0, 0, 0
usb_nj          db "TKX86PICJPG"
usb_nb          db "TKX86PICBMP"
ul_jf           db 0            ; 1 = TKX86PIC.JPG found (ul_j*: cluster lo/hi, size lo/hi)
ul_jclo         dw 0, 0, 0, 0
ul_bf           db 0            ; 1 = TKX86PIC.BMP found
ul_bclo         dw 0, 0, 0, 0
usb_ng          db "TKX86PICGIF"
ul_gf           db 0            ; 1 = TKX86PIC.GIF found
ul_gclo         dw 0, 0, 0, 0
ul_clo          dw 0            ; walker: cluster now
ul_chi          dw 0
ul_sidx         db 0
ul_rlo          dw 0            ; bytes left
ul_rhi          dw 0
ul_fclo         dw 0            ; the file: first cluster, size
ul_fchi         dw 0
ul_fslo         dw 0
ul_fshi         dw 0

; ---- the reader: rd_reset / rd_byte -------------------------------
rd_reset:
        mov     ax, [ul_fclo]
        mov     [ul_clo], ax
        mov     ax, [ul_fchi]
        mov     [ul_chi], ax
        mov     ax, [ul_fslo]
        mov     [ul_rlo], ax
        mov     ax, [ul_fshi]
        mov     [ul_rhi], ax
        mov     byte [ul_sidx], 0
        mov     word [fbpos], 0
        mov     word [fblen], 0
        mov     dword [fpos], 0
        ret

rd_byte:                        ; AL = next byte. Keeps BX CX DX SI DI
        push    bx
        mov     bx, [fbpos]
        cmp     bx, [fblen]
        jb      .have
        push    cx
        push    dx
        push    si
        push    di
        call    usb_fnext       ; next sector -> usb_buf, CX = its bytes
        mov     ax, cx
        pop     di
        pop     si
        pop     dx
        pop     cx
        jc      .eof
        test    ax, ax
        jz      .eof
        mov     [fblen], ax
        xor     bx, bx
.have:  mov     al, [usb_buf+bx]
        inc     bx
        mov     [fbpos], bx
        inc     dword [fpos]
        pop     bx
        ret
.eof:   mov     byte [jerr], 1
        jmp     jfail

; ---- find a FAT volume ---------------------------------------------
usb_find:                       ; CF = 1: none
        mov     dl, 80h
.l:     cmp     dl, [hd_drv]
        je      .n
        push    dx
        call    usb_probe
        pop     dx
        jnc     .r
.n:     inc     dl
        cmp     dl, 84h
        jb      .l
        stc
.r:     ret

usb_probe:
        mov     [usb_drv], dl
        mov     byte [usb_ext], 0
        mov     ah, 41h
        mov     bx, 55AAh
        int     13h
        jc      .chs
        cmp     bx, 0AA55h
        jne     .chs
        test    cl, 1
        jz      .chs
        mov     byte [usb_ext], 1
.chs:   push    es
        mov     ah, 08h
        mov     dl, [usb_drv]
        xor     di, di
        int     13h
        pop     es
        jc      .nogeo
        mov     al, cl
        and     ax, 003Fh
        mov     [usb_spt], ax
        mov     al, dh
        xor     ah, ah
        inc     ax
        mov     [usb_heads], ax
        cmp     word [usb_spt], 0
        jne     .rd0
.nogeo: cmp     byte [usb_ext], 0
        je      .no
.rd0:   xor     ax, ax
        xor     dx, dx
        call    usb_rd
        jc      .no
        call    usb_isvbr
        jnc     .vbr
        cmp     word [usb_buf + 510], 0AA55h
        jne     .no
        mov     si, usb_buf + 446
        mov     cx, 4
.pt:    mov     al, [si + 4]
        cmp     al, 04h
        je      .pf
        cmp     al, 06h
        je      .pf
        cmp     al, 0Eh
        je      .pf
        cmp     al, 0Bh
        je      .pf
        cmp     al, 0Ch
        je      .pf
        add     si, 16
        loop    .pt
        jmp     .no
.pf:    mov     ax, [si + 8]
        mov     dx, [si + 10]
        call    usb_rd
        jc      .no
        call    usb_isvbr
        jc      .no
.vbr:   add     ax, [usb_buf + 14]
        adc     dx, 0
        mov     [usb_fat], ax
        mov     [usb_fat + 2], dx
        mov     bl, [usb_buf + 13]
        mov     [usb_spc], bl
        mov     cl, [usb_buf + 16]
        xor     ch, ch
        mov     si, [usb_buf + 22]
        xor     di, di
        mov     byte [usb_f32], 0
        or      si, si
        jnz     .f16
        mov     byte [usb_f32], 1
        mov     si, [usb_buf + 36]
        mov     di, [usb_buf + 38]
        mov     bx, [usb_buf + 44]
        mov     [usb_rclus], bx
        mov     bx, [usb_buf + 46]
        mov     [usb_rclus + 2], bx
        jmp     .fats
.f16:   cmp     word [usb_buf + 54], 'FA'
        jne     .fats
        cmp     word [usb_buf + 56], 'T1'
        jne     .fats
        cmp     byte [usb_buf + 58], '2'
        je      .no
.fats:  add     ax, si
        adc     dx, di
        loop    .fats
        cmp     byte [usb_f32], 0
        jne     .d
        mov     [usb_root], ax
        mov     [usb_root + 2], dx
        mov     bx, [usb_buf + 17]
        add     bx, 15
        mov     cl, 4
        shr     bx, cl
        mov     [usb_rootn], bx
        add     ax, bx
        adc     dx, 0
.d:     mov     [usb_data], ax
        mov     [usb_data + 2], dx
        clc
        ret
.no:    stc
        ret

usb_isvbr:                      ; CF = 1: not a FAT boot sector. Keeps AX
        push    ax
        cmp     word [usb_buf + 510], 0AA55h
        jne     .no
        cmp     word [usb_buf + 11], 512
        jne     .no
        mov     al, [usb_buf + 13]
        or      al, al
        jz      .no
        mov     ah, al
        dec     ah
        test    al, ah
        jnz     .no
        cmp     word [usb_buf + 14], 0
        je      .no
        mov     al, [usb_buf + 16]
        dec     al
        cmp     al, 1
        ja      .no
        pop     ax
        clc
        ret
.no:    pop     ax
        stc
        ret

usb_rd:                         ; DX:AX = LBA -> usb_buf. CF = 1: error. Keeps the registers
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di
        push    es
        mov     di, 3
.try:   cmp     byte [usb_ext], 0
        je      .chs
        mov     [usb_dap_lba], ax
        mov     [usb_dap_lba + 2], dx
        mov     [usb_dap_seg], cs
        push    ax
        push    dx
        mov     si, usb_dap
        mov     dl, [usb_drv]
        mov     ah, 42h
        int     13h
        pop     dx
        pop     ax
        jnc     .ok
        jmp     .again
.chs:   push    ax
        push    dx
        mov     cx, [usb_spt]
        push    ax
        mov     ax, dx
        xor     dx, dx
        div     cx
        mov     bx, ax
        pop     ax
        div     cx
        inc     dx
        mov     si, dx
        mov     dx, bx
        mov     cx, [usb_heads]
        push    ax
        mov     ax, dx
        xor     dx, dx
        div     cx
        mov     bx, ax
        pop     ax
        div     cx
        or      bx, bx
        jnz     .big
        cmp     ax, 1024
        jae     .big
        mov     ch, al
        mov     cl, ah
        ror     cl, 1
        ror     cl, 1
        and     cl, 0C0h
        mov     bx, si
        or      cl, bl
        mov     dh, dl
        mov     dl, [usb_drv]
        push    cs
        pop     es
        mov     bx, usb_buf
        mov     ax, 0201h
        int     13h
        pop     dx
        pop     ax
        jnc     .ok
        jmp     .again
.big:   pop     dx
        pop     ax
        stc
        jmp     .out
.again: dec     di
        jz      .fail
        push    ax
        push    dx
        xor     ah, ah
        mov     dl, [usb_drv]
        int     13h
        pop     dx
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

usb_clba:                       ; DX:AX = cluster -> LBA. Keeps BX, CX
        push    cx
        sub     ax, 2
        sbb     dx, 0
        mov     cl, [usb_spc]
.s:     shr     cl, 1
        jz      .a
        shl     ax, 1
        rcl     dx, 1
        jmp     .s
.a:     add     ax, [usb_data]
        adc     dx, [usb_data + 2]
        pop     cx
        ret

usb_fatnext:                    ; DX:AX = cluster -> the next one. CF = 1: read error
        push    bx
        push    cx
        cmp     byte [usb_f32], 0
        jne     .f32
        mov     bl, al
        xor     bh, bh
        shl     bx, 1
        mov     al, ah
        xor     ah, ah
        xor     dx, dx
        jmp     .rd
.f32:   mov     bl, al
        and     bl, 7Fh
        xor     bh, bh
        shl     bx, 1
        shl     bx, 1
        mov     cx, 7
.sh:    shr     dx, 1
        rcr     ax, 1
        loop    .sh
.rd:    add     ax, [usb_fat]
        adc     dx, [usb_fat + 2]
        call    usb_rd
        jc      .r
        mov     ax, [usb_buf + bx]
        mov     dx, [usb_buf + bx + 2]
        cmp     byte [usb_f32], 0
        jne     .m
        xor     dx, dx
.m:     and     dx, 0FFFh
        clc
.r:     pop     cx
        pop     bx
        ret

usb_eoc:                        ; CF = 1: end of the chain
        cmp     byte [usb_f32], 0
        je      .c
        cmp     dx, 0FFFh
        jne     .z
        cmp     ax, 0FFF8h
        jae     .e
.z:     or      dx, dx
        jnz     .ok
.c:     cmp     ax, 0FFF8h
        jae     .e
        cmp     ax, 2
        jb      .e
.ok:    clc
        ret
.e:     stc
        ret

usb_fnext:                      ; next sector of the walker -> usb_buf, CX = bytes (0 = no more)
        mov     ax, [ul_rlo]
        or      ax, [ul_rhi]
        jz      .end
        mov     al, [ul_sidx]
        cmp     al, [usb_spc]
        jb      .rd
        mov     ax, [ul_clo]
        mov     dx, [ul_chi]
        call    usb_fatnext
        jc      .ret
        call    usb_eoc
        jc      .end
        mov     [ul_clo], ax
        mov     [ul_chi], dx
        mov     byte [ul_sidx], 0
.rd:    mov     ax, [ul_clo]
        mov     dx, [ul_chi]
        call    usb_eoc
        jc      .end
        call    usb_clba
        mov     bl, [ul_sidx]
        xor     bh, bh
        add     ax, bx
        adc     dx, 0
        call    usb_rd
        jc      .ret
        inc     byte [ul_sidx]
        mov     cx, 512
        cmp     word [ul_rhi], 0
        jne     .sub
        cmp     [ul_rlo], cx
        jae     .sub
        mov     cx, [ul_rlo]
.sub:   sub     [ul_rlo], cx
        sbb     word [ul_rhi], 0
        clc
        ret
.end:   xor     cx, cx
        clc
.ret:   ret

usb_scan:                       ; usb_buf = 16 entries -> AL = 0 go on, 2 end
        push    es
        push    ds
        pop     es
        cld
        mov     si, usb_buf
        mov     bx, 16
.e:     mov     al, [si]
        or      al, al
        jz      .end
        cmp     al, 0E5h
        je      .n
        test    byte [si + 11], 18h
        jnz     .n
        push    si
        mov     di, usb_nj
        mov     cx, 11
        repe    cmpsb
        pop     si
        jne     .nj
        mov     di, ul_jclo
        mov     byte [ul_jf], 1
        call    .keep
        jmp     .n
.nj:    push    si
        mov     di, usb_nb
        mov     cx, 11
        repe    cmpsb
        pop     si
        jne     .nb
        mov     di, ul_bclo
        mov     byte [ul_bf], 1
        call    .keep
        jmp     .n
.nb:    push    si
        mov     di, usb_ng
        mov     cx, 11
        repe    cmpsb
        pop     si
        jne     .n
        mov     di, ul_gclo
        mov     byte [ul_gf], 1
        call    .keep
.n:     add     si, 32
        dec     bx
        jnz     .e
        xor     al, al
        jmp     .r
.end:   mov     al, 2
.r:     pop     es
        ret
.keep:  mov     ax, [si + 26]
        mov     [di], ax
        xor     ax, ax
        cmp     byte [usb_f32], 0
        je      .h
        mov     ax, [si + 20]
.h:     mov     [di + 2], ax
        mov     ax, [si + 28]
        mov     [di + 4], ax
        mov     ax, [si + 30]
        mov     [di + 6], ax
        ret

usb_open:                       ; the top folder -> AL = 0 found, 1 none, 2 read error
        mov     byte [ul_jf], 0
        mov     byte [ul_bf], 0
        mov     byte [ul_gf], 0
        cmp     byte [usb_f32], 0
        jne     .f32
        mov     ax, [usb_root]
        mov     dx, [usb_root + 2]
        mov     cx, [usb_rootn]
.l16:   jcxz    .nf
        call    usb_rd
        jc      .re
        push    ax
        push    cx
        push    dx
        call    usb_scan
        mov     bl, al
        pop     dx
        pop     cx
        pop     ax
        cmp     bl, 2
        je      .nf
        add     ax, 1
        adc     dx, 0
        dec     cx
        jmp     .l16
.f32:   mov     ax, [usb_rclus]
        mov     [ul_clo], ax
        mov     ax, [usb_rclus + 2]
        mov     [ul_chi], ax
        mov     byte [ul_sidx], 0
        mov     word [ul_rlo], 0FFFFh
        mov     word [ul_rhi], 0FFFFh
.l32:   call    usb_fnext
        jc      .re
        jcxz    .nf
        call    usb_scan
        cmp     al, 2
        je      .nf
        jmp     .l32
.nf:    mov     al, [ul_jf]             ; found: ul_jf / ul_bf / ul_gf (usb_sel picks one)
        or      al, [ul_bf]
        or      al, [ul_gf]
        jz      .none
        xor     al, al
        ret
.none:  mov     al, 1
        ret
.re:    mov     al, 2
        ret

usb_sel:                        ; AL = 0 .JPG, 1 .BMP, 2 .GIF -> the reader is at it
        mov     si, ul_jclo
        mov     word [fnamep], s_fj
        cmp     al, 0
        je      .set
        mov     si, ul_bclo
        mov     word [fnamep], s_fb
        cmp     al, 1
        je      .set
        mov     si, ul_gclo
        mov     word [fnamep], s_fg
.set:   push    es
        push    ds
        pop     es
        mov     di, ul_fclo
        mov     cx, 4
        cld
        rep     movsw
        pop     es
        ret

s_fj    db "tkx86pic.jpg", 0
s_fb    db "tkx86pic.bmp", 0
s_fg    db "tkx86pic.gif", 0

        section .bss
fbpos   resw 1
fblen   resw 1
fnamep  resw 1
usb_buf resb 512 + 2
        section .text
