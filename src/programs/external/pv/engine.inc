;=====================================================================
;  engine.inc - the picture engine of the TKx86 Picture Viewer
;  (no file or screen menus here: those are in the main program)
;    pic_open   : type and size of the file the reader is at
;    convert    : read + shrink + turn + 16 colors   (uses boxw/boxh,
;                 rot, dotmode)
;    show       : nearest colors, VGA colors, half blocks on screen
;    show_tone  : the same, or Gray / Green (mono_map)
;  The file is read only through rd_reset / rd_byte (the reader part).
;=====================================================================
MAXW    equ     4096            ; widest BMP (row buffer)
MAXPTS  equ     4000            ; 80 x 50 dots
RBSZ    equ     14400           ; row buffer (JPEG planes at +8192)

; =====================================================================
;  set_box : AL = 'L'/'M'/'S'  -> boxw/boxh.  CF=1 if other key
; =====================================================================
set_box:
        cmp     al, 'L'
        jne     .m
        mov     word [boxw], 80
        mov     word [boxh], 50
        clc
        ret
.m:     cmp     al, 'M'
        jne     .s
        mov     word [boxw], 40
        mov     word [boxh], 25
        clc
        ret
.s:     cmp     al, 'S'
        jne     .no
        mov     word [boxw], 20
        mov     word [boxh], 12
        clc
        ret
.no:    stc
        ret

; =====================================================================
;  convert : fit size, read + shrink picture, make own 16 colors
; =====================================================================
convert:
        cmp     byte [ftype], 2
        jne     .ng
        jmp     gif_conv
.ng:    call    fit_size
        call    make_cols
        call    read_pixels
        jc      .bad
        call    turn_img
        call    median_cut
        clc
.bad:   ret

; ---------------------------------------------------------------------
;  fit_size : keep the picture's shape inside boxw x boxh dots.
;  One dot on a 4:3 screen is 1 wide : 1.2 high  (= 5 : 6).
;  Result tw, th. A small picture is made larger to fill the box
;  (then every dot takes one pixel: smode = 1).
; ---------------------------------------------------------------------
fit_size:
        mov     ax, [imgw]
        mov     bx, [imgh]
        test    byte [rot], 1
        jz      .nosw
        xchg    ax, bx                  ; 90 / 270: picture is turned
.nosw:  mov     [ew], ax
        mov     [eh], bx
        movzx   eax, word [ew]
        movzx   ebx, word [boxh]
        imul    eax, ebx
        imul    eax, 6                  ; A = imgW * boxH * 6
        movzx   ecx, word [boxw]
        movzx   ebx, word [eh]
        imul    ecx, ebx
        imul    ecx, 5                  ; B = boxW * imgH * 5
        cmp     eax, ecx
        jb      .tall
        ; wide picture: tw = boxW, th = B / (imgW*6)
        mov     ax, [boxw]
        mov     [tw], ax
        movzx   ebx, word [ew]
        imul    ebx, 6
        mov     eax, ecx
        call    divround
        mov     bx, [boxh]
        call    clamp1
        mov     [th], ax
        jmp     .lim
.tall:  ; tall picture: th = boxH, tw = A / (imgH*5)
        mov     cx, [boxh]
        mov     [th], cx
        movzx   ebx, word [eh]
        imul    ebx, 5
        call    divround
        mov     bx, [boxw]
        call    clamp1
        mov     [tw], ax
.lim:   ; a small picture is made larger (smode: middle pixel then)
        mov     al, [dotmode]
        mov     [smode], al
        mov     ax, [tw]
        cmp     ax, [ew]
        ja      .up
        mov     ax, [th]
        cmp     ax, [eh]
        jbe     .l2
.up:    mov     byte [smode], 1
.l2:    mov     ax, [tw]
        mov     bx, [th]
        test    byte [rot], 1
        jz      .g
        xchg    ax, bx
.g:     mov     [gw], ax                ; shrink grid = unturned shape
        mov     [gh], bx
        mov     ax, [tw]
        mul     word [th]
        mov     [npts], ax
        ret

; eax = round(eax / ebx)
divround:
        mov     edx, ebx
        shr     edx, 1
        add     eax, edx
        xor     edx, edx
        div     ebx
        ret

; ax = clamp(ax, 1, bx)
clamp1:
        cmp     ax, 1
        jae     .a
        mov     ax, 1
.a:     cmp     ax, bx
        jbe     .b
        mov     ax, bx
.b:     ret

; ---------------------------------------------------------------------
;  make_cols : colfrom[t] = t * imgW / tw   (t = 0..tw)
;  dot t takes source columns colfrom[t] .. colfrom[t+1]-1
; ---------------------------------------------------------------------
make_cols:
        xor     cx, cx
        mov     di, colfrom
.c:     movzx   eax, cx
        movzx   ebx, word [imgw]
        imul    eax, ebx
        xor     edx, edx
        movzx   ebx, word [gw]
        div     ebx
        mov     [di], ax
        add     di, 2
        inc     cx
        cmp     cx, [gw]
        jbe     .c
        ret

; ---------------------------------------------------------------------
;  Row pipeline shared by every file type:
;    start_rows, then process_row (AX = row from the top, pixels as
;    B,G,R in rowbuf) for each source row, then finish_rows.
;  Each row is added into the accumulators of its dot-row; a dot-row
;  is written when the next one starts. Only one row is in memory.
; ---------------------------------------------------------------------
read_pixels:
        cmp     byte [ftype], 1
        jne     read_bmp
        jmp     read_jpeg

