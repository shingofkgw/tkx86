; pack.inc - a song in a drawer: P, 65,024 bytes at most
;   0-255 a small program that says what this is, 256 "TK-MIDI" 1, 264 size, 272 six packed parts:
;   head, then for each channel: steps in time, keys, velocities, lengths; controls
;   part: word length, then a flag byte for 8 items (bit = 1: word (distance-1)<<4 | length-3, 15 = one more byte)
RAWS    equ 3600h               ; a part before it is packed (64 KB: the upper cache blocks)
OUTS    equ 7000h               ; the drawer (the sound ring: the sound is off)
OUTMAX  equ 65024
LZH     equ SCN                 ; last place of each hash, place before
LZP     equ SCT
EXTA    equ EXTF                ; notes, controls channel by channel
EXTB    equ EXTF+3C000h
HSIZE   equ 20+32+64
%macro GSON 0
        cli
        push ax
        mov ax,RAWS
        mov gs,ax
        pop ax
%endmacro
putr:   push si                 ; AL -> raw
        mov si,[rp]
        GSON
        mov [gs:si],al
        sti
        inc word [rp]
        cmp word [rp],65500
        jb .r
        mov byte [rovf],1
        mov word [rp],65400
.r:     pop si
        ret
putv:   push ecx                ; EAX -> 7 bits a byte, high first
        xor cx,cx
.l:     mov ch,al
        and ch,7Fh
        push cx
        inc cl
        shr eax,7
        jnz .l
        mov ch,cl
.o:     pop ax
        mov al,ah
        cmp ch,1
        je .z
        or al,80h
.z:     call putr
        dec ch
        jnz .o
        pop ecx
        ret
getr:   push si                 ; raw -> AL (0 behind the end)
        mov si,[rp]
        xor al,al
        cmp si,[rlen]
        jae .r
        GSON
        mov al,[gs:si]
        sti
        inc word [rp]
.r:     pop si
        ret
getv:   push edx
        xor edx,edx
.l:     call getr
        shl edx,7
        mov ah,al
        and al,7Fh
        or dl,al
        test ah,80h
        jnz .l
        mov eax,edx
        pop edx
        ret

; part CL (1-4) of the notes -> raw
mknote: mov word [rp],0
        mov [pk],cl
        mov byte [pch],0
.c:     movzx bx,byte [pch]
        add bx,bx
        cmp word [c_cnt+bx],0
        je .cn
        mov dword [pt],0
        xor bx,bx
.n:     call nptr
        mov eax,[es:di]
        mov edx,[es:di+4]
        mov ecx,eax
        shr ecx,24
        cmp cl,[pch]
        jne .nn
        mov cl,[pk]
        cmp cl,2
        jb .t
        je .key
        cmp cl,3
        je .vel
        movzx eax,dx
        call roundq
        or eax,eax
        jnz .v
        inc ax
.v:     call putv
        jmp short .nn
.t:     and eax,0FFFFFFh
        call roundq
        mov ecx,eax
        sub eax,[pt]
        mov [pt],ecx
        jmp .v
.key:   shr edx,16
        mov al,dl
        jmp short .b
.vel:   shr edx,24
        mov al,dl
        mov cl,[pvs]
        shr al,cl
.b:     call putr
.nn:    inc bx
        cmp bx,[nn]
        jb .n
.cn:    inc byte [pch]
        cmp byte [pch],16
        jb .c
        push cs
        pop es
        ret
roundq: push edx                ; EAX -> nearest EAX / q
        push ecx
        movzx ecx,word [pq]
        mov edx,ecx
        shr edx,1
        add eax,edx
        xor edx,edx
        div ecx
        pop ecx
        pop edx
        ret
mkctl:  mov word [rp],0
        mov byte [pch],0
.c:     mov dword [pt],0
        xor bx,bx
.n:     cmp bx,[nc]
        jae .cn
        xor al,al
        call ctlget
        mov ecx,eax
        shr ecx,24
        mov ch,cl
        and cl,15
        cmp cl,[pch]
        jne .nn
        push eax
        mov al,ch
        shr al,4
        call putr
        cmp al,4                ; a sound: the chosen one all the way
        jne .ns
        push bx
        movzx bx,byte [pch]
        cmp byte [c_ovr+bx],0FFh
        je .ns1
        movzx dx,byte [c_ovr+bx]
