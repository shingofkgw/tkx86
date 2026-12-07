; =====================================================================
;  gif.inc - GIF for the TKx86 Picture Viewer: one picture or a moving
;  one (frames). GIF87a / GIF89a, interlaced too, local color tables,
;  transparency, disposal 0-3, any frame size and place.
;
;  How: the GIF is decoded (LZW) frame by frame onto a "canvas" that
;  keeps only the points the small picture needs: sf x sf points for
;  each dot (sf = 2 Soft: their average, sf = 1 Sharp / made larger).
;  The canvas holds color numbers of one merged list (mpal, up to 256
;  colors) of all the color tables.
;    pass 1: every kept frame gives some of its dots to a sample of
;            npts dots -> the 16 colors (as one picture: no flicker)
;    pass 2: the frames again -> 16-color dots -> FSEG (2 dots a byte)
;  More than MAXFR frames: every "step"-th one is kept (its time = the
;  time of the frames it stands for).
;  Memory: GSEG 6000h (canvas, its copy, LZW tables; C000-FFFF = the stack), FSEG 7000h
;  (frames). TKx86 uses 1000h, 5000h (this program) and 8000h (BASIC).
; =====================================================================
GSEG    equ     6000h
FSEG    equ     7000h
CANV    equ     0               ; up to 160 x 100
CANV2   equ     4000h           ; the canvas kept for disposal 3
LZPRE   equ     8000h           ; LZW: 4096 words
LZSUF   equ     0A000h          ;      4096 bytes
LZSTK   equ     0B000h          ;      4096 bytes
MAXFR   equ     30

; ---------------------------------------------------------------------
;  gif_open : after "GI". Header, the global colors, count the frames.
;  CF = 1: perr set. Out: imgw x imgh = jw x jh, gnfr
; ---------------------------------------------------------------------
gif_open:
        mov     byte [perr], 5
        call    rd_byte
        cmp     al, 'F'
        jne     .bad
        call    rd_byte
        cmp     al, '8'
        jne     .bad
        call    rd_byte
        cmp     al, '7'
        je      .v
        cmp     al, '9'
        jne     .bad
.v:     call    rd_byte
        cmp     al, 'a'
        jne     .bad
        mov     byte [perr], 1
        call    rd_lew
        mov     [imgw], ax
        mov     [jw], ax
        call    rd_lew
        mov     [imgh], ax
        mov     [jh], ax
        call    rd_byte                 ; flags
        mov     [gflags], al
        call    rd_byte
        mov     [gbg], al
        call    rd_byte                 ; (aspect)
        cmp     word [imgw], 0
        je      .bad
        cmp     word [imgh], 0
        je      .bad
        mov     byte [perr], 4
        cmp     word [imgw], MAXW
        ja      .bad
        cmp     word [imgh], MAXW
        ja      .bad
        mov     byte [perr], 1
        mov     word [gctn], 0
        test    byte [gflags], 80h
        jz      .scan
        mov     cl, [gflags]
        and     cl, 7
        mov     ax, 2
        shl     ax, cl
        mov     [gctn], ax
        mov     cx, ax                  ; the global colors, R,G,B
        imul    cx, 3
        mov     di, gct
.g:     call    rd_byte
        stosb
        loop    .g
.scan:  mov     word [gnfr], 0          ; count the frames (no decoding)
.blk:   call    rd_byte
        cmp     al, 2Ch
        je      .img
        cmp     al, 21h
        jne     .end                    ; 3Bh (the end) or anything else
        call    rd_byte                 ; label
        call    gif_skipsub
        jmp     .blk
.img:   mov     cx, 8                   ; place and size
.i8:    call    rd_byte
        loop    .i8
        call    rd_byte                 ; flags: a local color table?
        test    al, 80h
        jz      .nl
        mov     cl, al
        and     cl, 7
        mov     ax, 2
        shl     ax, cl
        mov     cx, ax
        imul    cx, 3
.lc:    call    rd_byte
        loop    .lc