start_rows:
        call    clear_acc
        mov     word [cur_ty], 0FFFFh
        ret

finish_rows:
        cmp     byte [smode], 0
        jne     .d
        call    flush
.d:     ret

process_row:
        mov     [ycur], ax
        cmp     byte [smode], 0
        jne     .dot
        ; ty = y * gh / imgH
        movzx   eax, ax
        movzx   ebx, word [gh]
        imul    eax, ebx
        xor     edx, edx
        movzx   ebx, word [imgh]
        div     ebx
        cmp     ax, [cur_ty]
        je      .add
        cmp     word [cur_ty], 0FFFFh
        je      .first
        push    ax
        call    flush
        pop     ax
.first: mov     [cur_ty], ax
.add:   call    accum_row
        ret

        ; ---- dot mode: no average, take the middle pixel ----
        ; dot-row t uses source row sy(t) = (2t+1)*imgH / (2*gh).
        ; From t = b-1 (b = y*gh/imgH) on, every t with sy(t) = y takes
        ; this row (a larger picture: several dot-rows take one row).
.dot:   movzx   eax, ax
        movzx   ebx, word [gh]
        imul    eax, ebx
        xor     edx, edx
        movzx   ebx, word [imgh]
        div     ebx                     ; b
        test    ax, ax
        jz      .t0
        dec     ax
.t0:    mov     [tcand], ax
.try:   mov     ax, [tcand]
        cmp     ax, [gh]
        jae     .tr
        movzx   eax, ax
        lea     eax, [eax*2+1]
        movzx   ebx, word [imgh]
        imul    eax, ebx
        movzx   ebx, word [gh]
        shl     ebx, 1
        xor     edx, edx
        div     ebx                     ; sy(t)
        cmp     ax, [ycur]
        ja      .tr
        jb      .tn
        call    sample_row
.tn:    inc     word [tcand]
        jmp     .try
.tr:    ret

;---------------------------------------------------------------------
;  read_bmp : BMP rows (bottom-up or top-down) -> row pipeline
; ---------------------------------------------------------------------
read_bmp:
        mov     [errsp], sp
        call    rd_reset
        mov     eax, [hdr+10]           ; to the pixel data
        call    rd_skipto
        call    start_rows
        mov     word [rowi], 0
.row:   mov     di, rowbuf
        cmp     byte [bpp], 24
        je      .rd
        mov     di, idx                 ; raw numbers -> idx (free now)
.rd:    mov     cx, [rowbytes]
.b:     call    rd_byte
        stosb
        loop    .b
        cmp     byte [bpp], 24
        je      .rok
        call    expand_row
.rok:   mov     ax, [rowi]              ; row number from the top
        cmp     byte [topdown], 1
        je      .td
        mov     ax, [imgh]
        dec     ax
        sub     ax, [rowi]
.td:    call    process_row
        inc     word [rowi]
        mov     ax, [rowi]
        cmp     ax, [imgh]
        jb      .row
        call    finish_rows
        clc
        ret

rd_skipto:                              ; read on until file position = EAX
        cmp     [fpos], eax
        jae     .r
        push    eax
        call    rd_byte
        pop     eax
        jmp     rd_skipto
.r:     ret

; ---------------------------------------------------------------------
;  pic_open : the reader is at a file. Find its type and size.
;  CF=1: [perr] 1 cannot read, 2 BMP kind, 3 JPEG kind, 4 too large,
;  5 not a BMP / JPEG / GIF.  Out: ftype (0 BMP, 1 JPEG, 2 GIF), jw x jh = the
;  picture, imgw x imgh = what the row pipeline gets.
; ---------------------------------------------------------------------
pic_open:
        mov     [errsp], sp
        mov     byte [perr], 1
        mov     byte [filepal], 0
        call    rd_reset
        call    rd_byte
        mov     [hdr], al
        call    rd_byte
        mov     [hdr+1], al
        cmp     word [hdr], 0D8FFh      ; FF D8 = JPEG
        jne     .notjpg
        mov     byte [ftype], 1
        mov     byte [jmode], 0
        call    jpeg_parse              ; size only
        jnc     .ok
        mov     al, [jerr]
        mov     byte [perr], 3
        cmp     al, 3
        je      .bad
        cmp     al, 2
        je      .bad
        mov     byte [perr], 4
        cmp     al, 4
        je      .bad
        mov     byte [perr], 1
.bad:   stc
        ret
.ok:    clc
        ret
.notjpg:
        mov     byte [perr], 5
        cmp     word [hdr], 'GI'        ; GIF (gif.inc)
        jne     .notgif
        mov     byte [ftype], 2
        jmp     gif_open
.notgif:
        cmp     word [hdr], 'BM'
        jne     .bad
        mov     byte [perr], 1
        mov     byte [ftype], 0
        mov     di, hdr+2               ; the rest of the 54-byte header
        mov     cx, 52
.h:     call    rd_byte
        mov     [di], al
        inc     di
        loop    .h
        mov     byte [perr], 2
        mov     ax, [hdr+28]            ; bits per pixel: 1, 4, 8, 24
        cmp     ax, 24
        je      .bppok
        cmp     ax, 8
        je      .bppok
        cmp     ax, 4
        je      .bppok
        cmp     ax, 1
        jne     .bad
