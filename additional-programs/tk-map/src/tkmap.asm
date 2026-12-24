;  ============================================================
;  TK-Map ver.1  -  TKx86 External program (P)
;
;  A world map in text mode. Put city maps into other drawers and
;  you can go on zooming into those cities.
;
;  Build: nasm -f bin -i src/ src/tkmap.asm -o bin/tkx86p.bin
;
;  Memory (386, real mode):
;    5000 program (roads, railways and city names of the world come with it)
;    2000 world data (drawer)      3000 city data (drawer)
;    4000 dots 160x96 / 4000:4000 flags for filling
;    6000 the map data that came with the program    7000 table of features
;  Screen: 80x25, 8-dot characters, 512-character mode:
;    set 0 = letters, set 1 = 256 patterns of 2x4 dots. So 160 x 96 dots.
;  ============================================================
        cpu     386
        org     0

SEG_W   equ     2000h
SEG_C   equ     3000h
SEG_D   equ     4000h
SEG_B   equ     6000h
SEG_F   equ     7000h
FLG     equ     4000h
WX      equ     40960           ; the world is 40960 x 40960 units (Mercator)
CDX     equ     81              ; the dot at the centre
CDY     equ     50
MAXC    equ     64              ; city maps
; header of a map (at 256 in a drawer)
H_KIND  equ     6
H_NLAY  equ     7
H_NAME  equ     8
H_GRID  equ     24
H_SH    equ     26
H_LEV   equ     27
H_ZB    equ     28
H_EXT   equ     30
H_START equ     34
H_WXY   equ     38
H_LON   equ     42
H_LAT   equ     46
H_KLON  equ     50
H_KLAT  equ     54
H_WIDTH equ     58
H_LABS  equ     62
H_NLAB  equ     64
H_CAPP  equ     66
H_CAPN  equ     74
H_TAB   equ     82
HB      equ     256
; dots
DW_     equ     1               ; water
DR_     equ     2               ; road
DM_     equ     4               ; small street
DT_     equ     8               ; railway
DS_     equ     16              ; subway
DB_     equ     32              ; border
DV_     equ     64              ; river, lake
; colors: map (set 1; 8 = the bar)     letters (set 0)
C_BLUE  equ     1               ; sea                   (dim orange)
C_GREEN equ     2               ; subway                a city with a map
C_BROWN equ     3               ; small street          (river names)
C_RED   equ     4               ; railway               (orange)
C_GRAY  equ     5               ; border                station
C_YEL   equ     6               ; main road             (bright orange) street
C_WHITE equ     7               ; river, lake           city, sight
L_DIM   equ     1
L_RIV   equ     3
L_ORG   equ     4
L_HOT   equ     6
BAR     equ     80h             ; background of the bar
SEA     equ     90h             ; background of what stands on the sea
RIV     equ     0F0h            ; ... on a river
CH_BIG  equ     1               ; own characters in set 0
CH_STN  equ     2
CH_DOT  equ     3
CH_CRS  equ     4

start:  cld
        push    cs                      ; the map data goes to 6000, its place becomes the variables
        pop     ds
        mov     ax, SEG_B
        mov     es, ax
        mov     si, body
        xor     di, di
        mov     cx, (body_end - body + 1) / 2
        rep     movsw
        push    cs
        pop     es
        mov     di, bss_start
        mov     cx, bss_end - bss_start
        xor     al, al
        rep     stosb
        mov     byte [map], 0FFh
        call    find_hdd
        jnc     .hd
        mov     word [err], s_nohdd
        jmp     .scr
.hd:    call    scan
        cmp     byte [wdrw], 0FFh
        jne     .wd
        mov     word [err], s_nowld
        jmp     .scr
.wd:    mov     al, [wdrw]
        mov     bx, SEG_W
        call    load_drawer
        jnc     .scr
        mov     word [err], s_rderr
.scr:   call    nesting
        call    dac_save
        call    vid_init
        cmp     word [err], 0
        jne     fatal
        call    open_world
        mov     byte [level], 0
        call    set_shift
        call    clampc
        mov     al, [ncity]             ; the source of the city maps, until a key or 5 seconds
        mov     [credit], al
        call    stamp
main:   call    render
wait_:  mov     ah, 1
        int     16h
        jnz     .key
        push    ds                      ; Shift alone: when it goes down
        mov     ax, 40h
        mov     ds, ax
        mov     al, [17h]
        mov     dx, [6Ch]
        pop     ds
        and     al, 3
        mov     ah, [shold]
        mov     [shold], al
        jz      .id
        or      ah, ah
        jnz     .id
        mov     byte [credit], 0
        call    zoom_out
        jmp     main
.id:    cmp     byte [credit], 0
        je      wait_
        sub     dx, [tick0]
        cmp     dx, 91
        jb      wait_
        mov     byte [credit], 0
        jmp     main
.key:   mov     byte [credit], 0        ; the first key works at once
.more:  xor     ah, ah
        int     16h
        cmp     al, 1Bh
        je      quit
        cmp     ax, 2308h               ; Ctrl+H: the source again
        jne     .k1
        mov     byte [credit], 1
        call    stamp
        jmp     main
.k1:    cmp     al, ' '
        jne     .k2
        call    zoom_in
.drain: mov     ah, 1
        int     16h
        jz      main
        cmp     al, ' '
        jne     main
        xor     ah, ah
        int     16h
        jmp     .drain
.k2:    call    move                    ; arrows: take all that wait, then draw once
        mov     ah, 1
        int     16h
        jz      main
        cmp     ah, 48h
        jb      main
        cmp     ah, 50h
        ja      main
        jmp     .more

stamp:  push    ds
        mov     ax, 40h
        mov     ds, ax
        mov     ax, [6Ch]
        pop     ds
        mov     [tick0], ax
        ret

quit:   mov     ax, 0003h
        int     10h
        call    dac_restore
        int     20h

fatal:  mov     si, [err]
        mov     bh, C_WHITE
        call    clear_buf
        mov     di, (11*80+8)*2
        call    puts
        mov     si, s_esc
        mov     di, (13*80+8)*2
        call    puts
        call    show
.w:     xor     ah, ah
        int     16h
        cmp     al, 1Bh
        jne     .w
        jmp     quit

; ------------------------------------------------------------ moving
move:   mov     cl, [shift_]
        mov     edx, 8
        shl     edx, cl
        cmp     ah, 48h
        jne     .1
        sub     [cy], edx
.1:     cmp     ah, 50h
        jne     .2
        add     [cy], edx
.2:     cmp     ah, 4Bh
        jne     .3
        sub     [cx_], edx
.3:     cmp     ah, 4Dh
        jne     .4
        add     [cx_], edx