.nl:    call    rd_byte                 ; LZW code size
        call    gif_skipsub
        inc     word [gnfr]
        cmp     word [gnfr], 60000
        jb      .blk
.end:   cmp     word [gnfr], 0
        je      .bad
        clc
        ret
.bad:   stc
        ret

rd_lew:                                 ; AX = 2 bytes (low first)
        call    rd_byte
        mov     ah, al
        call    rd_byte
        xchg    al, ah
        ret

gif_skipsub:                            ; skip data sub-blocks up to the 0 block
.s:     call    rd_byte
        movzx   cx, al
        jcxz    .r
.k:     call    rd_byte
        loop    .k
        jmp     .s
.r:     ret

; ---------------------------------------------------------------------
;  gif_conv : (from convert) fit, 2 passes. CF = 1: broken
; ---------------------------------------------------------------------
gif_conv:
        mov     [errsp], sp
        call    fit_size                ; tw, th, gw, gh, npts, smode
        mov     byte [sf], 2            ; Soft: 2 x 2 points a dot
        cmp     byte [smode], 0
        je      .sf
        mov     byte [sf], 1
.sf:    movzx   ax, byte [sf]           ; the canvas: cw x ch points
        mul     word [gw]
        mov     [cw], ax
        movzx   ax, byte [sf]
        mul     word [gh]
        mov     [cht], ax
        mov     si, gxs                 ; xs[s] = (2s+1) * W / (2 cw)
        mov     cx, [cw]
        mov     bx, [imgw]
        call    gif_points
        mov     si, gys
        mov     cx, [cht]
        mov     bx, [imgh]
        call    gif_points
        mov     ax, [gnfr]              ; step = ceil(frames / MAXFR)
        add     ax, MAXFR - 1
        xor     dx, dx
        mov     bx, MAXFR
        div     bx
        mov     [gstep], ax
        mov     bx, ax                  ; kept = ceil(frames / step)
        mov     ax, [gnfr]
        add     ax, bx
        dec     ax
        xor     dx, dx
        div     bx
        mov     [nkeep], ax
        mov     ax, [npts]              ; bytes of a frame in FSEG
        inc     ax
        shr     ax, 1
        mov     [frsz], ax
        mov     byte [filepal], 0
        mov     byte [gpass], 1         ; ---- pass 1: the colors
        call    gif_decode
        push    ds                      ; the sample -> img
        push    es
        push    ds
        pop     es
        mov     ax, FSEG
        mov     ds, ax
        xor     si, si
        mov     di, img
        mov     cx, [es:npts]
        imul    cx, 3
        rep     movsb
        pop     es
        pop     ds
        call    gif_palette
        mov     byte [gpass], 2         ; ---- pass 2: the frames
        mov     word [nfr], 0
        call    gif_decode
        cmp     word [nfr], 0           ; (no frame came out: broken)
        je      gif_bad
        clc
        ret

; SI = table, CX = points, BX = pixels: [SI+2s] = (2s+1) * BX / (2 CX)
gif_points:
        xor     di, di
.p:     lea     eax, [edi*2+1]
        movzx   edx, bx
        imul    eax, edx
        movzx   ebp, cx
        shl     ebp, 1
        xor     edx, edx
        div     ebp
        mov     [si], ax
        add     si, 2
        inc     di
        cmp     di, cx
        jb      .p
        ret

; the 16 colors from the sample in img -> curpalp / curnp (gpalp / gpaln)
gif_palette:
        cmp     byte [tone], 0
        jne     .mono
        cmp     byte [palmode], 0
        jne     .vga
        cmp     word [mcount], 16       ; 16 colors or less: the GIF's own
        ja      .mc
        mov     cx, [mcount]            ; mpal (R,G,B) -> ctab (B,G,R,0)
        mov     ax, cx
        shl     ax, 2
        mov     [ctabsz], ax
        mov     si, mpal
        mov     di, ctab
.c:     mov     al, [si+2]
        mov     [di], al
        mov     al, [si+1]
        mov     [di+1], al
        mov     al, [si]
        mov     [di+2], al
        mov     byte [di+3], 0
        add     si, 3
        add     di, 4
        loop    .c
        call    file_colors
        jmp     .own