.bppok: mov     [bpp], al
        cmp     dword [hdr+30], 0       ; no compression
        jne     .bad
        mov     byte [perr], 1
        mov     eax, [hdr+18]           ; width
        cmp     eax, 1
        jl      .bad
        mov     byte [perr], 4
        cmp     eax, MAXW
        jg      .bad
        mov     [imgw], ax
        mov     [jw], ax
        mov     eax, [hdr+22]           ; height (negative = top-down)
        mov     byte [topdown], 0
        test    eax, eax
        jns     .hpos
        neg     eax
        mov     byte [topdown], 1
.hpos:  mov     byte [perr], 1
        cmp     eax, 1
        jl      .bad
        mov     byte [perr], 4
        cmp     eax, 65535
        jg      .bad
        mov     [imgh], ax
        mov     [jh], ax
        movzx   eax, word [imgw]        ; bytes per row, padded to 4
        movzx   ebx, byte [bpp]
        imul    eax, ebx
        add     eax, 31
        shr     eax, 5
        shl     eax, 2
        mov     [rowbytes], ax
        mov     byte [perr], 1
        cmp     byte [bpp], 24
        je      .ok
        ; ---- 1/4/8 bit: the color list (B,G,R,0 each) ----
        mov     cl, [bpp]
        mov     ax, 1
        shl     ax, cl                  ; 2^bpp colors
        mov     ebx, [hdr+46]           ; colors used (0 = all)
        test    ebx, ebx
        jz      .ncol
        cmp     ebx, eax
        ja      .ncol
        mov     ax, bx
.ncol:  cmp     ax, 16                  ; 16 colors or less:
        ja      .many                   ; use the file's own colors
        mov     byte [filepal], 1
.many:  shl     ax, 2
        mov     [ctabsz], ax
        mov     di, ctab                ; clear the list first
        mov     cx, 512
        xor     ax, ax
        rep     stosw
        mov     eax, [hdr+14]           ; the list starts after the info header
        add     eax, 14
        call    rd_skipto
        mov     cx, [ctabsz]
        mov     di, ctab
.c:     call    rd_byte
        mov     [di], al
        inc     di
        loop    .c
        clc
        ret

; copy the middle pixel of each dot's columns into img row [tcand]
sample_row:
        mov     ax, [tcand]
        mul     word [gw]
        mov     di, ax
        shl     di, 1
        add     di, ax
        add     di, img
        xor     bx, bx
.s:     mov     ax, [colfrom+bx]
        add     ax, [colfrom+bx+2]
        shr     ax, 1                   ; middle column
        mov     si, ax
        shl     si, 1
        add     si, ax
        add     si, rowbuf
        mov     al, [si+2]
        mov     [di], al                ; R
        mov     al, [si+1]
        mov     [di+1], al              ; G
        mov     al, [si]
        mov     [di+2], al              ; B
        add     di, 3
        add     bx, 2
        mov     ax, bx
        shr     ax, 1
        cmp     ax, [gw]
        jb      .s
        ret

; 1/4/8-bit row in idx -> B,G,R in rowbuf, using the color list
expand_row:
        xor     dx, dx                  ; x
        mov     di, rowbuf
.e:     mov     al, [bpp]
        cmp     al, 8
        jne     .e4
        mov     bx, dx
        mov     al, [idx+bx]
        jmp     .put
.e4:    cmp     al, 4
        jne     .e1
        mov     bx, dx
        shr     bx, 1
        mov     al, [idx+bx]
        test    dl, 1
        jnz     .lo
        shr     al, 4                   ; left pixel = high half
        jmp     .put
.lo:    and     al, 0Fh
        jmp     .put
.e1:    mov     bx, dx
        shr     bx, 3
        mov     al, [idx+bx]
        mov     cl, dl
        and     cl, 7
        shl     al, cl                  ; left pixel = top bit
        shr     al, 7
.put:   movzx   bx, al
        shl     bx, 2
        mov     al, [ctab+bx]
        mov     [di], al
        mov     al, [ctab+bx+1]
        mov     [di+1], al
        mov     al, [ctab+bx+2]
        mov     [di+2], al
        add     di, 3
        inc     dx
        cmp     dx, [imgw]
        jb      .e
        ret

clear_acc:
        mov     di, acc
        mov     cx, 80*4
        xor     eax, eax
.z:     mov     [di], eax
        add     di, 4
        loop    .z
        ret

; add the row in rowbuf to acc[tx] = {R, G, B, count} (dwords)
accum_row:
        mov     word [txv], 0
        mov     di, acc
.tx:    mov     si, [txv]
        shl     si, 1
        mov     ax, [colfrom+si]
        mov     cx, [colfrom+si+2]
        sub     cx, ax                  ; pixels in this dot
        movzx   edx, cx
        add     [di+12], edx
        mov     si, ax
        shl     si, 1
        add     si, ax
        add     si, rowbuf              ; -> B,G,R of first pixel
        xor     ebx, ebx                ; R
        xor     ebp, ebp                ; G
        xor     edx, edx                ; B
.px:    movzx   eax, byte [si]
        add     edx, eax
        movzx   eax, byte [si+1]
        add     ebp, eax
        movzx   eax, byte [si+2]
        add     ebx, eax
        add     si, 3
        loop    .px
        add     [di], ebx
        add     [di+4], ebp
        add     [di+8], edx
        add     di, 16
        inc     word [txv]
        mov     ax, [txv]
        cmp     ax, [gw]
        jb      .tx
        ret

