; seq.inc - the table of notes: play it (both ways), jump, change it
nptr:   push ax                 ; BX = number of a note -> ES:DI
        mov ax,bx
        shr ax,9
        mov di,cnote
        call cach
        mov di,bx
        and di,511
        shl di,3
        pop ax
        ret
lower:  push cx                 ; EAX = tick -> BX = the first note that starts there or later
        push dx
        push es
        push di
        push esi
        xor cx,cx
        mov dx,[nn]
.l:     cmp cx,dx
        jae .e
        mov bx,cx
        add bx,dx
        shr bx,1
        call nptr
        mov esi,[es:di]
        and esi,0FFFFFFh
        cmp esi,eax
        jb .up
        mov dx,bx
        jmp .l
.up:    lea cx,[bx+1]
        jmp .l
.e:     mov bx,cx
        pop esi
        pop di
        pop es
        pop dx
        pop cx
        ret

tempo:  push ebx                ; EAX = microseconds of a quarter -> ticks of one block, 16.16
        push edx
        mov [usq],eax
        mov ebx,eax
        movzx eax,word [divi]
        mov edx,87381333        ; 64e6 / 48000 * 65536
        mul edx
        cmp edx,ebx
        jae .r
        div ebx
        mov [tstep],eax
        call eff
.r:     pop edx
        pop ebx
        ret
eff:    push edx
        push ebx
        mov eax,[tstep]         ; x speed / 10000
        movzx edx,word [speed]
        mul edx
        mov ebx,10000
        div ebx
        mov [teff],eax
        pop ebx
        pop edx
        ret
tempoat: push si                ; the tempo at [curt]
        push cx
        mov cx,[ntm]
        imul si,cx,12
        add si,tm
        mov eax,[curt]
.l:     sub si,12
        cmp eax,[si]
        jae .f
        loop .l
        add si,12
.f:     mov eax,[si+4]
        cmp eax,[usq]
        je .r
        call tempo
.r:     pop cx
        pop si
        ret

; control BX: AL = 1 use the value before it
ctlget: push ax                 ; -> EAX = dword 0, DX = value, ES destroyed
        push di
        mov ax,bx
        shr ax,9
        mov di,cctl
        call cach
        pop di
        pop ax
        mov si,bx
        and si,511
        shl si,3
        mov dx,[es:si+4]
        or al,al
        jz .1
        mov dx,[es:si+6]
.1:     mov eax,[es:si]
        ret
ctldo:  push bx                 ; EAX = dword 0, DX = value
        shr eax,24
        mov bl,al
        and bx,15
        shr al,4
        jz .vol
        dec al
        jz .exp
        dec al
        jz .pan
        dec al
        jz .ped
        dec al
        jz .prg
        add bx,bx
        mov [c_bend+bx],dx
        jmp short .r
.vol:   mov [c_vol+bx],dl
        call chgain
        jmp short .r
.exp:   mov [c_exp+bx],dl
        call chgain
        jmp short .r
.pan:   mov [c_pan+bx],dl
        jmp short .r
.prg:   cmp byte [c_ovr+bx],0FFh        ; (not when another sound was chosen)
        jne .r
        mov [c_prog+bx],dl
        jmp short .r
.ped:   mov [c_ped+bx],dl
        or dl,dl
        jnz .r
        mov di,vox
        mov si,NVOX
.pl:    cmp [di+VX.ch],bl
        jne .pn
        cmp byte [di+VX.held],0
        je .pn
        mov byte [di+VX.held],0
        cmp byte [di+VX.on],0
        je .pn
        mov byte [di+VX.on],3
.pn:    add di,VX_size
        dec si
        jnz .pl
.r:     pop bx
        ret
chgain: push cx                 ; c_gain = (vol/127)^2 (exp/127)^2, 14 bits. BX = channel
        push dx
        movzx eax,byte [c_vol+bx]
        imul eax,eax
        movzx edx,byte [c_exp+bx]
        imul edx,edx
        imul eax,edx
        shr eax,14
        push bx
        add bx,bx
        mov [c_gain+bx],ax
        pop bx
        pop dx
        pop cx
        ret

