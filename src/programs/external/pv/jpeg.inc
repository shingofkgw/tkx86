; =====================================================================
;  jpeg.inc  -  JPEG reader for TKPICV, "1/8 decoding"
;
;  Every 8x8 block of a JPEG stores its own average color as the first
;  number (the DC value). We only need that average, so each block
;  becomes ONE dot, and the heavy part of JPEG (IDCT) is skipped.
;  A 4032x3024 photo becomes a 504x378 picture, which then goes into
;  the same row pipeline as BMP.
;
;  Supported: baseline (SOF0/SOF1), 8 bit, gray or Y/Cb/Cr,
;             sampling 1x1 / 2x1 / 1x2 / 2x2, restart markers.
;  Progressive (SOF2): only the first scan is read. It holds the
;             block averages, which is exactly what we need.
;  Not:       arithmetic, lossless, CMYK.
; =====================================================================

HTSZ    equ     416             ; one Huffman table (see jh_build)
PLANES  equ     rowbuf+8192     ; Y/Cb/Cr dots of one MCU row (3 x 2048)

;  The reader part (dosrd.inc / usbrd.inc) gives rd_reset and rd_byte:
;    rd_reset : back to the start of the file
;    rd_byte  : AL = next byte (keeps BX CX DX), end of file -> jfail
rd_word:                                ; big-endian word -> AX
        call    rd_byte
        mov     [tmpb], al
        call    rd_byte
        mov     ah, [tmpb]
        ret

rd_skip:                                ; skip CX bytes
        jcxz    .z
.s:     call    rd_byte
        loop    .s
.z:     ret

; any error inside jpeg_parse: drop back to its caller with CF=1
jfail:  mov     sp, [errsp]
        stc
        ret

; ---------------------------------------------------------------------
;  jpeg_parse : [jmode] 0 = stop after SOF (size only), 1 = decode.
;  CF=1 on error, [jerr] = reason (1 broken, 2 progressive,
;  3 other type, 4 too large)
; ---------------------------------------------------------------------
jpeg_parse:
        mov     [errsp], sp
        mov     byte [jerr], 1
        call    rd_reset
        call    rd_byte                 ; FF D8
        call    rd_byte
        mov     word [dri], 0
.next:  call    rd_byte
        cmp     al, 0FFh
        jne     .next
.ff:    call    rd_byte
        cmp     al, 0FFh
        je      .ff
        cmp     al, 0
        je      .next
        cmp     al, 0C0h
        je      .sof
        cmp     al, 0C1h
        je      .sof
        cmp     al, 0C2h
        je      .sofp
        cmp     al, 0C4h
        je      .dht
        cmp     al, 0DBh
        je      .dqt
        cmp     al, 0DDh
        je      .dri
        cmp     al, 0DAh
        je      .sos
        cmp     al, 0D9h
        je      .bad
        cmp     al, 0C8h
        je      .seg
        cmp     al, 0CCh
        je      .seg
        cmp     al, 0C0h                ; other SOFn = other JPEG types
        jb      .nsof
        cmp     al, 0CFh
        jbe     .other
.nsof:  cmp     al, 0D0h                ; RSTn / TEM: no length
        jb      .seg
        cmp     al, 0D7h
        jbe     .next
.seg:   call    rd_word                 ; skip this segment
        sub     ax, 2
        mov     cx, ax
        call    rd_skip
        jmp     .next

.bad:   mov     byte [jerr], 1
        jmp     jfail
.prog:  mov     byte [jerr], 2
        jmp     jfail
.other: mov     byte [jerr], 3
        jmp     jfail
.big:   mov     byte [jerr], 4
        jmp     jfail

        ; ---- SOF0 / SOF1 / SOF2 : size and components ----
.sof:   mov     byte [prog], 0
        jmp     .sofc
.sofp:  mov     byte [prog], 1          ; progressive
.sofc:  call    rd_word                 ; length
        call    rd_byte                 ; precision
        cmp     al, 8
        jne     .other
        call    rd_word
        mov     [jh], ax
        test    ax, ax
        jz      .other
        call    rd_word
        mov     [jw], ax
        test    ax, ax
        jz      .bad
        cmp     ax, 8192
        ja      .big
        call    rd_byte
        mov     [nf], al
        cmp     al, 1
        je      .nfok
        cmp     al, 3
        jne     .other