.mc:    call    median_cut
.own:   mov     word [curpalp], ownpal
        mov     ax, [ownnp]
        mov     [curnp], ax
        jmp     .r
.vga:   mov     word [curpalp], vgapal
        mov     word [curnp], 16
        jmp     .r
.mono:  call    mono_levels
.r:     mov     ax, [curpalp]
        mov     [gpalp], ax
        mov     ax, [curnp]
        mov     [gpaln], ax
        ret

; ---------------------------------------------------------------------
;  gif_decode : the whole file once ([gpass] 1 or 2)
; ---------------------------------------------------------------------
gif_decode:
        push    fs
        mov     ax, GSEG
        mov     fs, ax
        call    rd_reset
        mov     cx, 13                  ; header + screen
.h:     call    rd_byte
        loop    .h
        mov     cx, [gctn]
        imul    cx, 3
        jcxz    .h2
.h1:    call    rd_byte
        loop    .h1
.h2:    mov     word [mcount], 0        ; the merged list, from empty
        mov     di, gfmap
        mov     cx, 256
        mov     ax, 0FFFFh
        rep     stosw
        mov     word [curmap], gfmap    ; the global table first
        mov     word [curtab], gct
        mov     ax, [gctn]
        mov     [curtn], ax
        mov     al, [gbg]               ; the background: the global bg color, else black
        movzx   ax, al
        cmp     ax, [gctn]
        jb      .bg
        mov     si, black3
        call    gif_merge
        jmp     .bg2
.bg:    call    gif_map
.bg2:   mov     [bgval], al
        mov     ax, [cw]                ; canvas = background
        mul     word [cht]
        mov     cx, ax
        xor     di, di
        mov     al, [bgval]
.cf:    mov     [fs:di], al
        inc     di
        loop    .cf
        xor     ax, ax
        mov     [fi], ax
        mov     [kacc], ax
        mov     [pdisp], al
        call    gce_reset
.blk:   call    rd_byte
        cmp     al, 2Ch
        je      .img
        cmp     al, 21h
        jne     .done
        call    rd_byte
        cmp     al, 0F9h                ; graphic control: time, see-through, disposal
        jne     .skip
        call    rd_byte                 ; (4)
        call    rd_byte
        mov     ah, al
        shr     al, 2
        and     al, 7
        mov     [gdisp], al
        mov     [gtfl], ah
        call    rd_lew
        mov     [gdelay], ax
        call    rd_byte
        mov     [gtrans], al
        and     byte [gtfl], 1
.skip:  call    gif_skipsub
        jmp     .blk
.img:   call    gif_frame
        mov     ax, [fi]
        cmp     ax, [gnfr]
        jb      .blk
.done:  pop     fs
        ret

gce_reset:
        mov     word [gdelay], 0
        mov     byte [gdisp], 0
        mov     byte [gtfl], 0
        ret

; one frame: disposal of the one before, its colors, LZW -> canvas,
; then (the last of its group) the kept frame out
gif_frame:
        cmp     byte [pdisp], 2         ; the frame before: back to the background
        jne     .d3
        mov     ax, [prx]
        mov     [frx], ax
        mov     ax, [pry]
        mov     [fry], ax
        mov     ax, [prw]
        mov     [frw], ax
        mov     ax, [prh]
        mov     [frh], ax
        call    gif_fillrect
        jmp     .d0
.d3:    cmp     byte [pdisp], 3         ; the frame before: as it was before it
        jne     .d0
        push    ds
        push    es
        mov     ax, GSEG
        mov     ds, ax
        mov     es, ax
        mov     si, CANV2
        xor     di, di
        mov     cx, 16000 / 2
        rep     movsw
        pop     es
        pop     ds
