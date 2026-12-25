; chord.inc - which chord ? half a bar at a time, from the notes of all tracks but the drums
; EAX = first tick, ECX = length -> AL: 1 none, else 2 + root*8 + type
chord:  push bx
        push si
        push di
        push ebp
        mov [cha],eax
        lea edx,[eax+ecx]
        mov [chb],edx
        mov edx,ecx
        shr edx,5
        mov [chmin],edx
        push eax
        mov di,chw
        mov cx,12+128
        xor eax,eax
        rep stosd
        pop eax
        call lookback
.l:     cmp bx,[nn]
        jae .e
        call nptr
        mov eax,[es:di]
        mov edx,[es:di+4]
        inc bx
        mov esi,eax
        and eax,0FFFFFFh
        cmp eax,[chb]
        jae .e
        shr esi,24
        and si,15
        cmp byte [c_isdr+si],0
        jne .l
        movzx ecx,dx
        add ecx,eax             ; end
        cmp ecx,[chb]
        jbe .1
        mov ecx,[chb]
.1:     cmp eax,[cha]
        jae .2
        mov eax,[cha]
.2:     sub ecx,eax
        jle .l
        cmp ecx,[chmin]
        jbe .l
        shr edx,16
        mov si,dx
        and si,127
        shl si,2
        add [chk+si],ecx
        shr si,2
        mov ax,si
        mov dl,12
        div dl
        mov al,ah
        xor ah,ah
        mov si,ax
        shl si,2
        add [chw+si],ecx
        jmp .l
.e:     push cs
        pop es
        xor eax,eax             ; sum
        mov si,chw
        mov cx,12
.s:     add eax,[si]
        add si,4
        loop .s
        mov [chsum],eax
        mov bl,1
        or eax,eax
        jz .r
        xor edx,edx             ; "hardly there": 4 %
        mov ecx,25
        div ecx
        mov [chlow],eax
        mov eax,[chb]           ; bass: the lowest key that is there 15 % of the time
        sub eax,[cha]
        imul eax,eax,15
        xor edx,edx
        mov ecx,100
        div ecx
        mov dl,255
        xor si,si
.b:     cmp dword [chk+si],0
        je .b1
        cmp dl,255
        jne .b0
        mov dx,si
        shr dx,2
.b0:    cmp [chk+si],eax
        jbe .b1
        mov dx,si
        shr dx,2
        jmp short .b2
.b1:    add si,4
        cmp si,512
        jb .b
.b2:    mov al,dl
        xor ah,ah
        mov dl,12
        div dl
        mov [chbass],ah
        mov ebp,80000000h       ; best
        xor cx,cx               ; CL root CH type
.t:     movzx bx,ch
        shl bx,2
        add bx,ctypes
        xor esi,esi             ; SI = sum inside
        xor edi,edi             ; points off
.c:     mov al,[bx]
        cmp al,255
        je .n
        add al,cl
        cmp al,12
        jb .c1
        sub al,12
.c1:    push bx
        movzx bx,al
        shl bx,2
        mov eax,[chw+bx]
        pop bx
        add esi,eax
        sub edi,133
        cmp eax,[chlow]
        jae .n
        sub edi,256
.n:     inc bx
        test bl,3               ; (the table is on a multiple of 4)
        jnz .c
        mov eax,esi
        mov edx,1024
        mul edx
        div dword [chsum]
        add eax,edi
        cmp cl,[chbass]
        jne .nb
        add eax,205
.nb:    cmp eax,ebp
        jle .nx
        mov ebp,eax
        mov [chbest],cx
.nx:    inc cl
        cmp cl,12
        jb .t
        xor cl,cl
        inc ch
        cmp ch,8
        jb .t
        mov ax,[chbest]
        shl al,3
        add al,ah
        add al,2
        mov bl,al
.r:     mov al,bl
        pop ebp
        pop di
        pop si
        pop bx
        ret
        align 4
ctypes  db 0,4,7,255, 0,3,7,255, 0,4,7,10, 0,3,7,10, 0,4,7,11, 0,5,7,255, 0,3,6,255, 0,3,6,10
ctname  db 0,0,0,0,0,0, 'm',0,0,0,0,0, '7',0,0,0,0,0, 'm7',0,0,0,0, 'M7',0,0,0,0, 'sus4',0,0, 'dim',0,0,0, 'm7b5',0,0
nname   db 'C',0,0,'C#',0,'D',0,0,'D#',0,'E',0,0,'F',0,0,'F#',0,'G',0,0,'G#',0,'A',0,0,'A#',0,'B',0,0

; AX = bar, DX = half (0 / 1), EAX.. -> AL as above, kept in a table
chordat: push es
        push cs
        pop es
        push bx
        push ecx
        push edx
        push esi
        cmp ax,1023
        ja .no
        mov bx,ax
        add bx,bx
        add bx,dx
        mov si,bx
        mov al,[chc+si]
        or al,al
        jnz .r
        mov ax,si
        shr ax,1
        push si
        call bartick
        push eax
        call barof              ; EDX start, ECX length, BX halves
        pop eax
        pop si
        cmp bx,1
        je .1
        shr ecx,1
        test si,1
        jz .1
        add eax,ecx
.1:     call chord
        mov [chc+si],al
.r:     pop esi
        pop edx
        pop ecx
        pop bx
        pop es
        ret
.no:    mov al,1
        jmp .r