.ns1:   pop bx
.ns:    pop eax
        and eax,0FFFFFFh
        call roundq
        mov ecx,eax
        sub eax,[pt]
        mov [pt],ecx
        call putv
        movsx eax,dx
        mov ecx,eax
        sar ecx,31
        add eax,eax
        xor eax,ecx
        call putv
.nn:    inc bx
        jmp .n
.cn:    inc byte [pch]
        cmp byte [pch],16
        jb .c
        push cs
        pop es
        ret
mkhead: mov ax,RAWS
        mov es,ax
        xor di,di
        mov si,nn               ; nn nc ntm nts
        mov cx,4
        rep movsw
        mov ax,[divi]
        stosw
        mov eax,[tend]
        stosd
        mov ax,[pq]
        stosw
        movzx eax,byte [pvs]
        stosd
        mov si,c_isdr
        mov cx,16
        rep movsb
        xor bx,bx
.fp:    call effprog
        stosb
        inc bx
        cmp bx,16
        jb .fp
        mov si,c_cnt
        mov cx,16
        rep movsw
        push di
        xor ax,ax
        mov cx,16
        rep stosw
        pop di
        xor bx,bx               ; controls of each channel
.n:     cmp bx,[nc]
        jae .e
        xor al,al
        call ctlget
        shr eax,24
        and ax,15
        mov si,ax
        add si,si
        add si,di
        GSON
        inc word [gs:si]
        sti
        inc bx
        jmp .n
.e:     add di,32
        mov ax,RAWS
        mov es,ax
        imul cx,[ntm],12
        mov si,tm
        rep movsb
        imul cx,[nts],12
        mov si,ts
        rep movsb
        mov [rp],di
        push cs
        pop es
        ret

; raw, [rp] bytes -> packed at OUTS:[outp]. CF = 1: no room
hash:   mov al,[gs:si+2]        ; SI -> DI = 2 * hash
        mov ah,0
        shl ax,4
        xor al,[gs:si+1]
        shl ax,3
        xor al,[gs:si]
        and ax,4095
        mov di,ax
        add di,di
        ret
lzenc:  mov ax,LZH
        mov es,ax
        xor di,di
        xor ax,ax
        mov cx,4096
        rep stosw
        mov ax,OUTS
        mov es,ax
        mov di,[outp]
        mov ax,[rp]
        mov [rlen],ax
        stosw
        mov [outp],di
        mov word [ipos],0
        mov byte [fbit],0
.next:  sti
        nop
        GSON
        mov si,[ipos]
        cmp si,[rlen]
        jae .done
        cmp word [outp],OUTMAX-8
        jae .full
        cmp byte [fbit],0
        jne .f
        mov di,[outp]
        mov ax,OUTS
        mov es,ax
        mov byte [es:di],0
        mov [flagp],di
        inc word [outp]
        mov byte [fbit],1
.f:     mov word [best],0
        mov ax,[rlen]
        sub ax,si
        cmp ax,3
        jb .lit
        cmp ax,273
        jbe .m1
        mov ax,273
.m1:    mov [lmax],ax
        call hash
        mov ax,LZH
        mov es,ax
        mov cx,[es:di]
        mov ax,LZP
        mov es,ax
        mov byte [chain],32
.c:     jcxz .ce
        dec cx
        mov dx,si
        sub dx,cx               ; distance
        cmp dx,4095
        ja .ce
        mov di,cx
        xor bx,bx
.k:     mov al,[gs:di]
        cmp al,[gs:si+bx]
        jne .ke
        inc di
        inc bx
        cmp bx,[lmax]
        jb .k
.ke:    cmp bx,[best]
        jbe .c1
        mov [best],bx
        mov [boff],dx
        cmp bx,[lmax]
        jae .ce
.c1:    mov di,cx
        and di,4095
        add di,di
        mov cx,[es:di]
        dec byte [chain]
        jnz .c