; write averages of acc into img row cur_ty, clear acc
flush:
        mov     ax, [cur_ty]
        mul     word [gw]
        mov     di, ax
        shl     di, 1
        add     di, ax
        add     di, img
        mov     si, acc
        mov     cx, [gw]
.f:     mov     ebx, [si+12]
        mov     eax, [si]
        xor     edx, edx
        div     ebx
        mov     [di], al                ; R
        mov     eax, [si+4]
        xor     edx, edx
        div     ebx
        mov     [di+1], al              ; G
        mov     eax, [si+8]
        xor     edx, edx
        div     ebx
        mov     [di+2], al              ; B
        xor     eax, eax
        mov     [si], eax
        mov     [si+4], eax
        mov     [si+8], eax
        mov     [si+12], eax
        add     si, 16
        add     di, 3
        loop    .f
        ret

; =====================================================================
;  turn_img : turn the small picture (gw x gh) by rot*90 degrees
;  clockwise into img (tw x th). Only the small picture is moved.
; =====================================================================
turn_img:
        cmp     byte [rot], 0
        je      .r
        ; copy img -> rowbuf (free after reading)
        mov     si, img
        mov     di, rowbuf
        mov     cx, [npts]
        mov     ax, cx
        shl     cx, 1
        add     cx, ax
        rep     movsb
        mov     di, img
        mov     word [py], 0
.y:     mov     word [px], 0
.x:     ; (gx, gy) of final (x, y)
        mov     al, [rot]
        cmp     al, 1
        jne     .n1
        mov     bx, [py]                ; 90:  gx = y, gy = gh-1-x
        mov     dx, [gh]
        dec     dx
        sub     dx, [px]
        jmp     .got
.n1:    cmp     al, 2
        jne     .n2
        mov     bx, [gw]                ; 180: gx = gw-1-x, gy = gh-1-y
        dec     bx
        sub     bx, [px]
        mov     dx, [gh]
        dec     dx
        sub     dx, [py]
        jmp     .got
.n2:    mov     bx, [gw]                ; 270: gx = gw-1-y, gy = x
        dec     bx
        sub     bx, [py]
        mov     dx, [px]
.got:   mov     ax, dx
        mul     word [gw]
        add     ax, bx
        mov     si, ax
        shl     si, 1
        add     si, ax
        add     si, rowbuf
        movsb
        movsb
        movsb
        inc     word [px]
        mov     ax, [px]
        cmp     ax, [tw]
        jb      .x
        inc     word [py]
        mov     ax, [py]
        cmp     ax, [th]
        jb      .y
.r:     ret

; =====================================================================
;  median_cut : choose 15 colors for this picture (+ black = color 0)
;  Boxes of dots are split at the median of their widest channel.
;  The median is found with a 256-step histogram, so no sorting.
; =====================================================================
median_cut:
        cmp     byte [filepal], 0
        je      .mc
        jmp     file_colors
.mc:    ; idx[i] = i
        mov     cx, [npts]
        xor     ax, ax
        mov     di, idx
.i:     mov     [di], ax
        add     di, 2
        inc     ax
        loop    .i
        mov     word [bstart], 0
        mov     ax, [npts]
        mov     [bcnt], ax
        mov     word [nbox], 1

.split: cmp     word [nbox], 15
        jae     .done
        ; ---- find the box + channel with the largest range ----
        mov     byte [bestr], 0
        mov     word [bb], 0
.bl:    mov     si, [bb]
        shl     si, 1
        cmp     word [bcnt+si], 2
        jb      .bnext
        call    box_minmax              ; fills mn[3], mx[3]
        xor     bx, bx
.ch:    mov     al, [mx+bx]
        sub     al, [mn+bx]
        cmp     al, [bestr]
        jbe     .chn
        mov     [bestr], al
        mov     ax, [bb]
        mov     [bestb], ax
        mov     [bestc], bx
        mov     al, [mx+bx]
        mov     [bestmax], al
.chn:   inc     bx
        cmp     bx, 3
        jb      .ch
.bnext: inc     word [bb]
        mov     ax, [bb]
        cmp     ax, [nbox]
        jb      .bl
        cmp     byte [bestr], 0
        je      .done                   ; nothing left to split

        ; ---- histogram of channel bestc in box bestb ----
        mov     di, hist
        mov     cx, 256
        xor     ax, ax
        rep     stosw
        mov     si, [bestb]
        shl     si, 1
        mov     cx, [bcnt+si]
        mov     si, [bstart+si]
        shl     si, 1
        add     si, idx
.h:     call    member_val              ; al = value of member at [si]
        movzx   bx, al
        shl     bx, 1
        inc     word [hist+bx]
        add     si, 2
        loop    .h
        ; ---- median value t ----
        mov     si, [bestb]
        shl     si, 1
        mov     dx, [bcnt+si]
        inc     dx
        shr     dx, 1                   ; half of the count
        xor     bx, bx
        xor     ax, ax
.md:    add     ax, [hist+bx]
        cmp     ax, dx
        jae     .mdok
        add     bx, 2
        jmp     .md
.mdok:  shr     bx, 1                   ; t
        mov     al, [bestmax]
        dec     al
        cmp     bl, al
        jbe     .tok
        mov     bl, al                  ; keep both halves non-empty
.tok:   mov     [tval], bl

        ; ---- partition: values <= t to the front ----
        mov     si, [bestb]
        shl     si, 1
        mov     ax, [bstart+si]
        mov     [pstart], ax
        mov     cx, [bcnt+si]
        shl     ax, 1
        add     ax, idx
        mov     si, ax                  ; i
        mov     di, ax
        add     di, cx
        add     di, cx
        sub     di, 2                   ; j
