; view.inc - helpers of the note view: ticks and columns, which notes, which rows
t2c:    push ecx                ; EAX tick -> EAX column (16ths, rounded)
        push edx
        movzx ecx,word [divi]
        shl eax,2
        mov edx,ecx
        shr edx,1
        add eax,edx
        xor edx,edx
        div ecx
        pop edx
        pop ecx
        ret
c2t:    push ecx                ; EAX column -> EAX tick
        movzx ecx,word [divi]
        imul eax,ecx
        shr eax,2
        pop ecx
        ret
getnote: call nptr              ; BX -> EAX EDX
        mov eax,[es:di]
        mov edx,[es:di+4]
        push cs
        pop es
        ret
endof:  push edx                ; EAX EDX = note -> EAX its end
        and eax,0FFFFFFh
        movzx edx,dx
        add eax,edx
        pop edx
        ret
mine:   push eax                ; EAX = dword 0 -> ZF: a note of the chosen track
        shr eax,24
        and al,15
        cmp al,[ech]
        pop eax
        ret
lookback: push ecx              ; EAX = tick -> BX = first note up to 16 quarters before
        movzx ecx,word [divi]
        shl ecx,4
        sub eax,ecx
        jnc .1
        xor eax,eax
.1:     pop ecx
        jmp lower

; rows of the note view: what comes in the next bars is in the middle
vfit:   mov bl,[ech]
        xor bh,bh
        mov al,[c_base+bx]
        add al,46
        cmp byte [c_isdr+bx],0
        je .0
        mov al,62
.0:     mov [vtop],al
vfit2:  call now
        push eax
        movzx ecx,word [divi]   ; from a bar before to three bars after
        shl ecx,2
        sub eax,ecx
        jnc .f1
        xor eax,eax
.f1:    call lower
        pop eax
        lea ecx,[ecx*3]
        add ecx,eax
        mov dx,007Fh            ; DL min DH max
.l:     cmp bx,[nn]
        jae .e
        push edx
        call getnote
        mov esi,edx
        pop edx
        inc bx
        call mine
        jne .n
        shr esi,16
        push eax
        call trans
        add ax,si
        cmp al,dl
        jae .a
        mov dl,al
.a:     cmp al,dh
        jbe .b
        mov dh,al
.b:     pop eax
.n:     and eax,0FFFFFFh
        cmp eax,ecx
        jbe .l
.e:     cmp dl,dh
        ja .r
        mov al,dh               ; already all to be seen: leave it
        cmp al,[vtop]
        ja .m
        mov al,[vtop]
        sub al,2*VR-1
        cmp dl,al
        jae .r
.m:     mov al,dl
        add al,dh
        shr al,1
        add al,VR
        mov ah,dh               ; the highest is always seen
        inc ah
        cmp al,ah
        jae .v
        mov al,ah
.v:     cmp al,127
        jbe .1
        mov al,127
.1:     cmp al,2*VR-1
        jae .2
        mov al,2*VR-1
.2:     mov [vtop],al
.r:     ret