.ce:    cmp word [best],3
        jb .lit
        mov ax,OUTS
        mov es,ax
        mov di,[flagp]
        mov al,[fbit]
        or [es:di],al
        mov di,[outp]
        mov ax,[boff]
        dec ax
        shl ax,4
        mov dx,[best]
        sub dx,3
        cmp dx,15
        jb .s
        or al,15
        stosw
        mov ax,dx
        sub ax,15
        stosb
        jmp short .so
.s:     or al,dl
        stosw
.so:    mov [outp],di
        mov cx,[best]
        jmp short .ins
.lit:   mov ax,OUTS
        mov es,ax
        mov di,[outp]
        mov al,[gs:si]
        stosb
        mov [outp],di
        mov cx,1
.ins:   shl byte [fbit],1
        mov dx,[rlen]
        sub dx,si               ; what is left
.i:     cmp dx,3
        jb .i1
        call hash
        mov ax,LZH
        mov es,ax
        mov bx,[es:di]
        lea ax,[si+1]
        mov [es:di],ax
        mov ax,LZP
        mov es,ax
        mov di,si
        and di,4095
        add di,di
        mov [es:di],bx
.i1:    inc si
        dec dx
        loop .i
        mov [ipos],si
        jmp .next
.full:  sti
        push cs
        pop es
        stc
        ret
.done:  sti
        push cs
        pop es
        clc
        ret
; packed at OUTS:[outp] -> raw, [rlen]. CF = 1: broken
lzdec:  mov ax,OUTS
        mov es,ax
        mov si,[outp]
        mov ax,[es:si]
        mov [rlen],ax
        add si,2
        xor di,di
        mov word [rp],0
        mov ch,0                ; CL flags, CH how many
.n:     sti
        nop
        GSON
        cmp di,[rlen]
        jae .ok
        cmp si,OUTMAX
        jae .bad
        or ch,ch
        jnz .f
        mov cl,[es:si]
        inc si
        mov ch,8
.f:     dec ch
        shr cl,1
        jc .m
        mov al,[es:si]
        inc si
        mov [gs:di],al
        inc di
        jmp .n
.m:     mov bx,[es:si]
        add si,2
        mov dx,bx
        and dx,15
        cmp dx,15
        jne .s
        mov al,[es:si]
        inc si
        mov ah,0
        add dx,ax
.s:     add dx,3
        shr bx,4
        inc bx
        cmp bx,di
        ja .bad
        neg bx
        add bx,di               ; from there
        mov ax,di
        add ax,dx
        jc .bad
        cmp ax,[rlen]
        ja .bad
.c:     mov al,[gs:bx]
        mov [gs:di],al
        inc bx
        inc di
        dec dx
        jnz .c
        jmp .n
.ok:    sti
        mov [outp],si
        push cs
        pop es
        clc
        ret
.bad:   sti
        push cs
        pop es
        stc
        ret

; the song -> OUTS, [outp] = size. CF = 1: too big
pack:   mov ax,RAWS
        mov gs,ax
        mov word [cnote],22     ; less cache: the rest is for the parts
        call cinit
        mov byte [ptier],0
        mov word [pq],1
        mov byte [pvs],0
.try:   mov ax,OUTS
        mov es,ax
        xor di,di
        mov si,stub
        mov cx,272/2
        rep movsw
        push cs
        pop es
        mov word [outp],272
        mov byte [rovf],0
        call mkhead
        call lzenc
        jc .big
        mov cl,1
.p:     push cx
        call mknote
        cmp byte [rovf],0
        jne .p1
        call lzenc
        jmp short .p2
.p1:    stc
.p2:    pop cx
        jc .big
        inc cl
        cmp cl,5
        jb .p
        call mkctl
        cmp byte [rovf],0
        jne .big
        call lzenc
        jc .big
        mov ax,OUTS
        mov es,ax
        mov ax,[outp]
        mov [es:264],ax
        push cs
        pop es
        clc
        jmp short .r
.big:   inc byte [ptier]        ; does not fit: rounder numbers
        mov cl,48
        mov byte [pvs],2
        cmp byte [ptier],1
        je .q
        mov cl,24
        mov byte [pvs],3
        cmp byte [ptier],2
        je .q
        stc
        jmp short .r