.pt:    cmp     si, di
        ja      .ptend
        call    member_val
        cmp     al, [tval]
        ja      .swap
        add     si, 2
        jmp     .pt
.swap:  mov     ax, [si]
        xchg    ax, [di]
        mov     [si], ax
        sub     di, 2
        jmp     .pt
.ptend: sub     si, idx
        shr     si, 1                   ; absolute position of 2nd half
        mov     bx, [bestb]
        shl     bx, 1
        mov     ax, si
        sub     ax, [pstart]            ; size of 1st half
        mov     cx, [bcnt+bx]
        sub     cx, ax                  ; size of 2nd half
        mov     [bcnt+bx], ax
        mov     bx, [nbox]
        shl     bx, 1
        mov     [bstart+bx], si
        mov     [bcnt+bx], cx
        inc     word [nbox]
        jmp     .split

.done:  ; ---- palette = average of each box, color 0 = black ----
        mov     byte [ownpal], 0
        mov     byte [ownpal+1], 0
        mov     byte [ownpal+2], 0
        mov     word [bb], 0
        mov     di, ownpal+3
.avg:   mov     si, [bb]
        shl     si, 1
        mov     cx, [bcnt+si]
        mov     [tcnt], cx
        mov     si, [bstart+si]
        shl     si, 1
        add     si, idx
        xor     ebx, ebx
        xor     ebp, ebp
        xor     edx, edx
.as:    push    si
        mov     si, [si]
        mov     ax, si
        shl     si, 1
        add     si, ax
        add     si, img
        movzx   eax, byte [si]
        add     ebx, eax
        movzx   eax, byte [si+1]
        add     ebp, eax
        movzx   eax, byte [si+2]
        add     edx, eax
        pop     si
        add     si, 2
        loop    .as
        movzx   ecx, word [tcnt]
        push    edx
        mov     eax, ebx
        xor     edx, edx
        div     ecx
        mov     [di], al
        mov     eax, ebp
        xor     edx, edx
        div     ecx
        mov     [di+1], al
        pop     eax
        xor     edx, edx
        div     ecx
        mov     [di+2], al
        add     di, 3
        inc     word [bb]
        mov     ax, [bb]
        cmp     ax, [nbox]
        jb      .avg
        mov     ax, [nbox]
        inc     ax
        mov     [ownnp], ax
        call    pal_fix                 ; ver.1b
        ret

; ---------------------------------------------------------------------
;  pal_fix (ver.1b): the median cut can spend several of the 16 colors
;  on almost the same color (a dark picture: many blacks). So
;    1. keep a color only if it is not close to a color kept before
;    2. fill the free places, one by one, with the dot color that is
;       farthest from every color kept (a small red mouth, a pink)
;       until no dot is far any more
; ---------------------------------------------------------------------
PF_SAME equ     3*24*24                 ; closer than this: the same color
PF_NEW  equ     3*12*12                 ; a dot nearer than this: nothing new
pal_fix:
        mov     word [pf_n], 0
        mov     si, ownpal
        mov     word [pf_i], 0
.d:     mov     ax, [pf_i]
        cmp     ax, [ownnp]
        jae     .fill
        mov     di, kpal
        mov     ax, [pf_n]
        mov     [pf_k], ax
.dk:    cmp     word [pf_k], 0
        je      .keep
        call    dist3
        cmp     eax, PF_SAME
        jbe     .skip
        add     di, 3
        dec     word [pf_k]
        jmp     .dk
.keep:  call    copy3                   ; [si] -> [di] (= kpal + n*3)
        inc     word [pf_n]
.skip:  add     si, 3
        inc     word [pf_i]
        jmp     .d

.fill:  cmp     word [pf_n], 16
        jae     .done
        mov     dword [pf_best], 0
        mov     si, img
        mov     word [pf_i], 0
.p:     mov     dword [pf_min], 0FFFFFFFFh
        mov     di, kpal
        mov     ax, [pf_n]
        mov     [pf_k], ax
.k:     call    dist3
        cmp     eax, [pf_min]
        jae     .kn
        mov     [pf_min], eax
.kn:    add     di, 3
        dec     word [pf_k]
        jnz     .k
        mov     eax, [pf_min]
        cmp     eax, [pf_best]
        jbe     .pn
        mov     [pf_best], eax
        mov     [pf_bsi], si
.pn:    add     si, 3
        inc     word [pf_i]
        mov     ax, [pf_i]
        cmp     ax, [npts]
        jb      .p
        cmp     dword [pf_best], PF_NEW
        jb      .done
        mov     si, [pf_bsi]
        mov     ax, [pf_n]
        mov     di, ax
        shl     di, 1
        add     di, ax
        add     di, kpal
        call    copy3
        inc     word [pf_n]
        jmp     .fill

.done:  mov     si, kpal                ; the result back into ownpal
        mov     di, ownpal
        mov     cx, [pf_n]
        mov     [ownnp], cx
.c:     call    copy3
        add     si, 3
        add     di, 3
        loop    .c
        ret

copy3:  mov     al, [si]
        mov     [di], al
        mov     al, [si+1]
        mov     [di+1], al
        mov     al, [si+2]
        mov     [di+2], al
        ret