.4:     ; fall into clampc
clampc: mov     bx, cx_                 ; the mark stays on the map
        movzx   eax, word [hdr+H_EXT]
        call    .cl
        mov     bx, cy
        movzx   eax, word [hdr+H_EXT+2]
.cl:    dec     eax
        cmp     dword [bx], 0
        jge     .d
        mov     dword [bx], 0
.d:     cmp     [bx], eax
        jle     .r
        mov     [bx], eax
.r:     ret

zoom_in:
        mov     al, [level]
        cmp     al, [hdr+H_LEV]
        jae     .deep
        cmp     al, 2
        ja      .in
        movzx   si, byte [cand]
        cmp     si, 0FFh
        je      .in
        cmp     word [cdist], 12
        ja      .in
        shl     si, 6
        add     si, cities
        call    mark_pos
        mov     [cx_], eax
        mov     [cy], ebx
.in:    inc     byte [level]
        dec     byte [shift_]
        jmp     clampc
.deep:  mov     al, [cand]              ; a city with a map near the centre?
        cmp     al, 0FFh
        je      .r
        cmp     byte [depth], 6
        jae     .r
        push    ax                      ; remember where we were
        movzx   bx, byte [depth]
        imul    bx, 12
        add     bx, stack_
        mov     al, [map]
        mov     [bx], al
        mov     al, [level]
        mov     [bx+1], al
        mov     eax, [cx_]
        mov     [bx+4], eax
        mov     eax, [cy]
        mov     [bx+8], eax
        inc     byte [depth]
        pop     ax
        call    open_city
        jnc     .ok
        call    pop_map
        ret
.ok:    mov     byte [level], 0
        movzx   eax, word [hdr+H_START]
        mov     [cx_], eax
        movzx   eax, word [hdr+H_START+2]
        mov     [cy], eax
        call    set_shift
        jmp     clampc
.r:     ret

zoom_out:
        cmp     byte [level], 0
        je      pop_map
        dec     byte [level]
        inc     byte [shift_]
        jmp     clampc
pop_map:
        cmp     byte [depth], 0
        je      .r
        dec     byte [depth]
        movzx   bx, byte [depth]
        imul    bx, 12
        add     bx, stack_
        push    bx
        mov     al, [bx]
        cmp     al, 0FFh
        je      .w
        call    open_city
        jmp     .c
.w:     call    open_world
.c:     pop     bx
        mov     al, [bx+1]
        mov     [level], al
        mov     eax, [bx+4]
        mov     [cx_], eax
        mov     eax, [bx+8]
        mov     [cy], eax
        call    set_shift
        jmp     clampc
.r:     ret

set_shift:
        mov     al, [hdr+H_SH]
        sub     al, [level]
        mov     [shift_], al
        ret

; ------------------------------------------------------------ maps
; look at all the drawers: the world data and the city maps
scan:   mov     byte [wdrw], 0FFh
        xor     bp, bp                  ; drawer
.d:     mov     ax, bp
        call    hd_dlba
        push    ax
        add     ax, 255
        call    hd_read
        pop     ax
        jc      .n
        cmp     byte [secbuf+12], 1     ; P
        jne     .n
        call    hd_read
        jc      .n
        mov     si, secbuf+HB
        mov     di, magic
        mov     cx, 3
        repe    cmpsw
        jne     .n
        mov     si, secbuf+HB
        cmp     byte [si+H_KIND], 0
        jne     .c
        cmp     byte [wdrw], 0FFh
        jne     .n
        mov     ax, bp
        mov     [wdrw], al
        jmp     .n
.c:     cmp     byte [si+H_KIND], 1
        jne     .n
        cmp     byte [ncity], MAXC
        jae     .n
        movzx   di, byte [ncity]
        inc     byte [ncity]
        shl     di, 6
        add     di, cities
        mov     ax, bp
        mov     [di], al                ; +0 drawer  +1 parent  +2 world x,y
        mov     byte [di+1], 0FFh
        mov     eax, [si+H_WXY]
        mov     [di+2], eax
        mov     eax, [si+H_WIDTH]
        mov     [di+6], eax
        mov     eax, [si+H_LON]         ; +10 west  +14 north  +18 east  +22 south
        mov     [di+10], eax
        mov     eax, [si+H_LAT]
        mov     [di+14], eax
        movzx   eax, word [si+H_EXT]
        imul    dword [si+H_KLON]
        shrd    eax, edx, 16
        add     eax, [di+10]
        mov     [di+18], eax
        movzx   eax, word [si+H_EXT+2]
        imul    dword [si+H_KLAT]
        shrd    eax, edx, 16
        neg     eax
        add     eax, [di+14]
        mov     [di+22], eax
        movzx   eax, word [si+H_START]  ; +26 lon  +30 lat of its mark
        imul    dword [si+H_KLON]
        shrd    eax, edx, 16
        add     eax, [di+10]
        mov     [di+26], eax
        movzx   eax, word [si+H_START+2]
        imul    dword [si+H_KLAT]
        shrd    eax, edx, 16
        neg     eax
        add     eax, [di+14]
        mov     [di+30], eax
        push    di
        add     di, 36                  ; +36 name
        add     si, H_NAME
        mov     cx, 8
        rep     movsw
        pop     di
.n:     inc     bp
        cmp     bp, 100
        jb      .d
        ret

; a map inside a wider map belongs to it (the narrowest one that holds it)
nesting:
        xor     cx, cx
.i:     cmp     cl, [ncity]
        jae     .r
        mov     si, cx
        shl     si, 6
        add     si, cities
        mov     ebx, 7FFFFFFFh
        xor     dx, dx
.j:     cmp     dl, [ncity]
        jae     .in
        cmp     dl, cl
        je      .jn
        mov     di, dx
        shl     di, 6
        add     di, cities
        mov     eax, [di+6]
        cmp     eax, [si+6]
        jle     .jn
        cmp     eax, ebx
        jge     .jn
        mov     eax, [si+26]
        cmp     eax, [di+10]
        jl      .jn
        cmp     eax, [di+18]
        jg      .jn
        mov     eax, [si+30]
        cmp     eax, [di+14]
        jg      .jn
        cmp     eax, [di+22]
        jl      .jn
        mov     ebx, [di+6]
        mov     [si+1], dl
.jn:    inc     dx
        jmp     .j
.in:    inc     cx
        jmp     .i
.r:     ret

; AL = drawer -> BX:0000 (its data, by the size in the label). CF = 1: failed
load_drawer:
        mov     [ld_seg], bx
        xor     ah, ah
        call    hd_dlba
        mov     bp, ax
        add     ax, 255
        call    hd_read
        jc      .r
        mov     eax, [secbuf+13]
        cmp     eax, 65024
        ja      .bad
        add     ax, 511
        shr     ax, 9
        mov     dx, ax
        xor     di, di