.q:     mov ax,[divi]
        xor dx,dx
        mov ch,0
        div cx
        or ax,ax
        jnz .q1
        inc ax
.q1:    mov [pq],ax
        jmp .try
.r:     pushf
        mov word [cnote],32
        call cinit
        popf
        ret

; OUTS -> the song. CF = 1: broken
unpack: mov ax,RAWS
        mov gs,ax
        call clrsong
        mov word [outp],272
        call lzdec
        jc .bad
        cmp word [rlen],HSIZE
        jb .bad
        xor si,si
        mov di,nn               ; nn nc ntm nts
        mov cx,8
        call gcopy
        mov di,divi
        mov cx,2
        call gcopy
        mov di,tend
        mov cx,4
        call gcopy
        mov di,pq
        mov cx,2
        call gcopy
        mov di,pvs
        mov cx,1
        call gcopy
        add si,3
        mov di,c_isdr
        mov cx,16
        call gcopy
        mov di,c_first
        mov cx,16
        call gcopy
        mov di,c_cnt
        mov cx,32
        call gcopy
        mov di,nct
        mov cx,32
        call gcopy
        mov ax,[nn]
        dec ax
        cmp ax,MAXN
        jae .bad
        cmp word [nc],MAXCTL
        ja .bad
        mov ax,[ntm]
        dec ax
        cmp ax,MAXTM
        jae .bad
        mov ax,[nts]
        dec ax
        cmp ax,32
        jae .bad
        cmp word [divi],8
        jb .bad
        cmp word [pq],0
        je .bad
        cmp byte [pvs],3
        ja .bad
        xor bx,bx               ; the sums must be right
        xor eax,eax
        xor edx,edx
.s:     movzx ecx,word [c_cnt+bx]
        add eax,ecx
        movzx ecx,word [nct+bx]
        add edx,ecx
        add bx,2
        cmp bx,32
        jb .s
        movzx ecx,word [nn]
        cmp eax,ecx
        jne .bad
        movzx ecx,word [nc]
        cmp edx,ecx
        jne .bad
        mov di,tm
        imul cx,[ntm],12
        call gcopy
        mov di,ts
        imul cx,[nts],12
        call gcopy
        mov cl,1
.p:     push cx
        call lzdec
        pop cx
        jc .bad
        mov [pk],cl
        push cx
        call rdnote
        pop cx
        inc cl
        cmp cl,5
        jb .p
        call lzdec
        jc .bad
        call rdctl
        mov esi,EXTA
        mov edi,EXTN
        mov bx,c_cnt
        mov ax,[nn]
        call merge
        mov esi,EXTB
        mov edi,EXTC
        mov bx,nct
        mov ax,[nc]
        call merge
        mov si,c_first
        mov di,c_prog
        mov cx,16
        rep movsb
        mov si,c_first
        mov di,c_show
        mov cx,16
        rep movsb
        call cinit
        call timesx
        clc
        ret
.bad:   stc
        ret
gcopy:  GSON
.l:     mov al,[gs:si]
        inc si
        stosb
        loop .l
        sti
        ret
; part [pk] of the notes: raw -> EXTA
rdnote: mov edi,EXTA
        xor bx,bx               ; channel * 2
.c:     mov cx,[c_cnt+bx]
        mov dword [pt],0
        or cx,cx
        jz .cn
.n:     mov al,[pk]
        cmp al,2
        jb .t
        je .key
        cmp al,3
        je .vel
        call getv
        movzx edx,word [pq]
        mul edx
        cmp eax,0FFFFh
        jbe .l1
        mov eax,0FFFFh
.l1:    mov edx,eax
        jmp short .or
.vel:   call getr
        push cx
        mov cl,[pvs]
        shl al,cl
        mov ah,1
        shl ah,cl
        shr ah,1
        add al,ah
        pop cx
        jnz .v1
        inc al
.v1:    and al,7Fh
        movzx edx,al
        shl edx,24
.or:    add edi,4
        call extr
        or eax,edx
        call extw
        sub edi,4
        jmp short .nn