dist3:                                  ; EAX = squared RGB distance [si] - [di] (keeps others)
        push    bx
        push    edx
        push    ebp
        xor     edx, edx
        xor     bx, bx
.c:     movzx   eax, byte [si+bx]
        movzx   ebp, byte [di+bx]
        sub     eax, ebp
        imul    eax, eax
        add     edx, eax
        inc     bx
        cmp     bx, 3
        jb      .c
        mov     eax, edx
        pop     ebp
        pop     edx
        pop     bx
        ret

;  file_colors : BMP with 16 colors or less -> use its colors as they
;  are. Only the darkest one is moved to number 0 (screen border).
file_colors:
        mov     cx, [ctabsz]
        shr     cx, 2
        mov     [ownnp], cx
        mov     si, ctab
        mov     di, ownpal
.c:     mov     al, [si+2]              ; list is B,G,R,0
        mov     [di], al
        mov     al, [si+1]
        mov     [di+1], al
        mov     al, [si]
        mov     [di+2], al
        add     si, 4
        add     di, 3
        loop    .c
        ; find darkest: 3R + 6G + B
        mov     dword [bestd], 0FFFFFFFFh
        xor     bx, bx
        xor     cx, cx
        mov     si, ownpal
.d:     movzx   eax, byte [si]
        imul    eax, 3
        movzx   edx, byte [si+1]
        imul    edx, 6
        add     eax, edx
        movzx   edx, byte [si+2]
        add     eax, edx
        cmp     eax, [bestd]
        jae     .dn
        mov     [bestd], eax
        mov     bx, cx
.dn:    add     si, 3
        inc     cx
        cmp     cx, [ownnp]
        jb      .d
        ; swap color bx with color 0
        mov     si, bx
        shl     si, 1
        add     si, bx
        add     si, ownpal
        mov     ax, [ownpal]
        xchg    ax, [si]
        mov     [ownpal], ax
        mov     al, [ownpal+2]
        xchg    al, [si+2]
        mov     [ownpal+2], al
        ret

; al = channel [bestc] of the dot whose number is stored at [si]
member_val:
        push    bx
        push    si
        mov     si, [si]
        mov     bx, si
        shl     si, 1
        add     si, bx
        add     si, [bestc]
        mov     al, [img+si]
        pop     si
        pop     bx
        ret

; min / max of R,G,B over box [bb]
box_minmax:
        mov     dword [mn], 0FFFFFFFFh
        mov     dword [mx], 0
        mov     si, [bb]
        shl     si, 1
        mov     cx, [bcnt+si]
        mov     si, [bstart+si]
        shl     si, 1
        add     si, idx
.m:     push    si
        mov     si, [si]
        mov     ax, si
        shl     si, 1
        add     si, ax
        add     si, img
        xor     bx, bx
.c:     mov     al, [si+bx]
        cmp     al, [mn+bx]
        jae     .c1
        mov     [mn+bx], al
.c1:    cmp     al, [mx+bx]
        jbe     .c2
        mov     [mx+bx], al
.c2:    inc     bx
        cmp     bx, 3
        jb      .c
        pop     si
        add     si, 2
        loop    .m
        ret

; =====================================================================
;  show_tone : Tone 0 Color -> show. 1 Gray / 2 Green -> mono_map
;  (16 steps of brightness), then the VGA colors and the half blocks
; =====================================================================
show_tone:
        cmp     byte [tone], 0
        jne     .m
        jmp     show
.m:     call    mono_map
        call    set_dac
        jmp     draw

; ---------------------------------------------------------------------
;  mono_map : brightness Y = (77 R + 150 G + 29 B) / 256 of every dot.
;   palmode 1 (Standard): the steps are 0, 17, 34 .. 255
;   palmode 0 (Matched) : step 0 = black, steps 1-15 = the average Y of
;                         15 parts with the same number of dots each
;  -> lev[16], monopal (gray, or green like the TKx86 display),
;     imap = the nearest step. idx is used for the Y bytes.
; ---------------------------------------------------------------------
mono_map:
        call    mono_levels
        jmp     mono_mapimg

mono_y:                                 ; idx[p] = Y of img dot p (bytes), hist = how many of each Y
        mov     di, hist
        mov     cx, 256
        xor     ax, ax
        rep     stosw
        mov     si, img
        xor     bx, bx
.y:     movzx   eax, byte [si]
        imul    eax, 77
        movzx   edx, byte [si+1]
        imul    edx, 150
        add     eax, edx
        movzx   edx, byte [si+2]
        imul    edx, 29
        add     eax, edx
        shr     eax, 8
        mov     [idx+bx], al
        movzx   di, al
        shl     di, 1
        inc     word [hist+di]
        add     si, 3
        inc     bx
        cmp     bx, [npts]
        jb      .y
        ret

mono_levels:                            ; lev[16], monopal, curpalp / curnp from img
        call    mono_y
        cmp     byte [palmode], 0
        jne     .std
        ; ---- Matched: 15 parts of the dots, darkest first ----
        mov     di, gsum
        mov     cx, (16*4 + 16*2) / 2   ; gsum (16 dwords) + gcnt (16 words), side by side
        xor     ax, ax
        rep     stosw
        xor     cx, cx                  ; CX = Y value 0-255
        xor     bx, bx                  ; BX = dots before this value