.l:     or      dx, dx
        jz      .ok
        mov     ax, bp
        call    hd_read
        jc      .r
        push    es
        mov     es, [ld_seg]
        mov     si, secbuf
        mov     cx, 128
        rep     movsd
        pop     es
        inc     bp
        dec     dx
        jmp     .l
.ok:    clc
        ret
.bad:   stc
.r:     ret

open_world:
        mov     byte [map], 0FFh
        mov     ax, SEG_W
        call    get_hdr
        mov     word [nfeat], 0
        mov     byte [nlay], 0
        mov     bx, HB
        mov     ax, SEG_W
        call    add_layers
        xor     bx, bx
        mov     ax, SEG_B
        call    add_layers
        mov     word [labseg], SEG_B
        push    ds
        mov     ax, SEG_B
        mov     ds, ax
        mov     ax, [H_LABS]
        mov     cx, [H_NLAB]
        pop     ds
        mov     [labptr], ax
        mov     [labcnt], cx
        movzx   eax, word [hdr+H_START]
        mov     [cx_], eax
        movzx   eax, word [hdr+H_START+2]
        mov     [cy], eax
        call    set_shift
        jmp     clampc

; AL = city (index)
open_city:
        push    ax
        movzx   si, al
        shl     si, 6
        mov     al, [cities+si]
        mov     bx, SEG_C
        call    load_drawer
        pop     ax
        jc      .r
        mov     [map], al
        mov     ax, SEG_C
        call    get_hdr
        mov     word [nfeat], 0
        mov     byte [nlay], 0
        mov     bx, HB
        mov     ax, SEG_C
        call    add_layers
        mov     word [labseg], SEG_C
        mov     ax, [hdr+H_LABS]
        mov     [labptr], ax
        mov     ax, [hdr+H_NLAB]
        mov     [labcnt], ax
        clc
.r:     ret

get_hdr:                                ; AX = segment: header (at 256) -> hdr
        push    ds
        mov     ds, ax
        mov     si, HB
        mov     di, hdr
        mov     cx, H_TAB/2
        rep     movsw
        pop     ds
        ret

; AX = segment, BX = its header: add its layers, and the box of every feature
add_layers:
        cli
        call    .go
        sti
        ret
.go:    mov     fs, ax
        mov     [al_seg], ax
        mov     ax, [fs:bx+H_GRID]
        mov     [al_grid], ax
        movzx   cx, byte [fs:bx+H_NLAY]
        lea     bp, [bx+H_TAB]
.l:     or      cx, cx
        jz      .r
        push    cx
        movzx   di, byte [nlay]
        inc     byte [nlay]
        shl     di, 4
        add     di, layers
        mov     ax, [fs:bp]             ; +0 type  +1 first level
        mov     [di], ax
        mov     ax, [al_seg]
        mov     [di+2], ax
        mov     ax, [nfeat]
        mov     [di+4], ax
        mov     cx, [fs:bp+4]
        mov     [di+6], cx
        mov     ax, [al_grid]
        mov     [di+8], ax
        mov     si, [fs:bp+2]
        push    bp
        mov     ax, SEG_F
        mov     es, ax
        mov     di, [nfeat]
        imul    di, 10                  ; one entry: x0 x1 y0 y1, place of the data
.f:     or      cx, cx
        jz      .fe
        cmp     word [nfeat], 6550      ; the table is full (65,500 bytes): leave out the rest
        jae     .full
        push    cx
        mov     [es:di+8], si
        call    first_pt
        mov     [bx0], ax
        mov     [bx1], ax
        mov     [by0], bx
        mov     [by1], bx
.p:     dec     word [np]
        jz      .pe
        call    next_pt
        cmp     ax, [bx0]
        jge     .1
        mov     [bx0], ax
.1:     cmp     ax, [bx1]
        jle     .2
        mov     [bx1], ax
.2:     cmp     bx, [by0]
        jge     .3
        mov     [by0], bx
.3:     cmp     bx, [by1]
        jle     .p
        mov     [by1], bx
        jmp     .p
.pe:    push    si
        mov     si, bx0
        mov     cx, 4
.m:     lodsw
        mul     word [al_grid]
        stosw
        loop    .m
        add     di, 2
        pop     si
        pop     cx
        inc     word [nfeat]
        dec     cx
        jmp     .f
.full:  mov     [al_left], cx
.fe:    push    ds
        pop     es
        pop     bp
        movzx   di, byte [nlay]         ; how many features of this layer are really in the table
        dec     di
        shl     di, 4
        mov     ax, [al_left]
        sub     [layers+di+6], ax
        mov     word [al_left], 0
        add     bp, 6
        pop     cx
        dec     cx
        jmp     .l
.r:     ret

; FS:SI = feature -> AX,BX = first point (in grid units), [np] = points
first_pt:
        mov     ax, [fs:si]
        mov     bx, [fs:si+2]
        mov     cx, [fs:si+4]
        add     si, 6
        mov     [np], cx
        ret
; next point: 1 byte (dx+8, dy+8), or 0 + 2 bytes, or 0Fh + 2 words
next_pt:
        mov     dl, [fs:si]
        inc     si
        or      dl, dl
        jz      .b
        cmp     dl, 0Fh
        je      .w
        mov     dh, dl
        shr     dl, 4
        and     dh, 0Fh
        movzx   cx, dl
        add     ax, cx
        sub     ax, 8
        movzx   cx, dh
        add     bx, cx
        sub     bx, 8
        ret
.b:     movsx   cx, byte [fs:si]
        add     ax, cx
        movsx   cx, byte [fs:si+1]
        add     bx, cx
        add     si, 2
        ret
.w:     add     ax, [fs:si]
        add     bx, [fs:si+2]
        add     si, 4
        ret

; ------------------------------------------------------------ drawing
; Some BIOSes do not keep FS, GS (or the upper halves of the registers) in their
; timer / keyboard interrupts. So no interrupts while we use them.
render: cli
        call    render_
        sti
        ret
render_:
        mov     ax, SEG_D
        mov     gs, ax
        push    es
        mov     es, ax
        xor     di, di
        xor     eax, eax
        mov     cx, 160*96/4
        rep     stosd
        pop     es
        mov     cl, [shift_]            ; the part of the map we see, in units
        mov     eax, [cx_]
        mov     ebx, CDX
        mov     edx, 160
        movzx   esi, word [hdr+H_EXT]
        call    .view
        mov     [vl], eax
        mov     [vr], edx
        mov     [crx], bx
        mov     eax, [cy]
        mov     ebx, CDY
        mov     edx, 96
        movzx   esi, word [hdr+H_EXT+2]
        call    .view
        mov     [vt], eax
        mov     [vb], edx
        mov     [cry], bx
        jmp     .vd
