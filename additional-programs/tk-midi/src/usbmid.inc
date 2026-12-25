;=====================================================================
;  usbmid.inc - reads the .mid files on a USB stick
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

usb_scan:                       ; usb_buf = 16 entries -> AL = 0 go on, 2 end. Every *.MID -> the list
        mov     si, usb_buf
        mov     cx, 16
.e:     mov     al, [si]
        or      al, al
        jz      .end
        cmp     al, 0E5h
        je      .no
        cmp     byte [si + 11], 0Fh     ; a piece of a long name
        je      .lfn
        test    byte [si + 11], 1Ah     ; folder, volume, hidden
        jnz     .no
        cmp     word [si + 8], 'MI'
        jne     .no
        cmp     byte [si + 10], 'D'
        jne     .no
        cmp     byte [nmid], MAXF
        jae     .no
        cmp     word [lfn], '._'        ; (made by a Mac: no song)
        jne     .a
        cmp     byte [lfnok], 0
        jne     .no
.a:     push    cx
        push    si
        call    .add
        pop     si
        pop     cx
.no:    mov     byte [lfnok], 0
.n:     add     si, 32
        loop    .e
        xor     al, al
        ret
.end:   mov     al, 2
        ret
.lfn:   push    cx
        test    al, 40h                 ; (the last piece comes first)
        jz      .l1
        push    ax
        mov     di, lfn
        mov     cx, 132
        push    ax
        xor     al, al
        rep     stosb
        pop     ax
        pop     ax
        mov     byte [lfnok], 1
.l1:    and     ax, 3Fh
        dec     ax
        cmp     ax, 10
        jae     .lb
        imul    di, ax, 13
        add     di, lfn
        mov     bx, 1
.l2:    mov     ax, [si + bx]
        cmp     ax, 0FFFFh
        je      .l4
        or      ax, ax
        jz      .l3
        cmp     ax, 20h
        jb      .lb
        cmp     ax, 7Eh
        ja      .lb                     ; not to be shown: the short name
.l3:    stosb
        jmp     .l5
.l4:    inc     di
.l5:    add     bx, 2
        cmp     bx, 11
        jne     .l6
        mov     bl, 14
.l6:    cmp     bx, 26
        jne     .l7
        mov     bl, 28
.l7:    cmp     bx, 32
        jb      .l2
        pop     cx
        jmp     .n
.lb:    mov     byte [lfnok], 0
        pop     cx
        jmp     .n
.add:   movzx   ax, byte [nmid]
        imul    di, ax, 48
        inc     byte [nmid]
        push    es
        mov     ax, FLIST
        mov     es, ax
        mov     ax, [si + 26]
        stosw
        xor     ax, ax
        cmp     byte [usb_f32], 0
        je      .h
        mov     ax, [si + 20]
.h:     stosw
        mov     eax, [si + 28]
        stosd
        cmp     byte [lfnok], 0
        je      .short
        mov     si, lfn
        mov     cx, 36
.c:     lodsb
        or      al, al
        jz      .z
        stosb
        loop    .c
        jmp     .z
.short: mov     cx, 8
.s:     lodsb
        cmp     al, ' '
        je      .s1
        stosb
        loop    .s
.s1:    mov     eax, '.MID'
        stosd
.z:     xor     al, al
        stosb
        pop     es
        ret

upump:  push    ax                      ; the music goes on
        push    cx
        push    dx
        call    pump
        pop     dx
        pop     cx
        pop     ax
        ret

usb_open:                       ; the top folder -> AL = 0 found, 1 none, 2 read error
        mov     byte [nmid], 0
        mov     byte [lfnok], 0
        cmp     byte [usb_f32], 0
        jne     .f32
        mov     ax, [usb_root]
        mov     dx, [usb_root + 2]
        mov     cx, [usb_rootn]
.l16:   jcxz    .nf
        call    upump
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
.l32:   call    upump
        call    usb_fnext
        jc      .re
        jcxz    .nf
        call    usb_scan
        cmp     al, 2
        je      .nf
        jmp     .l32
.nf:    cmp     byte [nmid], 0
        je      .none
        xor     al, al
        ret
.none:  mov     al, 1
        ret
.re:    mov     al, 2
        ret

nmid    db 0
        section .bss
lfn     resb 134
lfnok   resb 1
        alignb 2
usb_buf resb 512 + 2
        section .text