.d0:    call    rd_lew
        mov     [frx], ax
        call    rd_lew
        mov     [fry], ax
        call    rd_lew
        mov     [frw], ax
        call    rd_lew
        mov     [frh], ax
        call    rd_byte
        mov     [fflags], al
        cmp     word [frw], MAXW
        ja      gif_bad
        mov     word [curmap], gfmap
        mov     word [curtab], gct
        mov     ax, [gctn]
        mov     [curtn], ax
        test    byte [fflags], 80h      ; a local color table
        jz      .nl
        mov     cl, [fflags]
        and     cl, 7
        mov     ax, 2
        shl     ax, cl
        mov     [curtn], ax
        mov     cx, ax
        imul    cx, 3
        mov     di, lct
.lc:    call    rd_byte
        stosb
        loop    .lc
        mov     di, lfmap
        mov     cx, 256
        mov     ax, 0FFFFh
        rep     stosw
        mov     word [curmap], lfmap
        mov     word [curtab], lct
.nl:    cmp     byte [gdisp], 3         ; keep the canvas to put it back after
        jne     .lz
        cmp     word [fi], 0            ; (the first frame: nothing before it -> keep it,
        jne     .k3                     ;  as most viewers do)
        mov     byte [gdisp], 1
        jmp     .lz
.k3:    push    ds
        push    es
        mov     ax, GSEG
        mov     ds, ax
        mov     es, ax
        xor     si, si
        mov     di, CANV2
        mov     cx, 16000 / 2
        rep     movsw
        pop     es
        pop     ds
.lz:    call    gif_lzw
        mov     al, [gdisp]             ; for the next frame
        mov     [pdisp], al
        mov     ax, [frx]
        mov     [prx], ax
        mov     ax, [fry]
        mov     [pry], ax
        mov     ax, [frw]
        mov     [prw], ax
        mov     ax, [frh]
        mov     [prh], ax
        mov     ax, [gdelay]            ; time: 0 or 1 -> 0.1 s (as browsers)
        cmp     ax, 2
        jae     .t
        mov     ax, 10
.t:     add     [kacc], ax
        call    gce_reset
        mov     ax, [fi]                ; the last frame of its group: out
        inc     ax
        mov     [fi], ax
        cmp     ax, [gnfr]
        je      .out
        xor     dx, dx
        div     word [gstep]
        test    dx, dx
        jnz     .r
        dec     ax                      ; AX = group number
        jmp     .o2
.out:   mov     ax, [fi]
        dec     ax
        xor     dx, dx
        div     word [gstep]
.o2:    call    gif_out
        mov     word [kacc], 0
.r:     ret

gif_bad:
        jmp     jfail

; the frame rect (frx, fry, frw, frh) -> background on the canvas
gif_fillrect:
        xor     bx, bx                  ; r
.r:     mov     si, bx
        shl     si, 1
        mov     ax, [gys + si]
        sub     ax, [fry]
        jb      .rn
        cmp     ax, [frh]
        jae     .rn
        xor     cx, cx                  ; s
.s:     mov     si, cx
        shl     si, 1
        mov     ax, [gxs + si]
        sub     ax, [frx]
        jb      .sn
        cmp     ax, [frw]
        jae     .sn
        mov     ax, bx
        mul     word [cw]
        add     ax, cx
        mov     di, ax
        mov     al, [bgval]
        mov     [fs:di], al
.sn:    inc     cx
        cmp     cx, [cw]
        jb      .s
.rn:    inc     bx
        cmp     bx, [cht]
        jb      .r
        ret

; ---------------------------------------------------------------------
;  gif_lzw : the image data of a frame -> rows -> gif_row
; ---------------------------------------------------------------------
gif_lzw:
        call    rd_byte                 ; min code size
        cmp     al, 2
        jb      .b0
        cmp     al, 11
        ja      .b0
        jmp     .ok
.b0:    jmp     gif_bad
.ok:    mov     [lmcs], al
        mov     cl, al
        mov     ax, 1
        shl     ax, cl
        mov     [lclear], ax
        mov     word [blkleft], 0
        mov     byte [leod], 0
        xor     eax, eax
        mov     [lbits], eax
        mov     byte [lnbits], 0
        mov     word [pcol], 0          ; the row being filled
        mov     word [prow], 0
        mov     byte [ipass], 0
        mov     word [irow], 0
        mov     byte [fdone], 0
        cmp     word [frh], 0
        jne     .reset
        mov     byte [fdone], 1