.nfok:  xor     bx, bx
        mov     byte [hmax], 1
        mov     byte [vmax], 1
.comp:  call    rd_byte
        mov     [cid+bx], al
        call    rd_byte
        mov     ah, al
        shr     al, 4
        and     ah, 0Fh
        cmp     byte [nf], 1
        jne     .nf3
        mov     ax, 0101h               ; gray: one block per MCU
.nf3:   cmp     al, 1
        jb      .other
        cmp     al, 2
        ja      .other
        cmp     ah, 1
        jb      .other
        cmp     ah, 2
        ja      .other
        mov     [ch_+bx], al
        mov     [cv+bx], ah
        cmp     al, [hmax]
        jbe     .h1
        mov     [hmax], al
.h1:    cmp     ah, [vmax]
        jbe     .v1
        mov     [vmax], ah
.v1:    call    rd_byte
        and     al, 3
        mov     [ctq+bx], al
        inc     bx
        cmp     bl, [nf]
        jb      .comp
        ; dots: one per 8x8 block
        mov     ax, [jw]
        add     ax, 7
        shr     ax, 3
        mov     [imgw], ax
        mov     ax, [jh]
        add     ax, 7
        shr     ax, 3
        mov     [imgh], ax
        cmp     byte [jmode], 0
        jne     .next
        clc
        ret

        ; ---- DHT : Huffman tables ----
.dht:   call    rd_word
        sub     ax, 2
        mov     [seglen], ax
.dh1:   cmp     word [seglen], 0
        jle     .next
        call    rd_byte
        mov     ah, al
        shr     ah, 4                   ; class 0 = DC, 1 = AC
        and     al, 0Fh                 ; id
        cmp     ah, 1
        ja      .bad
        cmp     al, 1
        ja      .other
        shl     ah, 1
        add     al, ah
        mov     ah, 0
        mov     bx, HTSZ
        mul     bx
        add     ax, htab
        mov     di, ax                  ; table
        xor     bx, bx
        xor     cx, cx                  ; total symbols
.cnt:   call    rd_byte
        mov     [hcnt+bx], al
        add     cl, al
        adc     ch, 0
        inc     bx
        cmp     bx, 16
        jb      .cnt
        cmp     cx, 256
        ja      .bad
        push    cx
        xor     bx, bx
        jcxz    .nos
.sym:   call    rd_byte
        mov     [di+160+bx], al
        inc     bx
        loop    .sym
.nos:   pop     cx
        add     cx, 17
        sub     [seglen], cx
        call    jh_build
        jmp     .dh1

        ; ---- DQT : we only need the first (DC) number ----
.dqt:   call    rd_word
        sub     ax, 2
        mov     [seglen], ax
.dq1:   cmp     word [seglen], 0
        jle     .next
        call    rd_byte
        mov     bl, al
        and     bx, 3
        shl     bx, 1                   ; table number * 2
        shr     al, 4
        jnz     .q16
        call    rd_byte
        mov     ah, 0
        mov     [qdc+bx], ax
        mov     cx, 63
        call    rd_skip
        sub     word [seglen], 65
        jmp     .dq1
.q16:   call    rd_word
        mov     [qdc+bx], ax
        mov     cx, 126
        call    rd_skip
        sub     word [seglen], 129
        jmp     .dq1

        ; ---- DRI : restart interval ----
.dri:   call    rd_word
        call    rd_word
        mov     [dri], ax
        jmp     .next

        ; ---- SOS : start of the picture data ----
.sos:   call    rd_word
        call    rd_byte
        cmp     al, [nf]
        jne     .other                  ; separate scans per color
        mov     cl, al
        xor     ch, ch
.sc:    call    rd_byte                 ; component id
        xor     bx, bx
.find:  cmp     al, [cid+bx]
        je      .fnd
        inc     bx
        cmp     bl, [nf]
        jb      .find
        jmp     .bad