.h:     mov     si, cx
        shl     si, 1
        mov     ax, [hist+si]
        test    ax, ax
        jz      .hn
        push    ax
        mov     dx, ax                  ; part = (before + count/2) * 15 / dots
        shr     dx, 1
        add     dx, bx
        movzx   eax, dx
        imul    eax, 15
        xor     edx, edx
        movzx   edi, word [npts]
        div     edi
        cmp     eax, 14
        jbe     .g
        mov     eax, 14
.g:     mov     di, ax
        pop     ax                      ; the count
        add     bx, ax
        push    bx
        mov     bx, di
        shl     bx, 1
        add     [gcnt+bx], ax
        movzx   eax, ax
        movzx   edx, cx
        imul    eax, edx
        shl     bx, 1
        add     [gsum+bx], eax
        pop     bx
.hn:    inc     cx
        cmp     cx, 256
        jb      .h
        mov     byte [lev], 0           ; step 0 = black
        xor     bx, bx
.l:     mov     si, bx
        shl     si, 1
        movzx   ecx, word [gcnt+si]
        mov     al, [lev+bx]            ; an empty part: the step before
        test    ecx, ecx
        jz      .ls
        shl     si, 1
        mov     eax, [gsum+si]
        xor     edx, edx
        div     ecx
.ls:    mov     [lev+bx+1], al
        inc     bx
        cmp     bx, 15
        jb      .l
        jmp     .pal
.std:   xor     bx, bx                  ; ---- Standard: 16 even steps ----
        xor     al, al
.s:     mov     [lev+bx], al
        add     al, 17
        inc     bx
        cmp     bx, 16
        jb      .s
.pal:   mov     di, monopal             ; gray (L,L,L) or green (L/3,L,L/3)
        xor     bx, bx
.p:     mov     al, [lev+bx]
        mov     [di+1], al
        cmp     byte [tone], 2
        jne     .gy
        xor     ah, ah
        mov     dl, 3
        div     dl
.gy:    mov     [di], al
        mov     [di+2], al
        add     di, 3
        inc     bx
        cmp     bx, 16
        jb      .p
        mov     word [curpalp], monopal
        mov     word [curnp], 16
        ret

mono_mapimg:                            ; imap = the nearest step (lev) for every img dot
        call    mono_y
        xor     bx, bx
.m:     mov     al, [idx+bx]
        mov     dl, 0FFh
        xor     dh, dh
        xor     si, si
.k:     mov     ah, al
        sub     ah, [lev+si]
        jae     .pos
        neg     ah
.pos:   cmp     ah, dl
        jae     .kn
        mov     dl, ah
        mov     cx, si
        mov     dh, cl
.kn:    inc     si
        cmp     si, 16
        jb      .k
        mov     [imap+bx], dh
        inc     bx
        cmp     bx, [npts]
        jb      .m
        ret

; =====================================================================
;  show : pick palette, map every dot to the nearest color, set the
;  VGA color registers, draw half blocks
; =====================================================================
show:
        cmp     byte [palmode], 0
        jne     .vga
        mov     si, ownpal
        mov     ax, [ownnp]
        jmp     .go
.vga:   mov     si, vgapal
        mov     ax, 16
.go:    mov     [curpalp], si
        mov     [curnp], ax
        call    map_colors
        call    set_dac
        call    draw
        ret

; imap[p] = nearest color (squared RGB distance)
map_colors:
        xor     bx, bx                  ; p
        mov     si, img
.p:     mov     dword [bestd], 0FFFFFFFFh
        mov     di, [curpalp]
        xor     cx, cx                  ; k
.k:     xor     edx, edx
        push    bx
        xor     bx, bx
.cc:    movzx   eax, byte [si+bx]
        movzx   ebp, byte [di+bx]
        sub     eax, ebp
        imul    eax, eax
        add     edx, eax
        inc     bx
        cmp     bx, 3
        jb      .cc
        pop     bx
        cmp     edx, [bestd]
        jae     .kn
        mov     [bestd], edx
        mov     [imap+bx], cl
.kn:    add     di, 3
        inc     cx
        cmp     cx, [curnp]
        jb      .k
        add     si, 3
        inc     bx
        cmp     bx, [npts]
        jb      .p
        ret

; DAC 0..15 <- current palette (8 bit -> 6 bit), unused = black
set_dac:                                ; the 16 colors -> DAC 0-15 (BIOS 1012h)
        mov     di, dactab
        mov     si, [curpalp]
        xor     cx, cx
.d:     cmp     cx, [curnp]
        jb      .use
        mov     word [di], 0
        mov     byte [di+2], 0
        jmp     .nx
.use:   mov     al, [si]
        shr     al, 2
        mov     [di], al
        mov     al, [si+1]
        shr     al, 2
        mov     [di+1], al
        mov     al, [si+2]
        shr     al, 2
        mov     [di+2], al
        add     si, 3
.nx:    add     di, 3
        inc     cx
        cmp     cx, 16
        jb      .d
        mov     ax, 1012h               ; ver.1a: DAC 0-15 through the BIOS again (as v3).
        xor     bx, bx                  ; The stack is in 6000h now, so the BIOS cannot
        mov     cx, 16                  ; hurt the work area (the ver.1 reason for ports).
        mov     dx, dactab
        int     10h
        ret

; clear screen, draw half blocks centered
draw:
        push    es
        mov     ax, 0B800h
        mov     es, ax
        xor     di, di
        mov     cx, 2000
        mov     ax, 0020h               ; space on black
        rep     stosw
        pop     es