; EAX = place of the mark, EBX = its dot, EDX = dots of the screen, ESI = size of the map
; -> EAX, EDX = first and last unit we see, EBX = the dot of the mark
.view:  push    eax
        shl     ebx, cl
        shl     edx, cl
        sub     eax, ebx
        sub     esi, edx                ; ESI = the last place for the left side
        jge     .v1
        mov     eax, esi                ; the map is smaller than the screen: in the middle
        sar     eax, 1
        jmp     .v3
.v1:    or      eax, eax
        jns     .v2
        xor     eax, eax
.v2:    cmp     eax, esi
        jle     .v3
        mov     eax, esi
.v3:    add     edx, eax
        pop     ebx
        sub     ebx, eax
        sar     ebx, cl
        ret
.vd:
        mov     byte [ft_dot], DW_
        mov     al, 0                   ; land: everything else is sea
        mov     bl, 0
        call    fill_type
        mov     al, 3                   ; the sea of a city map
        mov     bl, 1
        call    fill_type
        mov     byte [ft_dot], DV_      ; rivers and lakes
        mov     al, 1
        mov     bl, 1
        call    fill_type
        mov     bp, layers
        movzx   cx, byte [nlay]
.l:     or      cx, cx
        jz      .le
        push    cx
        movzx   bx, byte [bp]
        mov     byte [banks], 0
        cmp     bl, 3
        je      .n
        cmp     bl, 2
        jae     .dr
        cmp     bl, 1
        jne     .n
        cmp     byte [map], 0FFh
        je      .n
        cmp     byte [level], 3
        jae     .n
        inc     byte [banks]
.dr:    mov     al, [bx+dotof]
        mov     [ink], al
        mov     al, [bp+1]
        cmp     al, [level]
        ja      .n
        mov     word [segfn], line
        call    draw_layer
.n:     pop     cx
        add     bp, 16
        dec     cx
        jmp     .l
.le:    call    compose
        call    labels
        call    cross
        call    status
; buf -> screen
show:   push    es
        mov     ax, 0B800h
        mov     es, ax
        mov     si, buf
        xor     di, di
        mov     cx, 1000
        rep     movsd
        pop     es
        ret

; AL = type of layer to fill, BL = parity that becomes water
fill_type:
        mov     [ft_type], al
        mov     [ft_par], bl
        push    es
        push    gs
        pop     es
        mov     di, FLG
        xor     eax, eax
        mov     cx, 161*96/4
        rep     stosd
        pop     es
        mov     byte [ft_any], 0
        mov     word [segfn], edge
        mov     bp, layers
        movzx   cx, byte [nlay]
.l:     or      cx, cx
        jz      .le
        push    cx
        mov     al, [bp]
        cmp     al, [ft_type]
        jne     .n
        mov     al, [bp+1]
        cmp     al, [level]
        ja      .n
        mov     byte [ft_any], 1
        call    draw_layer
.n:     pop     cx
        add     bp, 16
        dec     cx
        jmp     .l
.le:    cmp     byte [ft_any], 0
        je      .r
        mov     si, FLG
        xor     di, di
        mov     dx, 96
        mov     ah, [ft_dot]
.y:     xor     al, al
        mov     cx, 160
.x:     xor     al, [gs:si]
        inc     si
        cmp     al, [ft_par]
        jne     .s
        or      [gs:di], ah
.s:     inc     di
        loop    .x
        inc     si
        dec     dx
        jnz     .y
.r:     ret

; BP = layer: all its features that touch the screen
draw_layer:
        mov     ax, [bp+2]
        mov     fs, ax
        mov     cx, [bp+6]
        mov     di, [bp+4]
        imul    di, 10                  ; one entry: x0 x1 y0 y1, place of the data
        movzx   eax, word [bp+8]
        mov     [grid], eax
.f:     or      cx, cx
        jz      .r
        push    cx
        push    di
        push    es
        mov     ax, SEG_F
        mov     es, ax
        movzx   eax, word [es:di+4]     ; y
        mov     [vfy0], eax
        cmp     eax, [vb]
        jg      .n
        movzx   eax, word [es:di+6]
        mov     [vfy1], eax
        cmp     eax, [vt]
        jl      .n
        mov     si, [es:di+8]
        movzx   eax, word [es:di]
        movzx   edx, word [es:di+2]
        pop     es
        mov     [fx0], eax
        mov     [fx1], edx
        cmp     word [segfn], edge      ; an island smaller than a dot
        jne     .big
        sub     edx, eax
        mov     cl, [shift_]
        shr     edx, cl
        jz      .n2
.big:   cmp     byte [banks], 0         ; (but not every pond)
        je      .all
        mov     eax, [vfy1]
        sub     eax, [vfy0]
        mov     edx, [fx1]
        sub     edx, [fx0]
        cmp     eax, edx
        jge     .hi
        mov     eax, edx
.hi:    mov     cl, [shift_]
        shr     eax, cl
        cmp     eax, 5
        jb      .n2
.all:   mov     dword [xoff], 0
        call    .try
        jmp     .n2
.n:     pop     es
.n2:    pop     di
        pop     cx
        add     di, 10
        dec     cx
        jmp     .f
.r:     ret
.try:   mov     eax, [fx0]
        add     eax, [xoff]
        cmp     eax, [vr]
        jg      .r
        mov     eax, [fx1]
        add     eax, [xoff]
        cmp     eax, [vl]
        jl      .r
        push    si
        call    first_pt
        call    .xf
        mov     [px], ecx
        mov     [py], edx
.p:     dec     word [np]
        jz      .pe
        call    next_pt
        call    .xf
        push    ax
        push    bx
        push    si
        push    ecx
        push    edx
        call    [segfn]                 ; from px,py to ECX,EDX (1/16 dot)
        pop     edx
        pop     ecx
        pop     si
        pop     bx
        pop     ax
        mov     [px], ecx
        mov     [py], edx
        jmp     .p
.pe:    pop     si
        ret
; AX,BX (grid) -> ECX,EDX = place on the screen in 1/16 dot
.xf:    push    eax
        push    ebx
        movzx   eax, ax
        imul    eax, [grid]
        add     eax, [xoff]
        sub     eax, [vl]
        shl     eax, 4
        movzx   ebx, bx
        imul    ebx, [grid]
        sub     ebx, [vt]
        shl     ebx, 4
        mov     cl, [shift_]
        sar     eax, cl
        sar     ebx, cl
        mov     ecx, eax
        mov     edx, ebx
        pop     ebx
        pop     eax
        ret