.fnd:   call    rd_byte
        mov     ah, al
        shr     al, 4
        and     ah, 0Fh
        cmp     al, 1
        ja      .other
        cmp     ah, 1
        ja      .other
        mov     [sdc+bx], al
        mov     [sac+bx], ah
        loop    .sc
        call    rd_byte                 ; Ss
        mov     [ss_], al
        call    rd_byte                 ; Se
        call    rd_byte                 ; Ah/Al
        mov     ah, al
        and     al, 0Fh
        mov     [al_], al
        shr     ah, 4
        cmp     byte [prog], 0
        jne     .psc
        mov     byte [al_], 0
        jmp     .dec
.psc:   ; progressive: the first scan holds the block averages (DC).
        ; That is all we need, so we read only this scan.
        cmp     byte [ss_], 0
        jne     .other
        test    ah, ah
        jnz     .other
.dec:   call    decode_scan
        clc
        ret

; ---------------------------------------------------------------------
;  jh_build : counts in hcnt -> table at DI
;    +0   maxcode  dd x16   (-1 = no code of this length)
;    +64  mincode  dd x16
;    +128 valptr   dw x16
;    +160 values   db x256
; ---------------------------------------------------------------------
jh_build:
        xor     edx, edx                ; code
        xor     si, si                  ; k
        xor     bx, bx                  ; length - 1
.l:     movzx   eax, byte [hcnt+bx]
        push    bx
        shl     bx, 1
        mov     [di+128+bx], si
        shl     bx, 1
        mov     [di+64+bx], edx
        mov     ecx, edx
        add     ecx, eax
        dec     ecx
        test    eax, eax
        jnz     .has
        mov     ecx, -1
.has:   mov     [di+bx], ecx
        add     edx, eax
        add     si, ax
        shl     edx, 1
        pop     bx
        inc     bx
        cmp     bx, 16
        jb      .l
        ret

; ---------------------------------------------------------------------
;  bit reader for the picture data (FF 00 = FF, other FF xx = marker)
; ---------------------------------------------------------------------
ent_byte:
        cmp     byte [mhit], 0
        jne     .zero
        call    rd_byte
        cmp     al, 0FFh
        jne     .ret
        call    rd_byte
        cmp     al, 0
        je      .isff
        mov     byte [mhit], 1          ; reached a marker: feed zeros
.zero:  xor     al, al
        ret
.isff:  mov     al, 0FFh
.ret:   ret

getbit:                                 ; AL = next bit
        cmp     byte [bitcnt], 0
        jne     .h
        call    ent_byte
        mov     [bitbyte], al
        mov     byte [bitcnt], 8
.h:     shl     byte [bitbyte], 1
        setc    al
        dec     byte [bitcnt]
        ret

receive:                                ; EAX = next CL bits
        push    edx
        push    cx
        xor     edx, edx
        movzx   cx, cl
        jcxz    .z
.r:     call    getbit
        shl     edx, 1
        or      dl, al
        loop    .r
.z:     mov     eax, edx
        pop     cx
        pop     edx
        ret

huff:                                   ; SI = table -> AL = symbol
        call    getbit
        movzx   edx, al
        xor     cx, cx
.l:     mov     bx, cx
        shl     bx, 2
        cmp     edx, [si+bx]
        jle     .found
        call    getbit
        shl     edx, 1
        or      dl, al
        inc     cx
        cmp     cx, 16
        jb      .l
        mov     byte [jerr], 1
        jmp     jfail
.found: mov     eax, edx
        sub     eax, [si+bx+64]
        mov     bx, cx
        shl     bx, 1
        add     ax, [si+128+bx]
        mov     bx, ax
        mov     al, [si+160+bx]
        ret

; ---------------------------------------------------------------------
;  decode_block : component [jcomp] -> AL = average of the 8x8 block
;  (all 63 detail numbers are read but thrown away)
; ---------------------------------------------------------------------
decode_block:
        mov     bx, [jcomp]
        movzx   ax, byte [sdc+bx]       ; DC table
        mov     dx, HTSZ
        mul     dx
        add     ax, htab
        mov     si, ax
        call    huff
        mov     cl, al                  ; size of difference
        xor     eax, eax
        test    cl, cl
        jz      .nodiff
        call    receive
        mov     ebx, 1                  ; extend sign
        dec     cl
        shl     ebx, cl
        inc     cl
        cmp     eax, ebx
        jge     .nodiff
        shl     ebx, 1
        sub     eax, ebx
        inc     eax
.nodiff:
        mov     bx, [jcomp]
        shl     bx, 1
        add     [pred+bx], ax           ; DC = previous + difference
        cmp     byte [prog], 0
        jne     .eob                    ; progressive DC scan: no details

        ; ---- skip the 63 detail numbers ----
        mov     bx, [jcomp]
        movzx   ax, byte [sac+bx]
        add     ax, 2                   ; AC tables are 2, 3
        mov     dx, HTSZ
        mul     dx
        add     ax, htab
        mov     si, ax
        mov     word [kk], 1
.ac:    call    huff
        mov     cl, al
        and     cl, 0Fh                 ; size
        shr     al, 4                   ; zeros before it
        test    cl, cl
        jnz     .val
        cmp     al, 15
        jne     .eob
        add     word [kk], 16
        jmp     .chk
.val:   movzx   ax, al
        add     [kk], ax
        call    receive                 ; read and forget
        inc     word [kk]
.chk:   cmp     word [kk], 64
        jb      .ac
.eob:
        ; ---- average = DC * q / 8 + 128 ----
        mov     bx, [jcomp]
        movzx   si, byte [ctq+bx]
        shl     si, 1
        shl     bx, 1
        movsx   eax, word [pred+bx]
        mov     cl, [al_]
        shl     eax, cl                 ; progressive: DC was stored >> Al
        movzx   edx, word [qdc+si]
        imul    eax, edx
        sar     eax, 3
        add     eax, 128
        jmp     clamp255

clamp255:                               ; EAX -> AL in 0..255
        cmp     eax, 0
        jge     .p
        xor     eax, eax
.p:     cmp     eax, 255
        jle     .q
        mov     eax, 255
.q:     ret

; ---------------------------------------------------------------------
;  decode_scan : all MCUs, row by row -> row pipeline
; ---------------------------------------------------------------------
decode_scan:
        ; MCUs across / down
        movzx   bx, byte [hmax]
        shl     bx, 3
        mov     ax, [jw]
        add     ax, bx
        dec     ax
        xor     dx, dx
        div     bx
        mov     [mcux], ax
        movzx   bx, byte [vmax]
        shl     bx, 3
        mov     ax, [jh]
        add     ax, bx
        dec     ax
        xor     dx, dx
        div     bx
        mov     [mcuy], ax
        xor     eax, eax
        mov     [pred], eax
        mov     [pred+4], ax
        mov     byte [bitcnt], 0
        mov     byte [mhit], 0
        mov     ax, [dri]
        mov     [rstcnt], ax
        call    start_rows

        mov     word [mcy], 0
.my:    mov     word [mcx], 0
.mx:    ; ---- restart marker every [dri] MCUs ----
        cmp     word [dri], 0
        je      .nor
        cmp     word [rstcnt], 0
        jne     .rdec
        call    restart
        mov     ax, [dri]
        mov     [rstcnt], ax
.rdec:  dec     word [rstcnt]
.nor:
        ; ---- all blocks of this MCU ----
        mov     word [jcomp], 0
.c:     mov     bx, [jcomp]
        mov     al, [hmax]
        cbw
        div     byte [ch_+bx]
        mov     [hs], al                ; dots per block across
        mov     al, [vmax]
        cbw
        div     byte [cv+bx]
        mov     [vs], al                ; dots per block down
        mov     word [bv], 0
.bv:    mov     word [bh_], 0
.bh:    call    decode_block
        mov     [bval], al
        ; dot x0 = mx*hmax + bh*hs ; dot y0 = bv*vs
        mov     ax, [mcx]
        movzx   bx, byte [hmax]
        mul     bx
        mov     di, ax
        mov     al, [bh_]
        mul     byte [hs]
        add     di, ax
        mov     al, [bv]
        mul     byte [vs]
        mov     cx, ax                  ; y0
        mov     bx, [jcomp]
        shl     bx, 11                  ; plane = jc * 2048
        add     di, bx
        add     di, PLANES
        shl     cx, 10                  ; row * 1024
        add     di, cx
        mov     al, [bval]
        mov     [di], al
        cmp     byte [hs], 2
        jb      .f1
        mov     [di+1], al
.f1:    cmp     byte [vs], 2
        jb      .f2
        mov     [di+1024], al
        cmp     byte [hs], 2
        jb      .f2
        mov     [di+1025], al
.f2:    inc     word [bh_]
        mov     bx, [jcomp]
        movzx   ax, byte [ch_+bx]
        cmp     [bh_], ax
        jb      .bh
        inc     word [bv]
        movzx   ax, byte [cv+bx]
        cmp     [bv], ax
        jb      .bv
        inc     word [jcomp]
        movzx   ax, byte [nf]
        cmp     [jcomp], ax
        jb      .c

        inc     word [mcx]
        mov     ax, [mcx]
        cmp     ax, [mcux]
        jb      .mx

        ; ---- give the dot rows of this MCU row to the pipeline ----
        mov     word [jr], 0
.rows:  mov     ax, [mcy]
        movzx   bx, byte [vmax]
        mul     bx
        add     ax, [jr]
        cmp     ax, [imgh]
        jae     .rdone
        push    ax
        call    ycc_row
        pop     ax
        call    process_row
        inc     word [jr]
        movzx   ax, byte [vmax]
        cmp     [jr], ax
        jb      .rows
.rdone:
        inc     word [mcy]
        mov     ax, [mcy]
        cmp     ax, [mcuy]
        jb      .my
        call    finish_rows
        ret

; skip to the next RSTn marker, start fresh
restart:
        mov     byte [bitcnt], 0
        cmp     byte [mhit], 0
        jne     .clr
.find:  call    rd_byte
        cmp     al, 0FFh
        jne     .find
.f2:    call    rd_byte
        cmp     al, 0FFh
        je      .f2
        cmp     al, 0D0h
        jb      .find
        cmp     al, 0D7h
        ja      .find
.clr:   mov     byte [mhit], 0
        xor     eax, eax
        mov     [pred], eax
        mov     [pred+4], ax
        ret

; dot row [jr] of the planes -> B,G,R in rowbuf
ycc_row:
        mov     si, [jr]
        shl     si, 10
        add     si, PLANES
        mov     di, rowbuf
        mov     cx, [imgw]
.x:     movzx   eax, byte [si]          ; Y
        cmp     byte [nf], 1
        jne     .col
        mov     [di], al
        mov     [di+1], al
        mov     [di+2], al
        jmp     .nx
.col:   mov     [ty_], eax
        movzx   ebx, byte [si+2048]     ; Cb
        sub     ebx, 128
        movzx   edx, byte [si+4096]     ; Cr
        sub     edx, 128
        ; R = Y + 1.402 Cr
        imul    eax, edx, 359
        sar     eax, 8
        add     eax, [ty_]
        call    clamp255
        mov     [di+2], al
        ; G = Y - 0.344 Cb - 0.714 Cr
        imul    eax, ebx, 88
        imul    ebp, edx, 183
        add     eax, ebp
        sar     eax, 8
        neg     eax
        add     eax, [ty_]
        call    clamp255
        mov     [di+1], al
        ; B = Y + 1.772 Cb
        imul    eax, ebx, 454
        sar     eax, 8
        add     eax, [ty_]
        call    clamp255
        mov     [di], al
.nx:    inc     si
        add     di, 3
        dec     cx
        jnz     .x
        ret

; ---------------------------------------------------------------------
;  read_jpeg : decode the whole picture (called by convert)
; ---------------------------------------------------------------------
read_jpeg:
        mov     byte [jmode], 1
        call    jpeg_parse
        ret