draw_nc:                                ; the same without clearing (the next frame)
        push    es
        mov     ax, 0B800h
        mov     es, ax

        mov     ax, 80
        sub     ax, [tw]
        shr     ax, 1
        mov     [ox], ax
        mov     ax, [th]
        inc     ax
        shr     ax, 1                   ; text rows used
        mov     bx, 25
        sub     bx, ax
        shr     bx, 1
        mov     [oy], bx

        mov     word [py], 0
.row:   mov     word [px], 0
        ; screen address of (ox, oy + py/2)
        mov     ax, [py]
        shr     ax, 1
        add     ax, [oy]
        mov     bx, 80
        mul     bx
        add     ax, [ox]
        shl     ax, 1
        mov     di, ax
        ; si = py * tw  (top dot), bx = next row offset
        mov     ax, [py]
        mul     word [tw]
        mov     si, ax
.col:   mov     al, [imap+si]           ; top dot  -> character color
        xor     ah, ah                  ; bottom   -> background color
        mov     dx, [py]
        inc     dx
        cmp     dx, [th]
        jae     .nobot
        mov     bx, si
        add     bx, [tw]
        mov     ah, [imap+bx]
.nobot: shl     ah, 4
        or      ah, al
        mov     al, 0DFh                ; upper half block
        stosw
        inc     si
        inc     word [px]
        mov     ax, [px]
        cmp     ax, [tw]
        jb      .col
        add     word [py], 2
        mov     ax, [py]
        cmp     ax, [th]
        jb      .row
        pop     es
        ret

; text mode, 16 background colors, palette regs 0..15 -> DAC 0..15
video_setup:
        mov     ax, 0003h
        int     10h
        mov     ah, 01h                 ; hide cursor
        mov     cx, 2000h
        int     10h
        mov     ax, 1003h               ; ver.1a: blink off = 16 backgrounds (BIOS, as v3)
        xor     bx, bx
        int     10h
        mov     ax, 1002h               ; attribute palette identity (BIOS, as v3)
        mov     dx, actab
        int     10h
        ret


%include "jpeg.inc"

actab   db  0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15, 0

; standard VGA 16 colors, R,G,B (8 bit)
vgapal  db  0,0,0,       0,0,170,     0,170,0,     0,170,170
        db  170,0,0,     170,0,170,   170,85,0,    170,170,170
        db  85,85,85,    85,85,255,   85,255,85,   85,255,255
        db  255,85,85,   255,85,255,  255,255,85,  255,255,255


        section .bss
perr    resb 1
fpos    resd 1
hdr     resb 54
imgw    resw 1
imgh    resw 1
topdown resb 1
rowbytes resw 1
boxw    resw 1
boxh    resw 1
tw      resw 1
th      resw 1
npts    resw 1
cur_ty  resw 1
filepal resb 1
ftype   resb 1
; --- JPEG ---
jmode   resb 1
jerr    resb 1
errsp   resw 1
tmpb    resb 1
jw      resw 1
jh      resw 1
nf      resb 1
hmax    resb 1
vmax    resb 1
cid     resb 4
ch_     resb 4
cv      resb 4
ctq     resb 4
sdc     resb 4
sac     resb 4
qdc     resw 4
dri     resw 1
rstcnt  resw 1
seglen  resw 1
hcnt    resb 16
mhit    resb 1
bitcnt  resb 1
bitbyte resb 1
pred    resw 3
kk      resw 1
jcomp   resw 1
hs      resb 1
vs      resb 1
bv      resw 1
bh_     resw 1
bval    resb 1
mcux    resw 1
mcuy    resw 1
mcx     resw 1
mcy     resw 1
jr      resw 1
prog    resb 1
ss_     resb 1
al_     resb 1
ty_     resd 1
htab    resb 4*HTSZ
bpp     resb 1
ctabsz  resw 1
ctab    resb 1024
rot     resb 1
ew      resw 1
eh      resw 1
gw      resw 1
gh      resw 1
ycur    resw 1
tcand   resw 1
dotmode resb 1
smode   resb 1                  ; 1 = middle pixel (Sharp, or made larger)
rowi    resw 1
txv     resw 1
palmode resb 1                  ; 0 Matched, 1 Standard
tone    resb 1                  ; 0 Color, 1 Gray, 2 Green
lev     resb 16
monopal resb 16*3
gsum    resd 16
gcnt    resw 16
curpalp resw 1
curnp   resw 1
bestd   resd 1
ox      resw 1
oy      resw 1
px      resw 1
py      resw 1
nbox    resw 1
bb      resw 1
bestb   resw 1
bestc   resw 1
bestr   resb 1
bestmax resb 1
tval    resb 1
pstart  resw 1
tcnt    resw 1
mn      resb 4
mx      resb 4
ownnp   resw 1
ownpal  resb 16*3
dactab  resb 16*3
bstart  resw 16
bcnt    resw 16
colfrom resw 81
acc     resd 80*4                       ; the shrink sums: only while reading (read_pixels)
; ver.1b: these share the place of acc (they are used only after reading):
hist    equ     acc                     ; 256 words (median_cut, mono_y)
kpal    equ     acc + 512               ; 16 x 3 (pal_fix)
pf_n    equ     acc + 560
pf_i    equ     acc + 562
pf_k    equ     acc + 564
pf_bsi  equ     acc + 566
pf_min  equ     acc + 568
pf_best equ     acc + 572
img     resb MAXPTS*3
imap    resb MAXPTS
idx     resw MAXPTS
rowbuf  resb RBSZ
        section .text
