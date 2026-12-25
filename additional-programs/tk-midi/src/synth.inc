; synth.inc - voices, mixing, sound ring
; a voice: DI = free one, else the oldest in release, else the oldest
getvox: push si
        mov di,vox
        mov si,NVOX
        xor edx,edx             ; best age
        xor bp,bp
.l:     cmp byte [di+VX.on],0
        je .got
        mov eax,[blocks]
        sub eax,[di+VX.age]
        inc eax
        cmp byte [di+VX.on],3
        jne .a
        add eax,1000000h
.a:     cmp eax,edx
        jbe .n
        mov edx,eax
        mov bp,di
.n:     add di,VX_size
        dec si
        jnz .l
        mov di,bp
        inc word [steal]
.got:   pop si
        push di
        push cx
        mov cx,VX_size
        xor al,al
        rep stosb
        pop cx
        pop di
        mov eax,[blocks]
        mov [di+VX.age],eax
        mov [di+VX.ch],bl
        mov [di+VX.key],cl
        ret

noteon: call noteoff.now        ; the same key again: let the old one go
        call getvox
        movzx si,byte [c_prog+bx]
        shl si,4
        add si,patch
        movzx eax,word [si]
        mov [di+VX.base],eax
        movzx eax,ch            ; velocity^2 * gain
        imul eax,eax
        movzx edx,word [si+2]
        imul eax,edx
        shr eax,8
        mov [di+VX.gain],ax
        mov eax,[si+4]
        mov [di+VX.att],eax
        mov ax,[si+8]
        mov [di+VX.dec],ax
        movzx eax,word [si+10]
        shl eax,8
        mov [di+VX.sus],eax
        mov ax,[si+12]
        mov [di+VX.rel],ax
        mov byte [di+VX.on],1
        ret
noteoff:
        mov al,[c_ped+bx]
        jmp short .s
.now:   xor al,al
.s:     push si
        push di
        mov di,vox
        mov si,NVOX
.l:     cmp byte [di+VX.on],0
        je .n
        cmp [di+VX.key],cl
        jne .n
        cmp [di+VX.ch],bl
        jne .n
        cmp byte [di+VX.drum],0
        jne .n
        or al,al
        jz .f
        mov byte [di+VX.held],1
        jmp short .n
.f:     mov byte [di+VX.on],3
.n:     add di,VX_size
        dec si
        jnz .l
        pop di
        pop si
        ret

drumon: cmp cl,42               ; closed hi-hat stops the open one
        je .hh
        cmp cl,44
        jne .go
.hh:    mov di,vox
        mov si,NVOX
.hl:    cmp byte [di+VX.drum],0
        je .hn
        cmp byte [di+VX.key],46
        jne .hn
        cmp byte [di+VX.on],0
        je .hn
        mov byte [di+VX.on],3
.hn:    add di,VX_size
        dec si
        jnz .hl
.go:    mov si,drums
.l:     cmp [si],cl
        jne .n
        call getvox
        mov byte [di+VX.drum],1
        mov al,[si+1]
        mov [di+VX.kind],al
        or al,al
        jz .t
        dec al
        movzx eax,al
        shl eax,14
        mov [di+VX.base],eax
.t:     mov eax,[si+2]
        mov [di+VX.inc],eax
        mov ax,[si+6]
        mov [di+VX.sweep],ax
        mov eax,[si+8]
        mov [di+VX.floor],eax
        mov ax,[si+12]
        mov [di+VX.dec],ax
        movzx eax,ch
        imul eax,eax
        movzx edx,word [si+14]
        imul eax,edx
        shr eax,8
        mov [di+VX.gain],ax
        mov dword [di+VX.att],1000000h
        mov word [di+VX.rel],4000
        mov byte [di+VX.on],1
.n:     add si,16
        cmp si,drums_e
        jb .l
        ret

; ---------- one block of sound -> 7000:[wpos] ----------
render: mov di,mix
        mov cx,BLK*2
        xor eax,eax
        rep stosd
        mov byte [nvoices],0
        mov di,vox
.v:     cmp byte [di+VX.on],0
        je .nv
        inc byte [nvoices]
        push di
        call voice
        pop di
.nv:    add di,VX_size
        cmp di,vox+NVOX*VX_size
        jb .v
        mov ax,RINGSEG
        mov es,ax
        mov di,[wpos]
        mov si,mix
        mov cx,BLK*2
.o:     lodsd
        imul eax,[master]
        sar eax,8
        cmp eax,24000           ; soft at the top
        jle .p1
        sub eax,24000
        sar eax,2
        add eax,24000
        cmp eax,32767
        jle .p2
        mov eax,32767
        inc dword [clips]
.p1:    cmp eax,-24000
        jge .p2
        add eax,24000
        sar eax,2
        sub eax,24000
        cmp eax,-32768
        jge .p2
        mov eax,-32768
        inc dword [clips]
.p2:    stosw
        loop .o
        mov [wpos],di
        push cs
        pop es
        ret

voice:  ; envelope
        mov eax,[di+VX.env]
        mov cl,[di+VX.on]
        cmp cl,1
        jne .e2
        add eax,[di+VX.att]
        cmp eax,1000000h
        jb .es
        mov eax,1000000h
        mov byte [di+VX.on],2
        jmp short .es
.e2:    cmp cl,3
        je .e3
        mov ecx,eax
        sub eax,[di+VX.sus]
        jbe .e2s
        movzx edx,word [di+VX.dec]
        shr eax,8
        imul eax,edx
        shr eax,8
        sub ecx,eax
