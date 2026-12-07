;=====================================================================
;  usbfat.inc - write one file, tkx86d.txt, in the top folder of a USB
;               stick (FAT16 / FAT32, 512-byte sectors, MBR or no MBR)
;
;  The reading part comes from the Picture Viewer (usbrd.inc), 8086 only.
;  BIOS INT 13h (AH=42h/43h if there, else CHS AH=02h/03h).
;  The stick must be in before power on (as for tkx86p.bin).
;
;  What is written, in this order:
;    1. the data, into clusters of the old tkx86d.txt first, then into
;       free clusters (each sector is read back and compared)
;    2. the FAT (every copy): the new chain; clusters the file no longer
;       needs go back to free (each FAT sector is read back and compared)
;    3. the folder entry of tkx86d.txt (made if there was none):
;       first cluster, size, date and time (read back and compared)
;    4. FAT32: the free cluster count in FSInfo (if it was kept there)
;  Nothing else on the stick is changed: no other file, no folder,
;  no boot sector. Every write must fall inside the FAT volume, and never
;  on the TKx86 disk (hd_drv), or it is not done.
;  If the power goes off in the middle, other files are safe; at worst a
;  few clusters are lost (Windows' disk check gives them back).
;=====================================================================
u_drv           db 0
u_ext           db 0
u_spt           dw 0
u_heads         dw 0
u_op            db 0            ; 0 read, 1 write
u_f32           db 0
u_spc           db 0            ; sectors per cluster
u_sh            db 0            ; log2 (sectors per cluster)
u_nfats         db 0
u_vol           dw 0, 0         ; the volume: first LBA
u_vend          dw 0, 0         ;             LBA after its end
u_fat           dw 0, 0         ; the first FAT
u_fatsz         dw 0, 0         ; sectors per FAT
u_root          dw 0, 0         ; FAT16: the top folder
u_rootn         dw 0            ; FAT16: its sectors
u_data          dw 0, 0         ; cluster 2
u_rclus         dw 0, 0         ; FAT32: the top folder's first cluster
u_maxc          dw 0, 0         ; the highest cluster number
u_fsi           dw 0, 0         ; FAT32: FSInfo LBA (0 = none)
u_dap           db 16, 0
                dw 1
u_dap_off       dw 0
u_dap_seg       dw 0
u_dap_lba       dw 0, 0, 0, 0
u_name          db "TKX86D  TXT"

; ---- find the USB --------------------------------------------------
; u_find: drives 80h-83h, not the TKx86 disk -> the first FAT16 / FAT32
; volume. CF = 1: none
u_find:
        mov     dl, 80h
.l:     cmp     dl, [hd_drv]
        je      .n
        push    dx
        call    u_probe
        pop     dx
        jnc     .r
.n:     inc     dl
        cmp     dl, 84h
        jb      .l
        stc
.r:     ret

u_probe:                        ; DL = drive. CF = 1: no FAT16 / FAT32 here
        mov     [u_drv], dl
        mov     byte [u_ext], 0
        mov     ah, 41h
        mov     bx, 55AAh
        int     13h
        jc      .chs
        cmp     bx, 0AA55h
        jne     .chs
        test    cl, 1
        jz      .chs
        mov     byte [u_ext], 1
.chs:   push    es
        mov     ah, 08h
        mov     dl, [u_drv]
        xor     di, di
        int     13h
        pop     es
        jc      .nogeo
        mov     al, cl
        and     ax, 003Fh
        mov     [u_spt], ax
        mov     al, dh
        xor     ah, ah
        inc     ax
        mov     [u_heads], ax
        cmp     word [u_spt], 0
        jne     .rd1
.nogeo: cmp     byte [u_ext], 0
        je      .no
.rd1:   mov     ax, 1                   ; a second TKx86 disk? (LBA 1 = TKx86)
        xor     dx, dx
        call    u_read
        jc      .no
        push    es
        mov     ax, TKX_SEG
        mov     es, ax
        mov     si, u_buf
        mov     di, 0100h
        mov     cx, 128
        cld
        repe    cmpsw
        pop     es
        je      .no
        xor     ax, ax                  ; LBA 0: a FAT boot sector, or an MBR
        xor     dx, dx
        call    u_read
        jc      .no
        call    u_isvbr
        jnc     .vbr
        cmp     word [u_buf + 510], 0AA55h
        jne     .no
        mov     si, u_buf + 446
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
        call    u_read
        jc      .no
        call    u_isvbr
        jc      .no
.vbr:   mov     [u_vol], ax             ; DX:AX = the volume's first LBA
        mov     [u_vol + 2], dx
        mov     bx, [u_buf + 19]        ; total sectors
        xor     cx, cx
        test    bx, bx
        jnz     .ts
        mov     bx, [u_buf + 32]
        mov     cx, [u_buf + 34]
.ts:    add     bx, ax
        adc     cx, dx
        mov     [u_vend], bx
        mov     [u_vend + 2], cx
        add     ax, [u_buf + 14]        ; + reserved = the first FAT
        adc     dx, 0
        mov     [u_fat], ax
        mov     [u_fat + 2], dx
        mov     bl, [u_buf + 13]
        mov     [u_spc], bl
        xor     cl, cl
.sh:    shr     bl, 1
        jz      .shd
        inc     cl
        jmp     .sh
.shd:   mov     [u_sh], cl
        mov     cl, [u_buf + 16]
        mov     [u_nfats], cl
        xor     ch, ch
        mov     si, [u_buf + 22]        ; sectors per FAT
        xor     di, di
        mov     byte [u_f32], 0
        test    si, si
        jnz     .f16
        mov     byte [u_f32], 1
        mov     si, [u_buf + 36]
        mov     di, [u_buf + 38]
        mov     bx, [u_buf + 44]
        mov     [u_rclus], bx
        mov     bx, [u_buf + 46]
        mov     [u_rclus + 2], bx
        mov     bx, [u_buf + 48]        ; FSInfo: inside the reserved sectors
        mov     word [u_fsi], 0
        mov     word [u_fsi + 2], 0
        test    bx, bx
        jz      .f16
        cmp     bx, [u_buf + 14]
        jae     .f16
        add     bx, [u_vol]
        mov     [u_fsi], bx
        mov     bx, [u_vol + 2]
        adc     bx, 0
        mov     [u_fsi + 2], bx
.f16:   mov     [u_fatsz], si
        mov     [u_fatsz + 2], di
        mov     bx, si
        or      bx, di
        jz      .no
.fats:  add     ax, si                  ; + the FATs
        adc     dx, di
        loop    .fats
        cmp     byte [u_f32], 0
        jne     .d
        mov     [u_root], ax
        mov     [u_root + 2], dx
        mov     bx, [u_buf + 17]
        add     bx, 15
        mov     cl, 4
        shr     bx, cl
        mov     [u_rootn], bx
        add     ax, bx
        adc     dx, 0
.d:     mov     [u_data], ax
        mov     [u_data + 2], dx
        ; clusters = (vend - data) >> sh
        mov     bx, [u_vend]
        mov     cx, [u_vend + 2]
        sub     bx, ax
        sbb     cx, dx
        jb      .no
        mov     al, [u_sh]
.cs:    test    al, al
        jz      .csd
        shr     cx, 1
        rcr     bx, 1
        dec     al
        jmp     .cs
.csd:   ; FAT12 (< 4085) is not used; FAT16 < 65525 <= FAT32
        test    cx, cx
        jnz     .big
        cmp     bx, 4085
        jb      .no
        cmp     bx, 65525
        jae     .big
        cmp     byte [u_f32], 0
        jne     .no
        jmp     .mx
.big:   cmp     byte [u_f32], 0
        je      .no
.mx:    add     bx, 1                   ; the highest cluster = clusters + 1
        adc     cx, 0
        ; ... but not past the end of the FAT
        mov     ax, [u_fatsz]
        mov     dx, [u_fatsz + 2]
        mov     si, 8                   ; FAT16: 256 entries a sector
        cmp     byte [u_f32], 0
        je      .fs
        mov     si, 7                   ; FAT32: 128
.fs:    shl     ax, 1
        rcl     dx, 1
        dec     si
        jnz     .fs
        sub     ax, 1
        sbb     dx, 0
        cmp     cx, dx
        jb      .mok
        ja      .mfat
        cmp     bx, ax
        jbe     .mok
.mfat:  mov     bx, ax
        mov     cx, dx
.mok:   mov     [u_maxc], bx
        mov     [u_maxc + 2], cx
        clc
        ret
.no:    stc
        ret

u_isvbr:                        ; CF = 1: not a FAT boot sector. Keeps AX, DX
        push    ax
        cmp     word [u_buf + 510], 0AA55h
        jne     .no
        cmp     word [u_buf + 11], 512
        jne     .no
        mov     al, [u_buf + 13]
        or      al, al
        jz      .no
        mov     ah, al
        dec     ah
        test    al, ah
        jnz     .no
        cmp     word [u_buf + 14], 0
        je      .no
        mov     al, [u_buf + 16]
        dec     al
        cmp     al, 1
        ja      .no
        pop     ax
        clc
        ret
.no:    pop     ax
        stc
        ret

; ---- sectors ------------------------------------------------------
u_read:                         ; DX:AX = LBA -> u_buf
        mov     bx, u_buf
u_readb:                        ; DX:AX = LBA -> [BX]
        mov     byte [u_op], 0
        jmp     u_rw
u_write:                        ; [BX] -> DX:AX = LBA (inside the volume only)
        mov     byte [u_op], 1
        push    cx
        mov     cl, [u_drv]
        cmp     cl, [hd_drv]
        pop     cx
        je      .bad
        cmp     dx, [u_vol + 2]
        jb      .bad
        ja      .lo
        cmp     ax, [u_vol]
        jb      .bad
.lo:    cmp     dx, [u_vend + 2]
        ja      .bad
        jb      u_rw
        cmp     ax, [u_vend]
        jb      u_rw
.bad:   stc
        ret
u_rw:                           ; CF = 1: failed (3 tries). Keeps the registers
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di
        push    es
        mov     [u_bufp], bx
        mov     di, 3
.try:   cmp     byte [u_ext], 0
        je      .chs
        mov     [u_dap_lba], ax
        mov     [u_dap_lba + 2], dx
        mov     [u_dap_off], bx
        mov     [u_dap_seg], cs
        push    ax
        push    dx
        mov     si, u_dap
        mov     dl, [u_drv]
        mov     ah, 42h
        add     ah, [u_op]
        xor     al, al
        int     13h
        pop     dx
        pop     ax
        jnc     .ok
        jmp     .again
.chs:   push    ax
        push    dx
        mov     cx, [u_spt]
        push    ax
        mov     ax, dx
        xor     dx, dx
        div     cx
        mov     bx, ax
        pop     ax
        div     cx
        inc     dx
        mov     si, dx                  ; sector
        mov     dx, bx
        mov     cx, [u_heads]
        push    ax
        mov     ax, dx
        xor     dx, dx
        div     cx
        mov     bx, ax
        pop     ax
        div     cx                      ; AX = cylinder, DX = head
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
        mov     dl, [u_drv]
        push    cs
        pop     es
        mov     bx, [u_bufp]
        mov     ah, 02h
        add     ah, [u_op]
        mov     al, 1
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
        mov     dl, [u_drv]
        int     13h
        pop     dx
        pop     ax
        mov     bx, [u_bufp]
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

; write [BX] to DX:AX, read it back into u_chk and compare.
; CF = 1: AL = E_WRITE / E_CHECK. Keeps BX, DX (and AX if all is well)
u_wcheck:
        call    u_write
        jc      .we
        push    bx
        mov     bx, u_chk
        call    u_readb
        pop     bx
        jc      .ce
        push    si
        push    di
        push    cx
        push    es
        push    ds
        pop     es
        mov     si, bx
        mov     di, u_chk
        mov     cx, 256
        cld
        repe    cmpsw
        pop     es
        pop     cx
        pop     di
        pop     si
        jne     .ce
        clc
        ret
.we:    mov     al, E_WRITE
        stc
        ret
.ce:    mov     al, E_CHECK
        stc
        ret

; ---- clusters -----------------------------------------------------
u_clba:                         ; DX:AX = cluster -> LBA. Keeps BX, CX
        push    cx
        sub     ax, 2
        sbb     dx, 0
        mov     cl, [u_sh]
.s:     test    cl, cl
        jz      .a
        shl     ax, 1
        rcl     dx, 1
        dec     cl
        jmp     .s
.a:     add     ax, [u_data]
        adc     dx, [u_data + 2]
        pop     cx
        ret

u_valid:                        ; DX:AX = cluster: CF = 0 if 2 .. u_maxc
        test    dx, dx
        jnz     .hi
        cmp     ax, 2
        jb      .no
.hi:    cmp     dx, [u_maxc + 2]
        ja      .no
        jb      .ok
        cmp     ax, [u_maxc]
        ja      .no
.ok:    clc
        ret
.no:    stc
        ret

; ---- the FAT, one sector kept (fc_buf) ----------------------------
fc_idx          dw 0, 0         ; its sector number inside the FAT
fc_ok           db 0
fc_dirty        db 0

fat_loc:                        ; DX:AX = cluster -> DX:AX = FAT sector, BX = offset
        mov     bl, al
        xor     bh, bh
        cmp     byte [u_f32], 0
        jne     .f32
        shl     bx, 1
        mov     al, ah
        xor     ah, ah
        xor     dx, dx
        ret
.f32:   and     bl, 7Fh
        shl     bx, 1
        shl     bx, 1
        push    cx
        mov     cx, 7
.s:     shr     dx, 1
        rcr     ax, 1
        loop    .s
        pop     cx
        ret

fc_get:                         ; DX:AX = FAT sector -> in fc_buf. CF = 1: AL = error
        cmp     byte [fc_ok], 0
        je      .ld
        cmp     ax, [fc_idx]
        jne     .ld
        cmp     dx, [fc_idx + 2]
        jne     .ld
        clc
        ret
.ld:    push    ax
        push    dx
        call    fc_flush
        jnc     .fl
        add     sp, 4
        ret
.fl:    pop     dx
        pop     ax
        mov     [fc_idx], ax
        mov     [fc_idx + 2], dx
        mov     byte [fc_ok], 0
        push    ax
        push    dx
        push    bx
        add     ax, [u_fat]
        adc     dx, [u_fat + 2]
        mov     bx, fc_buf
        call    u_readb
        pop     bx
        pop     dx
        pop     ax
        jc      .re
        mov     byte [fc_ok], 1
        ret
.re:    mov     al, E_READ
.r:     ret

fc_flush:                       ; the kept FAT sector -> every FAT copy. CF = 1: AL = error
        cmp     byte [fc_ok], 0
        je      .ok
        cmp     byte [fc_dirty], 0
        je      .ok
        push    bx
        push    cx
        push    dx
        mov     ax, [fc_idx]
        mov     dx, [fc_idx + 2]
        add     ax, [u_fat]
        adc     dx, [u_fat + 2]
        mov     cl, [u_nfats]
        mov     bx, fc_buf
.w:     push    ax
        call    u_wcheck
        mov     ch, al
        pop     ax
        jc      .bad
        add     ax, [u_fatsz]
        adc     dx, [u_fatsz + 2]
        dec     cl
        jnz     .w
        mov     byte [fc_dirty], 0
        pop     dx
        pop     cx
        pop     bx
.ok:    clc
        ret
.bad:   mov     al, ch
        pop     dx
        pop     cx
        pop     bx
        stc
        ret

fat_get:                        ; DX:AX = cluster -> DX:AX = its FAT entry. CF = 1: AL = error
        push    bx
        call    u_valid
        jc      .bad
        call    fat_loc
        call    fc_get
        jc      .r
        mov     ax, [fc_buf + bx]
        xor     dx, dx
        cmp     byte [u_f32], 0
        je      .ok
        mov     dx, [fc_buf + bx + 2]
        and     dx, 0FFFh
.ok:    clc
.r:     pop     bx
        ret
.bad:   mov     al, E_READ
        stc
        pop     bx
        ret

fat_set:                        ; DX:AX = cluster, [fs_val] -> its FAT entry. CF = 1: AL = error
        push    bx
        push    cx
        call    u_valid
        jc      .bad
        call    fat_loc
        call    fc_get
        jc      .r
        mov     ax, [fs_val]
        mov     [fc_buf + bx], ax
        cmp     byte [u_f32], 0
        je      .ok
        mov     ax, [fc_buf + bx + 2]   ; FAT32: the top 4 bits stay
        and     ax, 0F000h
        mov     cx, [fs_val + 2]
        and     cx, 0FFFh
        or      ax, cx
        mov     [fc_buf + bx + 2], ax
.ok:    mov     byte [fc_dirty], 1
        clc
.r:     pop     cx
        pop     bx
        ret
.bad:   mov     al, E_READ
        stc
        jmp     .r

; ---- the top folder -----------------------------------------------
; u_look: look for tkx86d.txt and for a free entry.
; AL = 0 found (d_lba / d_off / d_fclus), 1 not there (a free entry at
; d_lba / d_off), else an error (E_READ, E_DFULL, E_ISDIR)
d_found         db 0
d_free          db 0
d_lba           dw 0, 0
d_off           dw 0
d_flba          dw 0, 0
d_foff          dw 0
d_fclus         dw 0, 0
d_cnt           dw 0            ; sectors left (FAT16) / a limit (FAT32)
d_sec           dw 0, 0         ; the sector now
d_cl            dw 0, 0         ; FAT32: the cluster now
d_si            db 0            ;        sector in it

u_look:
        mov     byte [fc_ok], 0
        mov     byte [fc_dirty], 0
        mov     byte [d_found], 0
        mov     byte [d_free], 0
        cmp     byte [u_f32], 0
        jne     .f32
        mov     ax, [u_root]
        mov     dx, [u_root + 2]
        mov     [d_sec], ax
        mov     [d_sec + 2], dx
        mov     ax, [u_rootn]
        mov     [d_cnt], ax
        jmp     .loop
.f32:   mov     ax, [u_rclus]
        mov     dx, [u_rclus + 2]
        call    u_valid
        jc      .rerr
        mov     [d_cl], ax
        mov     [d_cl + 2], dx
        mov     byte [d_si], 0
        call    u_clba
        mov     [d_sec], ax
        mov     [d_sec + 2], dx
        mov     word [d_cnt], 8192      ; a folder of 4 MB at most
.loop:  cmp     word [d_cnt], 0
        je      .end
        mov     ax, [d_sec]
        mov     dx, [d_sec + 2]
        call    u_read
        jc      .rerr
        call    d_scan                  ; AL = 0 go on, 1 found, 2 the end
        cmp     al, 1
        je      .found
        cmp     al, 2
        je      .end
        dec     word [d_cnt]
        call    d_next
        jc      .rerr
        jnz     .loop                   ; ZF = 1: no more sectors
.end:   cmp     byte [d_free], 0
        je      .full
        mov     ax, [d_flba]
        mov     [d_lba], ax
        mov     ax, [d_flba + 2]
        mov     [d_lba + 2], ax
        mov     ax, [d_foff]
        mov     [d_off], ax
        mov     al, 1
        ret
.found: test    byte [u_buf + bx + 11], 10h
        jnz     .dir
        mov     [d_off], bx
        mov     ax, [d_sec]
        mov     [d_lba], ax
        mov     ax, [d_sec + 2]
        mov     [d_lba + 2], ax
        mov     ax, [u_buf + bx + 26]
        xor     dx, dx
        cmp     byte [u_f32], 0
        je      .fc
        mov     dx, [u_buf + bx + 20]
.fc:    mov     [d_fclus], ax
        mov     [d_fclus + 2], dx
        mov     byte [d_found], 1
        xor     al, al
        ret
.full:  mov     al, E_DFULL
        ret
.dir:   mov     al, E_ISDIR
        ret
.rerr:  mov     al, E_READ
        ret

d_next:                         ; the next sector of the folder. ZF = 1: none. CF = 1: error
        cmp     byte [u_f32], 0
        jne     .f32
        add     word [d_sec], 1
        adc     word [d_sec + 2], 0
        cmp     word [d_cnt], 0
        clc
        ret
.f32:   inc     byte [d_si]
        mov     al, [d_si]
        cmp     al, [u_spc]
        jb      .same
        mov     ax, [d_cl]              ; the next cluster
        mov     dx, [d_cl + 2]
        call    fat_get
        jc      .err
        call    u_valid
        jc      .none
        mov     [d_cl], ax
        mov     [d_cl + 2], dx
        mov     byte [d_si], 0
        call    u_clba
        mov     [d_sec], ax
        mov     [d_sec + 2], dx
        jmp     .go
.same:  add     word [d_sec], 1
        adc     word [d_sec + 2], 0
.go:    cmp     word [d_cnt], 0
        clc
        ret
.none:  xor     ax, ax                  ; ZF = 1, CF = 0
        ret
.err:   stc
        ret

d_scan:                         ; u_buf = 16 entries -> AL = 0 go on, 1 found (BX), 2 the end
        push    es
        push    ds
        pop     es
        cld
        xor     bx, bx
.e:     mov     al, [u_buf + bx]
        test    al, al
        jz      .end
        cmp     al, 0E5h
        je      .free
        mov     al, [u_buf + bx + 11]
        cmp     al, 0Fh                 ; a long name part
        je      .n
        test    al, 08h                 ; the volume name
        jnz     .n
        lea     si, [u_buf + bx]
        mov     di, u_name
        mov     cx, 11
        repe    cmpsb
        jne     .n
        mov     al, 1
        jmp     .r
.free:  call    .keep
.n:     add     bx, 32
        cmp     bx, 512
        jb      .e
        xor     al, al
        jmp     .r
.end:   call    .keep
        mov     al, 2
.r:     pop     es
        ret
.keep:  cmp     byte [d_free], 0        ; the first free entry
        jne     .k
        mov     byte [d_free], 1
        mov     [d_foff], bx
        mov     ax, [d_sec]
        mov     [d_flba], ax
        mov     ax, [d_sec + 2]
        mov     [d_flba + 2], ax
.k:     ret

; ---- write the file -----------------------------------------------
; u_export: drawer [x_drw], [x_size] bytes -> tkx86d.txt.
; AL = 0 done, else an error (E_*)
x_n             dw 0            ; clusters needed
x_have          dw 0            ; clusters in x_list
x_free1         dw 0, 0         ; the first cluster of the old chain not used any more
x_alloc         dw 0            ; clusters taken from the free ones
x_freed         dw 0, 0         ; clusters given back
x_k             dw 0
x_g             dw 0            ; data sector (of the drawer)
x_dsec          dw 0            ; data sectors to write
x_time          dw 0
x_date          dw 0

u_export:
        call    u_look
        cmp     al, 1
        jbe     .plan
        ret
.plan:  ; clusters needed = (size + cluster bytes - 1) >> (9 + sh)
        mov     ax, [x_size]
        mov     dx, [x_size + 2]
        mov     bx, ax                  ; data sectors = (size + 511) >> 9
        mov     cx, dx
        add     bx, 511
        adc     cx, 0
        mov     bl, bh
        mov     bh, cl
        shr     bx, 1
        mov     [x_dsec], bx            ; (at most 255)
        mov     cl, [u_sh]
        mov     ax, 1
        shl     ax, cl
        dec     ax                      ; spc - 1
        add     ax, bx
        shr     ax, cl
        mov     [x_n], ax
        mov     word [x_have], 0
        mov     word [x_alloc], 0
        mov     word [x_freed], 0
        mov     word [x_freed + 2], 0
        mov     word [x_free1], 0
        mov     word [x_free1 + 2], 0
        cmp     byte [d_found], 0
        je      .alloc
        ; the old chain: use its clusters first
        mov     ax, [d_fclus]
        mov     dx, [d_fclus + 2]
.old:   call    u_valid
        jc      .alloc                  ; the end of the old chain
        call    x_inlist
        jnc     .alloc                  ; (a loop: stop)
        mov     bx, [x_have]
        cmp     bx, [x_n]
        jae     .rest
        shl     bx, 1
        shl     bx, 1
        mov     [x_list + bx], ax
        mov     [x_list + bx + 2], dx
        inc     word [x_have]
        call    fat_get
        jc      .ret
        jmp     .old
.rest:  mov     [x_free1], ax           ; not needed any more: freed later
        mov     [x_free1 + 2], dx
.alloc: mov     ax, 2                   ; free clusters, from the start
        xor     dx, dx
.al:    mov     bx, [x_have]
        cmp     bx, [x_n]
        jae     .data
        call    u_valid
        jc      .full
        push    ax
        push    dx
        call    fat_get
        jc      .alerr
        or      ax, dx                  ; ZF = 1: free
        pop     dx
        pop     ax
        jnz     .an
        call    x_inlist
        jnc     .an
        shl     bx, 1
        shl     bx, 1
        mov     [x_list + bx], ax
        mov     [x_list + bx + 2], dx
        inc     word [x_have]
        inc     word [x_alloc]
.an:    add     ax, 1
        adc     dx, 0
        jmp     .al
.full:  mov     al, E_FULL
        ret
.alerr: add     sp, 4
        ret

.data:  ; 1. the data, sector by sector (read back and compared)
        mov     word [x_g], 0
        mov     word [x_k], 0
.dc:    mov     bx, [x_k]
        cmp     bx, [x_n]
        jae     .fat
        shl     bx, 1
        shl     bx, 1
        mov     ax, [x_list + bx]
        mov     dx, [x_list + bx + 2]
        call    u_clba
        xor     cl, cl                  ; sector in the cluster
.ds:    mov     bx, [x_g]
        cmp     bx, [x_dsec]
        jae     .fat
        push    ax
        mov     al, [x_drw]
        call    hd_dlba
        add     ax, bx
        call    hd_read                 ; -> secbuf
        pop     ax
        jc      .derr
        call    x_tail                  ; the last sector: zeros after the data
        mov     bx, secbuf
        push    cx
        call    u_wcheck
        pop     cx
        jc      .ret
        inc     word [x_g]
        add     ax, 1
        adc     dx, 0
        inc     cl
        cmp     cl, [u_spc]
        jb      .ds
        inc     word [x_k]
        jmp     .dc
.derr:  mov     al, E_DRAWER
        ret

.fat:   ; 2. the FAT: the new chain, then the old clusters not needed
        mov     word [x_k], 0
.fl:    mov     bx, [x_k]
        cmp     bx, [x_n]
        jae     .fr
        shl     bx, 1
        shl     bx, 1
        mov     word [fs_val], 0FFFFh   ; the end of the chain
        mov     word [fs_val + 2], 0FFFh
        mov     ax, [x_k]
        inc     ax
        cmp     ax, [x_n]
        jae     .fs
        mov     ax, [x_list + bx + 4]
        mov     [fs_val], ax
        mov     ax, [x_list + bx + 6]
        mov     [fs_val + 2], ax
.fs:    cmp     byte [u_f32], 0
        jne     .fs2
        mov     word [fs_val + 2], 0
.fs2:   mov     ax, [x_list + bx]
        mov     dx, [x_list + bx + 2]
        call    fat_set
        jc      .ret
        inc     word [x_k]
        jmp     .fl
.fr:    mov     word [fs_val], 0
        mov     word [fs_val + 2], 0
        mov     ax, [x_free1]
        mov     dx, [x_free1 + 2]
.frl:   call    u_valid
        jc      .frd
        call    x_inlist
        jnc     .frd                    ; (part of the new chain: stop)
        mov     [x_cur], ax
        mov     [x_cur + 2], dx
        call    fat_get                 ; the next one first
        jc      .ret
        mov     [x_nxt], ax
        mov     [x_nxt + 2], dx
        mov     ax, [x_cur]
        mov     dx, [x_cur + 2]
        call    fat_set
        jc      .ret
        add     word [x_freed], 1
        adc     word [x_freed + 2], 0
        mov     ax, [x_nxt]
        mov     dx, [x_nxt + 2]
        jmp     .frl
.frd:   call    fc_flush
        jc      .ret

        ; 3. the folder entry
        call    x_now
        mov     ax, [d_lba]
        mov     dx, [d_lba + 2]
        call    u_read
        jc      .rerr
        mov     di, [d_off]
        add     di, u_buf
        cmp     byte [d_found], 0
        jne     .upd
        push    es
        push    ds
        pop     es
        push    di
        mov     cx, 16                  ; a new entry: "tkx86d.txt"
        xor     ax, ax
        rep     stosw
        pop     di
        mov     si, u_name
        mov     cx, 11
        rep     movsb
        sub     di, 11
        pop     es
        mov     byte [di + 11], 20h     ; a file
        mov     byte [di + 12], 18h     ; name and .txt in small letters
        mov     ax, [x_time]
        mov     [di + 14], ax
        mov     ax, [x_date]
        mov     [di + 16], ax
        jmp     .ent
.upd:   push    es                      ; (still ours?)
        push    ds
        pop     es
        mov     si, di
        push    di
        mov     di, u_name
        mov     cx, 11
        cld
        repe    cmpsb
        pop     di
        pop     es
        jne     .rerr
.ent:   mov     ax, [x_date]
        mov     [di + 18], ax
        mov     [di + 24], ax
        mov     ax, [x_time]
        mov     [di + 22], ax
        xor     ax, ax
        xor     dx, dx
        cmp     word [x_n], 0
        je      .e0
        mov     ax, [x_list]
        mov     dx, [x_list + 2]
.e0:    mov     [di + 26], ax
        mov     [di + 20], dx           ; (FAT16: 0)
        mov     ax, [x_size]
        mov     [di + 28], ax
        mov     ax, [x_size + 2]
        mov     [di + 30], ax
        mov     ax, [d_lba]
        mov     dx, [d_lba + 2]
        mov     bx, u_buf
        call    u_wcheck
        jc      .ret

        ; 4. FAT32: the free count in FSInfo (if kept there)
        cmp     byte [u_f32], 0
        je      .done
        mov     ax, [u_fsi]
        mov     dx, [u_fsi + 2]
        mov     bx, ax
        or      bx, dx
        jz      .done
        call    u_read
        jc      .done                   ; (only a count: the file is done)
        cmp     word [u_buf], 5252h
        jne     .done
        cmp     word [u_buf + 2], 4161h
        jne     .done
        cmp     word [u_buf + 484], 7272h
        jne     .done
        cmp     word [u_buf + 486], 6141h
        jne     .done
        mov     bx, [u_buf + 488]
        mov     cx, [u_buf + 490]
        cmp     bx, 0FFFFh
        jne     .fi
        cmp     cx, 0FFFFh
        je      .done                   ; not kept: Windows counts itself
.fi:    add     bx, [x_freed]
        adc     cx, [x_freed + 2]
        sub     bx, [x_alloc]
        sbb     cx, 0
        jnb     .fw
        mov     bx, 0FFFFh              ; (it was wrong): "not known"
        mov     cx, bx
.fw:    mov     [u_buf + 488], bx
        mov     [u_buf + 490], cx
        mov     bx, u_buf
        call    u_write
.done:  xor     al, al
        ret
.rerr:  mov     al, E_READ
.ret:   ret

x_tail:                         ; secbuf: zeros after the data (the last sector). Keeps all
        push    ax
        push    cx
        push    di
        push    es
        mov     ax, [x_g]
        inc     ax
        cmp     ax, [x_dsec]
        jb      .r
        mov     cx, [x_size]
        and     cx, 511
        jz      .r
        mov     di, secbuf
        add     di, cx
        neg     cx
        add     cx, 512
        push    ds
        pop     es
        xor     al, al
        cld
        rep     stosb
.r:     pop     es
        pop     di
        pop     cx
        pop     ax
        ret

x_inlist:                       ; DX:AX in x_list[0 .. x_have)? CF = 0: yes. Keeps all
        push    bx
        push    cx
        mov     cx, [x_have]
        mov     bx, x_list
.l:     jcxz    .no
        cmp     ax, [bx]
        jne     .n
        cmp     dx, [bx + 2]
        je      .yes
.n:     add     bx, 4
        dec     cx
        jmp     .l
.yes:   pop     cx
        pop     bx
        clc
        ret
.no:    pop     cx
        pop     bx
        stc
        ret

x_now:                          ; the clock -> x_time, x_date (FAT form; 2026-01-01 if no clock)
        mov     word [x_time], 0
        mov     word [x_date], ((2026 - 1980) << 9) | (1 << 5) | 1
        mov     ah, 04h                 ; the date: CH century, CL year, DH month, DL day
        xor     cx, cx
        xor     dx, dx
        clc
        int     1Ah
        jc      .r
        mov     [rt], cx
        mov     [rt + 2], dx
        mov     al, [rt + 1]
        call    bcd
        jc      .r
        mov     bl, 100
        mul     bl
        mov     bx, ax
        mov     al, [rt]
        call    bcd
        jc      .r
        xor     ah, ah
        add     bx, ax
        sub     bx, 1980                ; FAT: 1980 - 2107
        jb      .r
        cmp     bx, 127
        ja      .r
        mov     cl, 9
        shl     bx, cl
        mov     al, [rt + 3]            ; month
        call    bcd
        jc      .r
        cmp     al, 1
        jb      .r
        cmp     al, 12
        ja      .r
        xor     ah, ah
        mov     cl, 5
        shl     ax, cl
        or      bx, ax
        mov     al, [rt + 2]            ; day
        call    bcd
        jc      .r
        cmp     al, 1
        jb      .r
        cmp     al, 31
        ja      .r
        xor     ah, ah
        or      bx, ax
        mov     [x_date], bx
        mov     ah, 02h                 ; the time: CH hours, CL minutes, DH seconds
        xor     cx, cx
        xor     dx, dx
        clc
        int     1Ah
        jc      .r
        mov     [rt], cx
        mov     [rt + 2], dx
        mov     al, [rt + 1]
        call    bcd
        jc      .r
        cmp     al, 23
        ja      .r
        xor     ah, ah
        mov     cl, 11
        shl     ax, cl
        mov     bx, ax
        mov     al, [rt]
        call    bcd
        jc      .r
        cmp     al, 59
        ja      .r
        xor     ah, ah
        mov     cl, 5
        shl     ax, cl
        or      bx, ax
        mov     al, [rt + 3]
        call    bcd
        jc      .r
        cmp     al, 59
        ja      .r
        shr     al, 1
        xor     ah, ah
        or      bx, ax
        mov     [x_time], bx
.r:     ret

bcd:                            ; AL = BCD -> AL = number. CF = 1: not BCD. Keeps all else
        push    bx
        mov     bl, al
        and     bl, 0Fh
        cmp     bl, 9
        ja      .no
        mov     bh, al
        shr     bh, 1
        shr     bh, 1
        shr     bh, 1
        shr     bh, 1
        cmp     bh, 9
        ja      .no
        mov     al, bh
        mov     bh, 10
        mul     bh
        add     al, bl
        pop     bx
        clc
        ret
.no:    pop     bx
        stc
        ret

        section .bss
fs_val  resw 2
x_nxt   resw 2
x_cur   resw 2
rt      resw 2
u_bufp  resw 1
x_list  resd 256                ; the clusters of the new file (255 at most)
u_buf   resb 512
u_chk   resb 512
fc_buf  resb 512
        section .text