; one side of an area: turn over the flag where it crosses the middle of each row
edge:   mov     eax, [px]
        mov     ebx, [py]
        cmp     ebx, edx
        je      .r
        jl      .ok
        xchg    eax, ecx
        xchg    ebx, edx
.ok:    mov     [ex0], eax              ; EBX = top y, EDX = bottom y
        mov     [ey0], ebx
        sub     ecx, eax
        mov     [edx_], ecx
        mov     ecx, edx
        sub     ecx, ebx
        mov     [edy], ecx
        lea     eax, [ebx+7]            ; first row with middle >= top
        sar     eax, 4
        jns     .a
        xor     eax, eax
.a:     lea     ecx, [edx+7]            ; first row with middle >= bottom
        sar     ecx, 4
        cmp     ecx, 96
        jle     .b
        mov     ecx, 96
.b:     sub     ecx, eax
        jle     .r
        mov     ebx, eax                ; row
        imul    si, ax, 161
        add     si, FLG
.y:     mov     eax, ebx
        shl     eax, 4
        add     eax, 8
        sub     eax, [ey0]
        imul    dword [edx_]
        idiv    dword [edy]
        add     eax, [ex0]
        add     eax, 7
        sar     eax, 4
        jns     .c
        xor     eax, eax
.c:     cmp     eax, 160
        jge     .n
        mov     di, ax
        add     di, si
        xor     byte [gs:di], 1
.n:     add     si, 161
        inc     ebx
        dec     ecx
        jnz     .y
.r:     ret

; a line of dots
line:   mov     eax, [px]
        mov     ebx, [py]
        sar     eax, 4
        sar     ebx, 4
        sar     ecx, 4
        sar     edx, 4
        cmp     eax, 0                  ; all on one side of the screen?
        jge     .1
        cmp     ecx, 0
        jl      .r
.1:     cmp     eax, 160
        jl      .2
        cmp     ecx, 160
        jge     .r
.2:     cmp     ebx, 0
        jge     .3
        cmp     edx, 0
        jl      .r
.3:     cmp     ebx, 96
        jl      .4
        cmp     edx, 96
        jge     .r
.4:     mov     [lx], ax                ; Bresenham
        mov     [ly], bx
        mov     [tx], cx
        mov     [ty], dx
        mov     word [sx], 1
        mov     word [sy], 1
        sub     cx, ax
        jns     .5
        neg     cx
        neg     word [sx]
.5:     sub     dx, bx
        jns     .6
        neg     dx
        neg     word [sy]
.6:     mov     [ldx], cx
        mov     [ldy], dx
        mov     si, cx
        sub     si, dx                  ; err
.p:     mov     ax, [lx]
        mov     bx, [ly]
        cmp     ax, 160
        jae     .s
        cmp     bx, 96
        jae     .s
        imul    bx, 160
        add     bx, ax
        mov     cl, [ink]
        or      [gs:bx], cl
.s:     cmp     ax, [tx]
        jne     .g
        mov     bx, [ly]
        cmp     bx, [ty]
        je      .r
.g:     mov     di, si
        add     di, di
        mov     ax, [ldy]
        neg     ax
        cmp     di, ax
        jl      .h
        sub     si, [ldy]
        mov     ax, [sx]
        add     [lx], ax
.h:     cmp     di, [ldx]
        jg      .p
        add     si, [ldx]
        mov     ax, [sy]
        add     [ly], ax
        jmp     .p
.r:     ret

; 8 dots -> one character
compose:
        mov     di, buf
        mov     word [crow], 0
.r:     mov     word [ccol], 0
.c:     imul    si, [crow], 640
        mov     ax, [ccol]
        add     ax, ax
        add     si, ax
        mov     ax, [gs:si]             ; nothing here, or all sea: quick
        cmp     ax, [gs:si+160]
        jne     .slow
        cmp     ax, [gs:si+320]
        jne     .slow
        cmp     ax, [gs:si+480]
        jne     .slow
        mov     dl, al
        or      ax, ax
        jz      .q
        cmp     ax, DW_*257
        je      .q0
        cmp     ax, DV_*257
        jne     .slow
.q0:        mov     al, 0FFh
.q:     mov     ah, 8 + C_BLUE
        test    dl, DV_
        jz      .q1
        mov     ah, 8 + C_WHITE
.q1:    imul    bx, [crow], 80
        add     bx, [ccol]
        mov     [cells+bx], dl
        jmp     .put
.slow:  mov     cx, 4
        xor     dx, dx
.j:     push    cx
        mov     cx, 2
.i:     mov     al, [gs:si]
        inc     si
        or      dl, al
        mov     bx, masks
%rep 7
        shr     al, 1
        rcr     byte [bx], 1
        inc     bx
%endrep
        loop    .i
        add     si, 158
        pop     cx
        loop    .j
        imul    bx, [crow], 80          ; what is in this cell (for the names)
        add     bx, [ccol]
        mov     [cells+bx], dl
        mov     al, [masks+3]
        mov     ah, 8 + C_RED
        test    dl, DT_
        jnz     .line
        test    dl, DS_
        jz      .ro
        mov     al, [masks+4]
        mov     ah, 8 + C_GREEN
        test    dl, DR_
        jz      .line
        mov     bx, [crow]              ; over a road: green and yellow by turns
        add     bx, [ccol]
        test    bl, 2
        jz      .line
.ro:    mov     al, [masks+1]
        or      al, [masks+2]
        mov     ah, 8 + C_YEL
        test    dl, DR_
        jnz     .line
        mov     ah, 8 + C_BROWN
        test    dl, DM_
        jnz     .line
        mov     al, [masks+5]
        mov     ah, 8 + C_GRAY
        test    dl, DB_
        jnz     .line
        test    dl, DV_
        jz      .sea
        mov     al, [masks+6]
        mov     ah, 8 + C_WHITE
        mov     bl, [masks]
        call    count
        cmp     cl, 4
        jae     .onsea
        or      al, [masks]
        jmp     .put
.sea:   mov     al, [masks]
        mov     ah, 8 + C_BLUE
        jmp     .put
.line:  test    dl, DW_ | DV_           ; a line over water stands on blue
        jz      .put
        mov     bl, [masks]
        call    count
        cmp     cl, 6
        jae     .onsea
        mov     bl, [masks+6]
        call    count
        cmp     cl, 6
        jb      .put
        or      ah, RIV
        jmp     .put