.e2s:   mov eax,ecx
        cmp eax,8000h
        jae .es
        jmp short .dead
.e3:    mov ecx,eax
        movzx edx,word [di+VX.rel]
        shr eax,8
        imul eax,edx
        shr eax,8
        sub ecx,eax
        mov eax,ecx
        cmp eax,8000h
        jae .es
.dead:  xor eax,eax
        mov byte [di+VX.on],0
.es:    mov [di+VX.env],eax
        ; loudness, left and right
        movzx ebx,byte [di+VX.ch]
        shr eax,10              ; 14 bits
        movzx edx,word [di+VX.gain]
        imul eax,edx
        shr eax,14
        movzx edx,word [c_gain+ebx*2]
        imul eax,edx
        shr eax,14
        movzx edx,word [m_fac+ebx*2]
        imul eax,edx
        shr eax,8
        mov ecx,eax
        movzx edx,byte [c_pan+ebx]
        imul eax,edx            ; right
        shr eax,6
        neg edx
        add edx,128
        imul ecx,edx            ; left
        shr ecx,6
        shl eax,10
        shl ecx,10
        sub ecx,[di+VX.curl]
        sar ecx,6
        mov [dl_],ecx
        sub eax,[di+VX.curr]
        sar eax,6
        mov [dr_],eax
        ; pitch
        cmp byte [di+VX.drum],0
        jne .sw
        movzx eax,byte [di+VX.key]
        shl ax,8
        add ax,[c_bend+ebx*2]
        add ax,[keyofs]
        jns .pk
        xor ax,ax
.pk:    cmp ax,7F00h
        jb .pok
        mov ax,7F00h
.pok:   movzx ebx,ah
        movzx ecx,al
        mov eax,[pitch+ebx*4+4]
        sub eax,[pitch+ebx*4]
        shr eax,8
        imul eax,ecx
        add eax,[pitch+ebx*4]
        mov [di+VX.inc],eax
        jmp short .m
.sw:    movzx edx,word [di+VX.sweep]
        or dx,dx
        jz .m
        mov eax,[di+VX.inc]
        shr eax,16
        imul eax,edx
        mov ecx,[di+VX.inc]
        sub ecx,eax
        cmp ecx,[di+VX.floor]
        jae .fs
        mov ecx,[di+VX.floor]
.fs:    mov [di+VX.inc],ecx
        ; mix
.m:     push di
        mov eax,[di+VX.base]
        mov [base_],eax
        mov al,[di+VX.kind]
        mov ecx,[di+VX.curl]
        mov edx,[di+VX.curr]
        mov esi,[di+VX.phase]
        mov edi,[di+VX.inc]
        mov ebp,mix
        or al,al
        jnz .noise
        mov bx,WAVES
        mov gs,bx
.w:     mov ebx,esi
        shr ebx,22
        add ebx,[base_]
        movsx ebx,word [gs:ebx*2]
        mov eax,ecx
        sar eax,10
        imul eax,ebx
        sar eax,14
        add [ebp],eax
        mov eax,edx
        sar eax,10
        imul eax,ebx
        sar eax,14
        add [ebp+4],eax
        add ecx,[dl_]
        add edx,[dr_]
        add esi,edi
        add ebp,8
        cmp bp,mix+BLK*8
        jb .w
.done:  pop di
        mov [di+VX.curl],ecx
        mov [di+VX.curr],edx
        mov [di+VX.phase],esi
        ret
.noise: mov bx,NOISE
        mov gs,bx
.n:     mov ebx,esi
        shr ebx,18
        add ebx,[base_]
        movsx ebx,byte [gs:ebx]
        shl ebx,7
        mov eax,ecx
        sar eax,10
        imul eax,ebx
        sar eax,14
        add [ebp],eax
        mov eax,edx
        sar eax,10
        imul eax,ebx
        sar eax,14
        add [ebp+4],eax
        add ecx,[dl_]
        add edx,[dr_]
        add esi,edi
        add ebp,8
        cmp bp,mix+BLK*8
        jb .n
        jmp .done

noise:  mov ax,NOISE            ; 0000 plain, 4000 high part only
        mov es,ax
        mov eax,12345678h
        xor di,di
        xor bl,bl
.l:     imul eax,eax,1664525
        add eax,1013904223
        mov edx,eax
        shr edx,24
        mov [es:di],dl
        mov bh,dl
        sar dl,1
        sar bl,1
        sub dl,bl
        mov [es:di+4000h],dl
        mov bl,bh
        inc di
        cmp di,4000h
        jb .l
        push cs
        pop es
        ret

mainc:  mov al,[c_cad]          ; the registers of the first sound chip
        mov [cad],al
        mov eax,[c_bar]
        mov [bar],eax
        mov al,[c_mode]
        mov [mode],al
        ret
lpib:   push edi                ; EAX = where the chip reads now
        call sdbase
        add edi,4
        call rd32
        pop edi
        and eax,0FFFCh
        ret

bdl:    push es                 ; two halves of the ring
        mov ax,6100h
        mov es,ax
        xor di,di
        mov eax,70000h
.l:     stosd
        push eax
        xor eax,eax
        stosd
        mov eax,32768
        stosd
        xor eax,eax
        stosd
        pop eax
        add eax,32768
        cmp eax,80000h
        jb .l
        pop es
        ret
zring:  mov ax,RINGSEG
        mov es,ax
        xor di,di
        xor eax,eax
        mov cx,4000h
        rep stosd
        push cs
        pop es
        ret