; one block of time. CF = 1: the end (or, backwards, the start) is reached
seq:    inc dword [blocks]
        call tempoat
        mov eax,[teff]
        movzx edx,ax
        shr eax,16
        cmp byte [rev],0
        jne seqrev
        add [curf],dx
        adc [curt],eax
        mov ebp,[curt]          ; EBP = now
.c:     mov bx,[pc_]            ; controls
        cmp bx,[nc]
        jae .o
        xor al,al
        call ctlget
        mov ecx,eax
        and ecx,0FFFFFFh
        cmp ecx,ebp
        ja .o
        call ctldo
        inc word [pc_]
        jmp .c
.o:     xor si,si               ; notes that end
.o1:    cmp si,[nact]
        jae .n
        mov di,si
        shl di,3
        cmp [act+di],ebp
        ja .o2
        call actoff
        jmp .o1
.o2:    inc si
        jmp .o1
.n:     mov bx,[pn]             ; notes that start
        cmp bx,[nn]
        jae .e
        call nptr
        mov eax,[es:di]
        mov ecx,eax
        and eax,0FFFFFFh
        cmp eax,ebp
        ja .e
        inc word [pn]
        movzx edx,word [es:di+4]
        add edx,eax
        mov ax,[es:di+6]
        call acton
        jmp .n
.e:     push cs
        pop es
        cmp ebp,[tend]
        cmc                     ; CF = 1: at the end
        ret
seqrev: mov esi,[curt]          ; ESI = before, EBP = now
        sub [curf],dx
        sbb [curt],eax
        mov ebp,[curt]
        jnc .p
        xor ebp,ebp
        mov [curt],ebp
.p:     push esi
.c:     mov bx,[pc_]
        or bx,bx
        jz .o
        dec bx
        mov al,1
        call ctlget
        mov ecx,eax
        and ecx,0FFFFFFh
        cmp ecx,ebp
        jbe .o
        call ctldo
        dec word [pc_]
        jmp .c
.o:     xor si,si
.o1:    cmp si,[nact]           ; backwards a note ends where it starts
        jae .n
        mov di,si
        shl di,3
        cmp [act+di],ebp
        jb .o2
        call actoff
        jmp .o1
.o2:    inc si
        jmp .o1
.n:     pop esi
        movzx eax,word [divi]   ; look at the notes that start at most 16 quarters before
        shl eax,4
        neg eax
        add eax,ebp
        jns .n0
        xor eax,eax
.n0:    mov [rlow],eax
        mov bx,[pn]             ; (the first note that starts at ESI or later)
.nl:    or bx,bx
        jz .e
        dec bx
        call nptr
        mov eax,[es:di]
        mov ecx,eax
        and eax,0FFFFFFh
        cmp eax,ebp
        jb .in
        mov [pn],bx             ; it starts in this block or later: done with it
.in:    cmp eax,[rlow]
        jb .e
        movzx edx,word [es:di+4]
        add edx,eax
        cmp edx,ebp
        jbe .nl
        cmp edx,esi
        ja .nl
        mov edx,eax             ; to be let go at its start
        mov ax,[es:di+6]
        push bx
        push esi
        call acton
        pop esi
        pop bx
        jmp .nl
.e:     push cs
        pop es
        cmp ebp,1               ; CF = 1: at 0
        ret

; a note: ECX = dword 0, AL key AH velocity, EDX = tick where it ends
acton:  push es
        push cs
        pop es
        shr ecx,24
        and cx,15
        mov bx,cx
        mov cx,ax               ; CL key CH velocity
        mov si,[nact]
        cmp si,MAXACT
        jae .x
        inc word [nact]
        shl si,3
        mov [act+si],edx
        mov [act+si+4],cx
        mov [act+si+6],bl
        mov byte [act+si+7],0
        cmp bl,[spkch]
        jne .1
        mov byte [spkgap],5     ; (PC speaker: a short gap, so that repeated notes are heard)