.onsea: or      ah, SEA
.put:   stosw
        inc     word [ccol]
        cmp     word [ccol], 80
        jb      .c
        inc     word [crow]
        cmp     word [crow], 24
        jb      .r
        mov     cx, 80
        mov     ax, 0720h
        rep     stosw
        ret

count:  xor     cx, cx                  ; CL = dots in BL
.l:     shr     bl, 1
        adc     cx, 0
        or      bl, bl
        jnz     .l
        ret

; ------------------------------------------------------------ names
labels: mov     di, used
        mov     cx, 82*26/4
        xor     eax, eax
        rep     stosd
        mov     byte [cand], 0FFh
        mov     word [cdist], 7FFFh
        xor     cx, cx                  ; first: the cities we have a map of
.m:     cmp     cl, [ncity]
        jae     .me
        mov     si, cx
        shl     si, 6
        add     si, cities
        mov     al, [si+1]
        cmp     al, [map]
        jne     .mn
        push    cx
        call    mark_pos                ; EAX,EBX = place in units
        call    to_cell
        jc      .mx
        mov     ax, [dotx]              ; the one nearest to the centre
        sub     ax, [crx]
        jns     .m1
        neg     ax
.m1:    mov     bx, [doty]
        sub     bx, [cry]
        jns     .m2
        neg     bx
.m2:    cmp     ax, 24
        ja      .m3
        cmp     bx, 14
        ja      .m3
        add     ax, bx
        cmp     ax, [cdist]
        jae     .m3
        mov     [cdist], ax
        pop     cx
        push    cx
        mov     [cand], cl
.m3:    pop     cx
        push    cx
        mov     si, cx
        shl     si, 6
        add     si, cities+36
        xor     cx, cx
        mov     bx, si
.ln:    cmp     byte [bx], 0
        je      .le
        inc     bx
        inc     cx
        cmp     cx, 15
        jb      .ln
.le:    push    ds
        pop     fs
        mov     al, CH_BIG
        mov     ah, C_GREEN
        mov     dl, C_GREEN
        call    put_label
.mx:    pop     cx
.mn:    inc     cx
        jmp     .m
        ; the least distance between two places of one name (units)
.me:    mov     cl, [shift_]
        mov     ax, 100
        shl     ax, cl
        mov     [minx], ax
        mov     ax, 48
        shl     ax, cl
        mov     [miny], ax
        mov     ax, [labseg]
        mov     fs, ax
        mov     si, [labptr]
        mov     cx, [labcnt]
.l:     or      cx, cx
        jz      .r
        push    cx
        mov     eax, [fs:si]
        mov     [ltype], eax            ; type, level, places, length
        add     si, 4
        mov     [lanch], si
        movzx   bx, byte [lplaces]
        shl     bx, 2
        add     si, bx
        mov     [ltext], si
        movzx   bx, byte [llen]
        add     si, bx
        push    si
        mov     al, [llev]
        cmp     al, [level]
        ja      .n
        cmp     byte [ltype], 16
        jb      .old
        call    one_sight
        jmp     .n
.old:   cmp     byte [ltype], 2
        jae     .str
        call    one_point
        jmp     .n
.str:        call    one_street
.n:     pop     si
        pop     cx
        dec     cx
        jmp     .l
.r:     ret

; a sight: its sign (2 characters) and its name
one_sight:
        mov     si, [lanch]
        movzx   eax, word [fs:si]
        movzx   ebx, word [fs:si+2]
        call    to_cell
        jc      .r
        mov     ax, [dotx]              ; the sign is centred on its place
        dec     ax
        jns     .3
        xor     ax, ax
.3:     shr     ax, 1
        mov     [col], ax
        movzx   cx, byte [llen]
        add     cx, 2
        call    is_free
        jc      .r
        imul    bx, [row], 82
        add     bx, [col]
        add     bx, 83
.u:     mov     byte [used+bx], 1
        inc     bx
        loop    .u
        imul    di, [row], 80
        add     di, [col]
        add     di, di
        add     di, buf
        mov     al, [ltype]
        sub     al, 16
        add     al, al
        add     al, 80h
        push    ax
        mov     ah, C_WHITE
        call    putc
        pop     ax
        inc     al
        mov     ah, C_WHITE
        call    putc
        mov     si, [ltext]
        movzx   cx, byte [llen]
.c:     mov     al, [fs:si]
        inc     si
        mov     ah, C_WHITE
        call    putc
        loop    .c
.r:     ret

one_point:
        call    has_map                 ; already shown as a city with a map
        jc      .r
        mov     si, [lanch]
        movzx   eax, word [fs:si]
        movzx   ebx, word [fs:si+2]
        call    to_cell
        jc      .r
        mov     ax, C_WHITE*256 + CH_DOT
        mov     dl, C_WHITE
        cmp     byte [ltype], 1
        jne     .c
        mov     ax, (8 + C_RED)*256 + 3Ch       ; a red square (a pattern of dots)
        mov     dl, C_GRAY
.c:
        mov     si, [ltext]
        movzx   cx, byte [llen]
        call    put_label
.r:     ret

; a street or a river: its places come in the order of the data, those too near to an
; earlier one are left out. The mark has no say in it, so the names stay where they are.
one_street:
        mov     word [nacc], 0
        movzx   cx, byte [lplaces]
        mov     si, [lanch]
.a:     or      cx, cx
        jz      .r
        push    cx
        push    si
        mov     ax, [fs:si]
        mov     bx, [fs:si+2]
        xor     di, di
.t:     cmp     di, [nacc]
        jae     .ok
        mov     dx, ax
        sub     dx, [acc+di]
        jnc     .1
        neg     dx
.1:     cmp     dx, [minx]
        jae     .f
        mov     dx, bx
        sub     dx, [acc+di+2]
        jnc     .2
        neg     dx
.2:     cmp     dx, [miny]
        jb      .an
.f:     add     di, 4
        jmp     .t
.ok:    cmp     di, 32*4
        jae     .an
        mov     [acc+di], ax
        mov     [acc+di+2], bx
        add     word [nacc], 4
        movzx   eax, ax
        movzx   ebx, bx
        call    to_cell
        jc      .an
        movzx   ax, byte [llen]         ; the name is centred on it
        shr     ax, 1
        sub     [col], ax
        movzx   cx, byte [llen]
        cmp     byte [ltype], 3
        mov     dl, L_RIV
        je      .put
        call    is_free
        jc      .an
        call    covers
        jc      .an
        mov     dl, C_YEL
.put:   xor     al, al
        mov     si, [ltext]
        call    put_label
.an:    pop     si
        add     si, 4
        pop     cx
        dec     cx
        jmp     .a
.r:     ret