.reset: mov     cl, [lmcs]
        inc     cl
        mov     [lsize], cl
        mov     ax, [lclear]
        add     ax, 2
        mov     [lnext], ax
        mov     word [lold], 0FFFFh
.code:  call    lzw_code                ; AX = code. CF = 1: no more data
        jc      .end
        cmp     ax, [lclear]
        je      .reset
        mov     dx, [lclear]
        inc     dx
        cmp     ax, dx                  ; end of information
        je      .end
        cmp     word [lold], 0FFFFh
        jne     .norm
        cmp     ax, [lclear]            ; the first code: a root
        jae     .end
        mov     [lold], ax
        mov     [lfirst], al
        call    gif_pix
        jmp     .code
.norm:  mov     [lcode], ax
        xor     di, di                  ; DI = stack depth
        cmp     ax, [lnext]
        jb      .known
        ja      .end                    ; broken
        mov     bl, [lfirst]            ; KwKwK
        mov     [fs:LZSTK + di], bl
        inc     di
        mov     ax, [lold]
.known: mov     dx, [lclear]
        add     dx, 2
.chain: cmp     ax, dx
        jb      .root
        cmp     di, 4095
        jae     .end
        mov     si, ax
        mov     bl, [fs:LZSUF + si]
        mov     [fs:LZSTK + di], bl
        inc     di
        shl     si, 1
        mov     ax, [fs:LZPRE + si]
        jmp     .chain
.root:  cmp     ax, [lclear]
        jae     .end                    ; broken
        mov     [lfirst], al
        mov     [fs:LZSTK + di], al
        inc     di
.out:   dec     di                      ; the stack, last in first
        mov     al, [fs:LZSTK + di]
        push    di
        call    gif_pix
        pop     di
        test    di, di
        jnz     .out
        mov     si, [lnext]             ; new code = old + first
        cmp     si, 4096
        jae     .nn
        mov     al, [lfirst]
        mov     [fs:LZSUF + si], al
        shl     si, 1
        mov     ax, [lold]
        mov     [fs:LZPRE + si], ax
        inc     word [lnext]
        mov     cl, [lsize]
        mov     ax, 1
        shl     ax, cl
        cmp     [lnext], ax
        jb      .nn
        cmp     cl, 12
        jae     .nn
        inc     byte [lsize]
.nn:    mov     ax, [lcode]
        mov     [lold], ax
        jmp     .code
.end:   cmp     byte [leod], 0          ; the rest of the data blocks
        jne     .r
.sk:    cmp     word [blkleft], 0
        je      .s0
        call    rd_byte
        dec     word [blkleft]
        jmp     .sk
.s0:    call    gif_skipsub
.r:     ret

lzw_code:                               ; AX = next code ([lsize] bits). CF = 1: data ended
.f:     mov     cl, [lnbits]
        cmp     cl, [lsize]
        jae     .take
        call    lzw_byte
        jc      .r
        movzx   eax, al
        shl     eax, cl
        or      [lbits], eax
        add     byte [lnbits], 8
        jmp     .f
.take:  mov     eax, [lbits]
        mov     cl, [lsize]
        mov     edx, 1
        shl     edx, cl
        dec     edx
        and     eax, edx
        shr     dword [lbits], cl
        sub     [lnbits], cl
        clc
.r:     ret

lzw_byte:                               ; AL = next byte of the data blocks. CF = 1: the 0 block
        cmp     word [blkleft], 0
        jne     .b
        cmp     byte [leod], 0
        jne     .e
        call    rd_byte
        movzx   ax, al
        mov     [blkleft], ax
        test    ax, ax
        jnz     .b
        mov     byte [leod], 1
.e:     stc
        ret
.b:     dec     word [blkleft]
        call    rd_byte
        clc
        ret