.key:   call getr
        and eax,7Fh
        mov si,ax               ; how often each key
        push es
        push bx
        mov dx,WORK
        mov es,dx
        shl bx,7
        add si,si
        inc word [es:bx+si+HIST]
        pop bx
        pop es
        shl eax,16
        add edi,4
        call extw
        sub edi,4
        jmp short .nn
.t:     call getv
        add [pt],eax
        mov eax,[pt]
        movzx edx,word [pq]
        mul edx
        and eax,0FFFFFFh
        movzx edx,bx
        shl edx,23
        or eax,edx
        call extw
.nn:    add edi,8
        dec cx
        jnz .n
.cn:    add bx,2
        cmp bx,32
        jb .c
        ret
rdctl:  mov edi,EXTB
        xor bx,bx
.c:     mov cx,[nct+bx]
        mov dword [pt],0
        or cx,cx
        jz .cn
        push bx                 ; the first sound of the channel is no control
        shr bx,1
        movzx ax,byte [c_first+bx]
        shl bx,4
        mov [lastv+bx+8],ax
        pop bx
.n:     call getr
        and al,7
        mov [pk],al
        call getv
        add [pt],eax
        mov eax,[pt]
        movzx edx,word [pq]
        mul edx
        and eax,0FFFFFFh
        movzx edx,byte [pk]
        shl edx,28
        or eax,edx
        movzx edx,bx
        shl edx,23
        or eax,edx
        call extw
        call getv
        mov edx,eax
        shr eax,1
        and edx,1
        neg edx
        xor edx,eax             ; DX = value
        mov si,bx
        shl si,2
        movzx ax,byte [pk]
        add si,ax
        add si,si
        mov ax,[lastv+si]
        shl eax,16
        mov ax,dx
        mov [lastv+si],dx
        add edi,4
        call extw
        add edi,4
        dec cx
        jnz .n
.cn:    add bx,2
        cmp bx,32
        jb .c
        ret
; 16 lists behind each other at ESI (counts at BX) -> one list at EDI in the order of time, AX of them
merge:  mov [mtot],ax
        mov [mdst],edi
        xor di,di
.i:     mov ax,[bx]
        mov [mrem+di],ax
        movzx eax,ax
        push bx
        mov bx,di
        mov [msrc+bx+di],esi
        pop bx
        lea esi,[esi+eax*8]
        call .head
        add bx,2
        add di,2
        cmp di,32
        jb .i
.n:     cmp word [mtot],0
        je .r
        dec word [mtot]
        mov eax,[mt]
        xor bx,bx               ; BX = list * 4
        xor si,si
.m:     add si,4
        cmp si,64
        jae .f
        cmp [mt+si],eax
        jae .m
        mov eax,[mt+si]
        mov bx,si
        jmp .m
.f:     mov edi,[msrc+bx]
        call extr
        mov edx,eax
        add edi,4
        call extr
        mov edi,[mdst]
        xchg eax,edx
        call extw
        mov eax,edx
        add edi,4
        call extw
        add edi,4
        mov [mdst],edi
        add dword [msrc+bx],8
        mov di,bx
        shr di,1
        dec word [mrem+di]
        call .head
        jmp .n
.r:     ret
.head:  push bx                 ; time of the next one of list DI / 2
        mov bx,di
        add bx,bx
        mov eax,0FFFFFFFFh
        cmp word [mrem+di],0
        je .h
        push edi
        mov edi,[msrc+bx]
        call extr
        pop edi
        and eax,0FFFFFFh
.h:     mov [mt+bx],eax
        pop bx
        ret

        align 2
stub:   db 0Eh,1Fh              ; push cs, pop ds
        db 0BEh                 ; mov si,text
        dw .m-stub
.l:     lodsb
        or al,al
        jz .k
        mov ah,0Eh
        mov bx,7
        int 10h
        jmp short .l
.k:     xor ah,ah
        int 16h
        int 20h
.m:     db 13,10,' This is a song of TK-MIDI. It is Data, not a program.',13,10
        db ' Open it in TK-MIDI: [F9] Load, Drawer.',13,10,13,10,' Press any key.',0
        times 256-($-stub) db 0
magic:  db 'TK-MIDI',1
        times 272-($-stub) db 0