; does the name at row,col (CX long) hide water or a railway? CF = 1: yes
covers: push    cx
        imul    bx, [row], 80
        add     bx, [col]
        xor     dx, dx
.l:     test    byte [cells+bx], DW_ | DT_ | DV_
        jz      .n
        inc     dx
.n:     inc     bx
        loop    .l
        pop     cx
        cmp     dx, 2
        cmc
        ret

; is the name of this label the name of one of the maps we have? CF = 1: yes
has_map:
        push    es
        push    cs
        pop     es
        xor     dx, dx
.m:     cmp     dl, [ncity]
        jae     .no
        mov     di, dx
        shl     di, 6
        mov     al, [cities+di+1]
        cmp     al, [map]
        jne     .n
        add     di, cities+36
        mov     si, [ltext]
        movzx   cx, byte [llen]
.c:     mov     al, [fs:si]
        cmp     al, [di]
        jne     .n
        inc     si
        inc     di
        loop    .c
        cmp     byte [di], 0
        jne     .n
        cmp     byte [ltype], 0
        jne     .n
        pop     es
        stc
        ret
.n:     inc     dx
        jmp     .m
.no:    pop     es
        clc
        ret

; SI = city map -> EAX,EBX = its place on the present map (units)
mark_pos:
        cmp     byte [map], 0FFh
        jne     .c
        movzx   eax, word [si+2]
        movzx   ebx, word [si+4]
        ret
.c:     mov     eax, [hdr+H_LAT]
        sub     eax, [si+30]
        mov     edx, 65536
        imul    edx
        idiv    dword [hdr+H_KLAT]
        mov     ebx, eax
        mov     eax, [si+26]
        sub     eax, [hdr+H_LON]
        mov     edx, 65536
        imul    edx
        idiv    dword [hdr+H_KLON]
        ret

; EAX,EBX (units) -> [dotx],[doty],[col],[row]. CF = 1: not on the screen
to_cell:
        sub     eax, [vl]
        js      .no
        sub     ebx, [vt]
        js      .no
        mov     cl, [shift_]
        sar     eax, cl
        sar     ebx, cl
        cmp     eax, 160
        jge     .no
        cmp     ebx, 96
        jge     .no
        mov     [dotx], ax
        mov     [doty], bx
        shr     ax, 1
        shr     bx, 2
        mov     [col], ax
        mov     [row], bx
        clc
        ret
.no:    stc
        ret

; CX cells from row,col: CF = 1 if they are not free (or not on the screen)
is_free:
        mov     ax, [col]
        or      ax, ax
        js      .no
        add     ax, cx
        cmp     ax, 80
        ja      .no
        push    cx
        imul    bx, [row], 82
        add     bx, [col]
        add     cx, 2
.l:     cmp     byte [used+bx], 0
        jne     .n1
        cmp     byte [used+bx+82], 0
        jne     .n1
        cmp     byte [used+bx+164], 0
        jne     .n1
        inc     bx
        loop    .l
        pop     cx
        clc
        ret
.n1:    pop     cx
.no:    stc
        ret

; FS:SI = text, CX = length, AL = mark (0: none), AH = its color, DL = color of the text
put_label:
        push    ax
        push    cx
        or      al, al
        jz      .f
        inc     cx
.f:     call    is_free
        jc      .no
        imul    bx, [row], 82
        add     bx, [col]
        add     bx, 83
.u:     mov     byte [used+bx], 1
        inc     bx
        loop    .u
        pop     cx
        pop     ax
        imul    di, [row], 80
        add     di, [col]
        add     di, di
        add     di, buf
        or      al, al
        jz      .t
        call    putc
.t:     or      cx, cx
        jz      .e
.c:     mov     al, [fs:si]
        inc     si
        mov     ah, dl
        call    putc
        loop    .c
.e:     clc
        ret
.no:    pop     cx
        pop     ax
        stc
        ret

; AX -> [DI]; on water the background stays blue
putc:   push    ax
        mov     ax, [di]
        cmp     al, 0FFh                ; a cell full of dots
        jne     .b
        mov     al, ah
        shl     ah, 4
        cmp     al, 8 + C_BLUE
        je      .s
        cmp     al, 8 + C_WHITE
        je      .s
        mov     ah, al
.b:     and     ah, 0F0h
        cmp     ah, SEA
        je      .s
        cmp     ah, RIV
        je      .s
        xor     ah, ah
.s:     mov     [putbg], ah
        pop     ax
        or      ah, [putbg]
        stosw
        ret

; the mark
cross:  mov     di, [cry]
        shr     di, 2
        imul    di, 80
        mov     ax, [crx]
        shr     ax, 1
        add     di, ax
        add     di, di
        add     di, buf
        cmp     byte [di], CH_BIG
        jne     .c
        cmp     byte [di+1], C_GREEN
        jne     .c
        mov     byte [di+1], C_WHITE
        ret
.c:     mov     al, [di]                ; do not break the sign of a sight
        test    byte [di+1], 8
        jnz     .d
        cmp     al, 80h
        jb      .d
        cmp     al, 0A1h
        ja      .d
        mov     byte [di+1], L_HOT
        ret
.d:     mov     ax, C_WHITE*256 + CH_CRS
        jmp     putc

; ------------------------------------------------------------ the bar (line 25)
status: mov     di, buf + 24*160
        mov     cx, 80
        mov     ax, (BAR + L_ORG)*256 + ' '
        rep     stosw
        mov     di, (24*80+1)*2
        cmp     byte [credit], 0
        je      .ops
        mov     si, s_credit
        mov     bh, BAR + L_ORG
        jmp     puts
.ops:   mov     al, [level]             ; Zoom In: is there something more?
        cmp     al, [hdr+H_LEV]
        mov     al, 1
        jb      .i
        cmp     byte [cand], 0FFh
        jne     .i
        dec     al
.i:     mov     si, s_in
        call    item
        mov     al, [level]
        or      al, [depth]
        mov     si, s_out
        call    item
.pos:   mov     di, (24*80+50)*2
        cmp     byte [map], 0FFh
        jne     .city
        mov     ebx, [cy]               ; latitude from the table
        movzx   esi, bh
        and     ebx, 0FFh
        mov     eax, [lattab+esi*4+4]
        sub     eax, [lattab+esi*4]
        imul    ebx
        sar     eax, 8
        add     eax, [lattab+esi*4]
        mov     bx, 'NS'
        call    coord
        add     di, 2
        imul    eax, [cx_], 9000
        mov     ebx, 1024
        cdq
        idiv    ebx
        sub     eax, 180000
        mov     bx, 'EW'
        call    coord
        movzx   bx, byte [cy+1]
        add     bx, bx
        movzx   eax, word [widtab+bx]
        mov     cl, [level]
        shr     eax, cl
        imul    eax, 1000
        jmp     .w
