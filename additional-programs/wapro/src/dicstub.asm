;  Wa-pro 辞書の引き出しの頭 (TKx86 の P, 8086)
;  辞書は tkx86p.bin として運ぶので、引き出しの種類は P になる。
;  Run されたときは説明を出して TKx86 に戻るだけ。
;  256 バイト目から "WAPRO-DIC" と辞書 (Shift_JIS, 1行 = 読み /候補/…/)。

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

msg:    db      13, 10
        db      ' This is the dictionary of Wa-pro (the Japanese word processor).', 13, 10
        db      ' It is Data, not a program. Wa-pro finds it by itself.', 13, 10
        db      ' Made from SKK-JISYO.S (GPL-2 or later).', 13, 10, 13, 10
        db      ' Press any key.', 0

        times   256 - ($ - $$) db 0