; AL = a pixel (color number of the frame's table) -> the row buffer;
; a full row -> gif_row, then the next row (interlace order too)
gif_pix:
        cmp     byte [fdone], 0
        jne     .r
        mov     bx, [pcol]
        mov     [rowbuf + bx], al
        inc     bx
        mov     [pcol], bx
        cmp     bx, [frw]
        jb      .r
        mov     word [pcol], 0
        mov     ax, [irow]              ; this row (from the frame top)
        call    gif_row
        test    byte [fflags], 40h
        jnz     .il
        inc     word [irow]
        mov     ax, [irow]
        cmp     ax, [frh]
        jb      .r
        mov     byte [fdone], 1
        ret
.il:    movzx   bx, byte [ipass]        ; interlaced: rows 0,8.. / 4,12.. / 2,6.. / 1,3..
        mov     al, [il_step + bx]
        movzx   ax, al
        add     ax, [irow]
.nx:    cmp     ax, [frh]
        jb      .set
        inc     byte [ipass]
        movzx   bx, byte [ipass]
        cmp     bx, 4
        jae     .fin
        mov     al, [il_start + bx]
        movzx   ax, al
        jmp     .nx
.set:   mov     [irow], ax
.r:     ret
.fin:   mov     byte [fdone], 1
        ret

; AX = row of the frame (rowbuf full): its points on the canvas
gif_row:
        add     ax, [fry]
        mov     [gy], ax
        xor     bx, bx                  ; r
.r:     mov     si, bx
        shl     si, 1
        mov     ax, [gys + si]
        cmp     ax, [gy]
        jne     .rn
        push    bx
        mov     ax, bx
        mul     word [cw]
        mov     [crow], ax              ; canvas row offset
        xor     cx, cx                  ; s
.s:     mov     si, cx
        shl     si, 1
        mov     ax, [gxs + si]
        sub     ax, [frx]
        jb      .sn
        cmp     ax, [frw]
        jae     .sn
        mov     si, ax
        mov     al, [rowbuf + si]
        cmp     byte [gtfl], 0          ; see-through: the canvas stays
        je      .p
        cmp     al, [gtrans]
        je      .sn
.p:     push    cx
        call    gif_map                 ; AL = color of the merged list
        pop     cx
        mov     di, [crow]
        add     di, cx
        mov     [fs:di], al
.sn:    inc     cx
        cmp     cx, [cw]
        jb      .s
        pop     bx
.rn:    inc     bx
        cmp     bx, [cht]
        jb      .r
        ret

; AL = color number of the current table -> AL = number in mpal
gif_map:
        movzx   bx, al
        cmp     bx, [curtn]
        jb      .in
        xor     bx, bx                  ; (a number past the table)
.in:    mov     si, [curmap]
        shl     bx, 1
        mov     ax, [si + bx]
        cmp     ax, 0FFFFh
        jne     .r
        push    bx
        shr     bx, 1
        mov     si, bx
        shl     si, 1
        add     si, bx
        add     si, [curtab]
        call    gif_merge
        pop     bx
        mov     si, [curmap]
        mov     [si + bx], ax
.r:     ret

; SI = R,G,B -> AX = its number in mpal (added if new; full: the nearest)
gif_merge:
        xor     cx, cx
        mov     di, mpal
.f:     cmp     cx, [mcount]
        jae     .nf
        mov     al, [si]
        cmp     al, [di]
        jne     .fn
        mov     ax, [si+1]
        cmp     ax, [di+1]
        je      .got
.fn:    add     di, 3
        inc     cx
        jmp     .f
.nf:    cmp     cx, 256
        jae     .near
        mov     al, [si]                ; new
        mov     [di], al
        mov     ax, [si+1]
        mov     [di+1], ax
        inc     word [mcount]
.got:   mov     ax, cx
        ret
.near:  mov     dword [bestd], 0FFFFFFFFh
        xor     cx, cx
        mov     di, mpal
.n:     xor     edx, edx
        xor     bx, bx
.nc:    movzx   eax, byte [si+bx]
        movzx   ebp, byte [di+bx]
        sub     eax, ebp
        imul    eax, eax
        add     edx, eax
        inc     bx
        cmp     bx, 3
        jb      .nc
        cmp     edx, [bestd]
        jae     .nn
        mov     [bestd], edx
        mov     [gbest], cx
.nn:    add     di, 3
        inc     cx
        cmp     cx, 256
        jb      .n
        mov     ax, [gbest]
        ret

; ---------------------------------------------------------------------
;  gif_out : AX = kept frame number. The canvas -> img (gw x gh, the
;  average of sf x sf points), turned. Pass 1: some dots into the sample
;  (FSEG). Pass 2: 16 colors -> FSEG frame AX, its time.
; ---------------------------------------------------------------------
gif_out:
        mov     [kout], ax
        mov     di, img
        xor     dx, dx                  ; v
.v:     xor     cx, cx                  ; u
.u:     push    cx
        push    dx
        mov     ax, dx                  ; first point: (sf v) * cw + sf u
        movzx   bx, byte [sf]
        mul     bx
        mul     word [cw]
        mov     si, ax
        mov     ax, cx
        mul     bx
        add     si, ax
        xor     ebx, ebx                ; sums R, G, B
        xor     ebp, ebp
        xor     edx, edx
        movzx   cx, byte [sf]
.py:    push    cx
        push    si
        movzx   cx, byte [sf]
.px:    push    si
        movzx   si, byte [fs:si]
        mov     ax, si
        shl     si, 1
        add     si, ax
        add     si, mpal
        movzx   eax, byte [si]
        add     ebx, eax
        movzx   eax, byte [si+1]
        add     ebp, eax
        movzx   eax, byte [si+2]
        add     edx, eax
        pop     si
        inc     si
        loop    .px
        pop     si
        add     si, [cw]
        pop     cx
        loop    .py
        cmp     byte [sf], 1
        je      .one
        shr     ebx, 2                  ; 4 points
        shr     ebp, 2
        shr     edx, 2
.one:   mov     [di], bl
        mov     ax, bp
        mov     [di+1], al
        mov     [di+2], dl
        add     di, 3
        pop     dx
        pop     cx
        inc     cx
        cmp     cx, [gw]
        jb      .u
        inc     dx
        cmp     dx, [gh]
        jb      .v
        push    fs
        call    turn_img                ; (uses rowbuf: free between frames)
        pop     fs
        cmp     byte [gpass], 1
        jne     .p2
        ; ---- pass 1: dot p goes to the sample when p mod kept = this frame
        push    es
        mov     ax, FSEG
        mov     es, ax
        mov     ax, [kout]
        mov     bx, ax                  ; BX = p
        mov     dx, [nkeep]
.s:     cmp     bx, [npts]
        jae     .se
        mov     si, bx
        imul    si, 3
        mov     di, si
        add     si, img
        movsb
        movsb
        movsb
        add     bx, dx
        jmp     .s
.se:    pop     es
        ret
.p2:    ; ---- pass 2: 16 colors, packed into FSEG
        cmp     byte [tone], 0
        jne     .mono
        call    map_colors
        jmp     .pk
.mono:  call    mono_mapimg
.pk:    mov     ax, [kout]
        call    pack_frame
        mov     bx, [kout]
        shl     bx, 1
        mov     ax, [kacc]
        mov     [fdel + bx], ax
        mov     ax, [kout]              ; frames ready
        inc     ax
        mov     [nfr], ax
        ret

; ---------------------------------------------------------------------
;  frames in FSEG: frame k at k * frsz, 2 dots a byte (high half first)
; ---------------------------------------------------------------------
pack_frame:                             ; AX = k: imap -> FSEG
        push    es
        mul     word [frsz]
        mov     di, ax
        mov     ax, FSEG
        mov     es, ax
        xor     si, si
.p:     mov     al, [imap + si]
        shl     al, 4
        inc     si
        cmp     si, [npts]
        jae     .w
        or      al, [imap + si]
        inc     si
.w:     stosb
        cmp     si, [npts]
        jb      .p
        pop     es
        ret

unpack_frame:                           ; AX = k: FSEG -> imap
        push    ds
        mul     word [frsz]
        mov     si, ax
        mov     cx, [npts]
        mov     ax, FSEG
        mov     ds, ax
        xor     di, di
.u:     lodsb
        mov     ah, al
        shr     al, 4
        mov     [es:imap + di], al
        inc     di
        cmp     di, cx
        jae     .r
        and     ah, 0Fh
        mov     [es:imap + di], ah
        inc     di
        cmp     di, cx
        jb      .u
.r:     pop     ds
        ret

; ---------------------------------------------------------------------
;  play : the frames on screen (the colors are set). One frame: wait a
;  key. More: frame after frame, each for its time, until a key.
;  The key is taken (AX). [pany] = 0: only Enter / Esc end it.
; ---------------------------------------------------------------------
play:
        mov     word [pk], 0
        mov     ax, 0
        call    unpack_frame
        call    draw
        cmp     word [nfr], 1
        ja      .anim
.one:   xor     ah, ah
        int     16h
        call    play_endkey
        jnz     .one
        ret
.anim:  mov     bx, [pk]                ; ticks = time (1/100 s) * 18.2 / 100
        shl     bx, 1
        movzx   eax, word [fdel + bx]
        imul    eax, 91
        add     eax, 250
        xor     edx, edx
        mov     ebx, 500
        div     ebx
        test    ax, ax
        jnz     .tk
        inc     ax
.tk:    mov     [pticks], ax
        xor     ah, ah
        int     1Ah
        mov     [pt0], dx
.w:     mov     ah, 01h
        int     16h
        jnz     .key
        xor     ah, ah
        int     1Ah
        sub     dx, [pt0]
        cmp     dx, [pticks]
        jb      .w
        mov     ax, [pk]                ; the next frame
        inc     ax
        cmp     ax, [nfr]
        jb      .n
        xor     ax, ax
.n:     mov     [pk], ax
        call    unpack_frame
        call    draw_nc
        jmp     .anim
.key:   xor     ah, ah
        int     16h
        call    play_endkey
        jnz     .w
        ret

play_endkey:                            ; AX = key: ZF = 1 if it ends the picture
        cmp     byte [pany], 0
        je      .ee
        cmp     al, al                  ; any key
        ret
.ee:    cmp     al, 0Dh
        je      .r
        cmp     al, 1Bh
.r:     ret

il_start db 0, 4, 2, 1
il_step  db 8, 8, 4, 2
black3   db 0, 0, 0

        section .bss
gflags  resb 1
gbg     resb 1
gctn    resw 1
gct     resb 768
lct     resb 768
gfmap   resw 256
lfmap   resw 256
curmap  resw 1
curtab  resw 1
curtn   resw 1
mpal    resb 768
mcount  resw 1
gbest   resw 1
gnfr    resw 1
gstep   resw 1
nkeep   resw 1
nfr     resw 1                          ; frames in FSEG
frsz    resw 1
fdel    resw MAXFR                      ; their times (1/100 s)
gpass   resb 1
sf      resb 1
cw      resw 1
cht     resw 1
gxs     resw 160
gys     resw 100
bgval   resb 1
fi      resw 1
kacc    resw 1
kout    resw 1
gdelay  resw 1
gdisp   resb 1
gtfl    resb 1
gtrans  resb 1
pdisp   resb 1
prx     resw 1
pry     resw 1
prw     resw 1
prh     resw 1
frx     resw 1
fry     resw 1
frw     resw 1
frh     resw 1
fflags  resb 1
lmcs    resb 1
lclear  resw 1
lsize   resb 1
lnext   resw 1
lold    resw 1
lcode   resw 1
lfirst  resb 1
lbits   resd 1
lnbits  resb 1
blkleft resw 1
leod    resb 1
pcol    resw 1
prow    resw 1
irow    resw 1
ipass   resb 1
fdone   resb 1
gy      resw 1
crow    resw 1
gpalp   resw 1
gpaln   resw 1
pk      resw 1
pany    resb 1                          ; 1 = any key ends play
pticks  resw 1
pt0     resw 1
        section .text
