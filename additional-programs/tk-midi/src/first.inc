; first.inc - the waves
; ---- the 12 waves of 1024 words -> 9000:0
sine:   and bx,1023             ; BX = angle -> EAX (16384 = 1)
        push bx
        and bx,511
        cmp bx,256
        jbe .a
        neg bx
        add bx,512
.a:     add bx,bx
        movsx eax,word [sinq+bx]
        pop bx
        test bh,2
        jz .r
        neg eax
.r:     ret
mkwaves: mov ax,WAVES
        mov es,ax
        xor di,di
        mov cx,6000h/4
        xor eax,eax
        rep stosd
        xor di,di               ; DI = the wave
        mov si,wavedef
.w:     movzx dx,byte [si]
        inc si
.h:     push dx
        xor cx,cx
        mov bx,[si+2]           ; phase
        push di
.i:     push bx
        call sine
        movsx edx,word [si+4]
        imul eax,edx
        sar eax,14
        add [es:di],ax
        add di,2
        pop bx
        add bx,[si]
        inc cx
        cmp cx,1024
        jb .i
        pop di
        add si,6
        pop dx
        dec dx
        jnz .h
        add di,2048
        cmp di,6000h
        jb .w
        push cs
        pop es
        ret