.1:     call sound
.x:     pop es
        ret
; BX channel, CL key, CH velocity: sound + lamps
sound:  push ebp
        call .s
        pop ebp
        ret
.s:     mov al,ch               ; for the screen: velocity x volume
        mul byte [c_vol+bx]
        shr ax,7
        mov ah,128              ; (livelier)
        sub ah,al
        shr ah,1
        add al,ah
        call qput
        cmp byte [spk],0
        jne .r
        cmp byte [c_isdr+bx],0
        jne drumon
        jmp noteon
.r:     ret
actoff: push si                 ; SI = number in the list
        push es
        push cs
        pop es
        shl si,3
        movzx bx,byte [act+si+6]
        mov cx,[act+si+4]
        dec word [nact]         ; the last one takes its place
        mov di,[nact]
        shl di,3
        mov eax,[act+di]
        mov [act+si],eax
        mov eax,[act+di+4]
        mov [act+si+4],eax
        xor al,al
        call qput
        cmp byte [c_isdr+bx],0
        jne .r
        call noteoff
.r:     pop es
        pop si
        ret
qput:   push es                 ; event for the screen: AL = 0 off, 1-128 level, FF all off
        push di
        push dx
        mov di,WORK
        mov es,di
        mov di,[qw]
        mov dx,[wclk]
        mov [es:di+QU],dx
        mov [es:di+QU+2],bl
        mov [es:di+QU+3],cl
        mov [es:di+QU+4],al
        add di,8
        and di,1FFFh
        mov [qw],di
        pop dx
        pop di
        pop es
        ret

quiet:  mov word [nact],0       ; all notes let go
        mov byte [pvcnt],0
        mov di,vox
        mov cx,NVOX
.l:     cmp byte [di+VX.on],0
        je .n
        mov byte [di+VX.on],3
.n:     add di,VX_size
        loop .l
        ret

; jump to tick EAX: controls as they are there, sound ready at once
seek:   push es
        push eax
        call facall
        pop eax
        cmp eax,[tend]
        jbe .1
        mov eax,[tend]
.1:     mov [curt],eax
        mov word [curf],0
        call quiet
        push cs
        pop es
        call koff
        mov ax,[qw]
        mov [qr],ax
        mov eax,[curt]
        call lower
        mov [pn],bx
        xor bx,bx
.c:     mov byte [c_vol+bx],100
        mov byte [c_exp+bx],127
        mov byte [c_pan+bx],64
        call effprog
        mov [c_prog+bx],al
        mov byte [c_ped+bx],0
        add bx,bx
        mov word [c_bend+bx],0
        shr bx,1
        call chgain
        inc bx
        cmp bx,16
        jb .c
        xor bx,bx
.k:     cmp bx,[nc]
        jae .ke
        xor al,al
        call ctlget
        mov ecx,eax
        and ecx,0FFFFFFh
        cmp ecx,[curt]
        jae .ke
        call ctldo
        inc bx
        jmp .k
.ke:    mov [pc_],bx
        push cs
        pop es
        mov dword [usq],0
        call tempoat
        mov di,tlog             ; the picture is there at once, too
        mov cx,256
        mov eax,[curt]
        rep stosd
        cmp byte [spk],0
        jne .r
        call lpib               ; throw away what was made ahead
        add ax,3072
        and ax,0FF00h
        mov dx,[wpos]
        sub dx,ax
        cmp dx,LEAD+4096
        ja .r
        mov [wpos],ax
        mov word [ready],3072
.r:     mov byte [force],1
        pop es
        ret

; where the loudspeaker is now -> EAX tick
now:    push bx
        mov bx,[ready]
        shr bx,8
        neg bx
        add bx,[wclk]
        and bx,255
        shl bx,2
        mov eax,[tlog+bx]
        pop bx
        ret