.city:  mov     eax, [cy]
        imul    dword [hdr+H_KLAT]
        shrd    eax, edx, 16
        neg     eax
        add     eax, [hdr+H_LAT]
        mov     ebx, 100
        cdq
        idiv    ebx
        mov     bx, 'NS'
        call    coord
        add     di, 2
        mov     eax, [cx_]
        imul    dword [hdr+H_KLON]
        shrd    eax, edx, 16
        add     eax, [hdr+H_LON]
        mov     ebx, 100
        cdq
        idiv    ebx
        mov     bx, 'EW'
        call    coord
        mov     eax, [hdr+H_WIDTH]
        mov     cl, [level]
        shr     eax, cl
.w:     add     di, 2
        xor     edx, edx
        mov     ebx, 1000
        div     ebx
        push    edx
        push    eax
        call    num
        pop     eax
        pop     edx
        cmp     eax, 10
        jae     .km
        mov     eax, edx                ; under 10 km: one more figure, if there is one
        xor     edx, edx
        mov     ebx, 100
        div     ebx
        or      eax, eax
        jz      .km
        push    eax
        mov     al, '.'
        call    pc
        pop     eax
        call    num
.km:    mov     al, 'k'
        call    pc
        mov     al, 'm'
        call    pc
        lea     si, [di+buf-2]          ; move it to the right end
        mov     cx, di
        sub     cx, (24*80+50)*2
        shr     cx, 1
        mov     di, buf + (24*80+78)*2
.mv:    mov     ax, [si]
        mov     word [si], (BAR + L_ORG)*256 + ' '
        mov     [di], ax
        sub     si, 2
        sub     di, 2
        loop    .mv
        ret

; one key of the bar: SI = name, 0, key, 0. AL = 0: it does nothing now (dim)
item:   mov     bx, (BAR + L_ORG)*256 + BAR + L_HOT
        or      al, al
        jnz     .a
        mov     bx, (BAR + L_DIM)*257
.a:     call    puts
        mov     bh, bl
        jmp     puts

; EAX = degrees * 1000, BL / BH = letter for + / -
coord:  push    bx
        or      eax, eax
        jns     .p
        neg     eax
        pop     bx
        xchg    bl, bh
        push    bx
.p:     xor     edx, edx
        mov     ebx, 1000
        div     ebx
        push    dx
        call    num
        mov     al, '.'
        call    pc
        pop     ax
        mov     bl, 100
        div     bl
        push    ax
        add     al, '0'
        call    pc
        pop     ax
        mov     al, ah
        aam
        push    ax
        mov     al, ah
        add     al, '0'
        call    pc
        pop     ax
        add     al, '0'
        call    pc
        pop     bx
        mov     al, bl
pc:     mov     [buf+di], al            ; AL -> bottom line
        mov     byte [buf+di+1], BAR + L_ORG
        add     di, 2
        ret
num:    mov     ebx, 10                 ; EAX in decimal
        xor     cx, cx
.d:     xor     edx, edx
        div     ebx
        push    dx
        inc     cx
        or      eax, eax
        jnz     .d
.o:     pop     ax
        add     al, '0'
        call    pc
        loop    .o
        ret
puts:   lodsb                           ; DS:SI -> buf+DI, BH = color
        or      al, al
        jz      .r
        mov     [buf+di], al
        mov     [buf+di+1], bh
        add     di, 2
        jmp     puts
.r:     ret
clear_buf:
        push    di
        mov     di, buf
        mov     cx, 2000
        mov     ax, 0720h
        rep     stosw
        pop     di
        ret

magic   db      'TKMAP1'
s_credit db     'Map data (c) OpenStreetMap contributors  openstreetmap.org/copyright', 0
s_in    db      'Zoom In ', 0, '[Space]', 0
s_out   db      '  Zoom Out ', 0, '[Shift]', 0
s_nohdd db      'The TKx86 disk was not found.', 0
s_nowld db      'No world data. Put the World drawer of TK-Map into the Cabinets.', 0
s_rderr db      'The world data could not be read.', 0
s_esc   db      '[Esc] Quit', 0
dotof   db      0, DV_, DV_, 0, DB_, DR_, DM_, DT_, DS_

;
; ------------------------------------------------------------ screen
%include "vga80.inc"
%include "hdd.inc"
%include "lat.inc"
%include "pics.inc"

        align   2
body:   incbin  "body.bin"
body_end:

; ------------------------------------------------------------ variables (over the map data, which moved to 6000)
        absolute body
bss_start:
secbuf  resb    512
err     resw    1
map     resb    1                       ; FFh = the world, or number of the city map
level   resb    1
shift_  resb    1                       ; units per dot = 1 << shift
depth   resb    1
wdrw    resb    1
ncity   resb    1
cand    resb    1
credit  resb    1
shold   resb    1
nlay    resb    1
ink     resb    1
ft_type resb    1
ft_par  resb    1
ft_any  resb    1
banks   resb    1
ft_dot  resb    1
putbg   resb    1
        alignb  4
cx_     resd    1
cy      resd    1
vl      resd    1
vr      resd    1
vt      resd    1
vb      resd    1
grid    resd    1
xoff    resd    1
fx0     resd    1
fx1     resd    1
vfy0    resd    1
vfy1    resd    1
px      resd    1
py      resd    1
ex0     resd    1
ey0     resd    1
edx_    resd    1
edy     resd    1
ltype   resb    1
llev    resb    1
lplaces resb    1
llen    resb    1
ld_seg  resw    1
al_seg  resw    1
al_grid resw    1
al_left resw    1
bx0     resw    1
bx1     resw    1
by0     resw    1
by1     resw    1
np      resw    1
nfeat   resw    1
segfn   resw    1
labseg  resw    1
labptr  resw    1
labcnt  resw    1
lanch   resw    1
ltext   resw    1
cdist   resw    1
minx    resw    1
miny    resw    1
nacc    resw    1
acc     resw    64
tick0   resw    1
crx     resw    1
cry     resw    1
dotx    resw    1
doty    resw    1
col     resw    1
row     resw    1
crow    resw    1
ccol    resw    1
lx      resw    1
ly      resw    1
tx      resw    1
ty      resw    1
sx      resw    1
sy      resw    1
ldx     resw    1
ldy     resw    1
masks   resb    8
hdr     resb    96
stack_  resb    12*8
layers  resb    16*24
cities  resb    64*MAXC
used    resb    82*26+4
cells   resb    80*24
buf     resb    4000
dacbuf  resb    16*3
bss_end:
