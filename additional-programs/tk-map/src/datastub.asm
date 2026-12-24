; The first 256 bytes of a TK-Map data drawer (P). If it is Run, it says what it is.
        cpu     8086
        org     0
        push    cs
        pop     ds
        mov     si, msg
.l:     lodsb
        test    al, al
        jz      .k
        mov     ah, 0Eh
        mov     bx, 0007h
        int     10h
        jmp     .l
.k:     xor     ah, ah
        int     16h
        int     20h
msg:    db      13, 10, ' This is map data for TK-Map. It is Data, not a program.', 13, 10
        db      ' TK-Map finds it by itself.', 13, 10
%ifdef OSM
        db      ' Map data (c) OpenStreetMap contributors, ODbL 1.0', 13, 10
        db      ' openstreetmap.org/copyright', 13, 10
%else
        db      ' Made with Natural Earth (public domain).', 13, 10
%endif
        db      13, 10, ' Press any key.', 0
        times   256 - ($ - $$) db 0
