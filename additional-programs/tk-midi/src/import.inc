; import.inc - the .mid at 20000 -> the tables of notes and controls
gb:     mov eax,[gp]            ; AL = byte at [gp]++ (0 after the end). Keeps the others
        inc dword [gp]
        cmp eax,[flen]
        jae .z
        push bx
        push es
        push di
        mov bx,ax
        and bx,4095
        shr eax,12
        mov di,cfile
        call cach
        mov al,[es:bx]
        pop di
        pop es
        pop bx
        ret
.z:     xor al,al
        ret
gvar:   push cx                 ; EAX = variable length number
        push edx
        xor edx,edx
        mov cx,4
.l:     call gb
        shl edx,7
        mov ah,al
        and al,7Fh
        or dl,al
        test ah,80h
        jz .e
        loop .l
.e:     mov eax,edx
        pop edx
        pop cx
        ret
gd:     push cx                 ; EAX = 4 bytes, high first
        push edx
        mov cx,4
.l:     call gb
        shl edx,8
        mov dl,al
        loop .l
        mov eax,edx
        pop edx
        pop cx
        ret

; a table above 1 MB, 4 KB of it at a time below: AX = block, DI = which table -> ES
cach:   push si
        push bx
        push ax
        mov bx,di
        mov si,ax
.m:     cmp si,[di]             ; place = block mod number of places
        jb .1
        sub si,[di]
        jmp .m
.1:     add si,si
        cmp [bx+si+8],ax
        jne .miss
.h:     mov ax,si
        shl ax,7
        add ax,[di+2]
        mov es,ax
        pop ax
        pop bx
        pop si
        ret
.miss:  push eax                ; (all of EAX: the callers keep numbers in it)
        mov [bx+si+8],ax
        push esi
        push edi
        push ecx
        push edx
        movzx ecx,ax
        shl ecx,12
        add ecx,[di+4]
        movzx eax,si
        shl eax,11
        movzx edx,word [di+2]
        shl edx,4
        add eax,edx
        mov esi,ecx
        mov edi,eax
        mov ecx,512
        call import.down
        pop edx
        pop ecx
        pop edi
        pop esi
        pop eax
        jmp .h
cinit:  push di                 ; nothing is below yet
        push cx
        push ax
        push es
        push cs
        pop es
        mov ax,0FFFFh
        mov di,cnote+8
        mov cx,38
        rep stosw
        mov di,cctl+8
        mov cx,6
        rep stosw
        mov di,cfile+8
        mov cx,38
        rep stosw
        pop es
        pop ax
        pop cx
        pop di
        ret
        align 4
cnote   dw 32,NSEG
        dd EXTN
        times 38 dw 0
cctl    dw 6,CSEG
        dd EXTC
        times 6 dw 0
cfile   dw 38,FILESEG
        dd EXTF
        times 38 dw 0
; EAX -> physical address EDI (above 1 MB)
extw:   pushf
        cli
        call unreal
        a32 mov [fs:edi],eax
        popf
        ret
extr:   pushf
        cli
        call unreal
        a32 mov eax,[fs:edi]
        popf
        ret

import: call cinit
        call clrsong
        call import1
        pushf
        call cinit
        popf
        ret
clrsong: xor eax,eax            ; everything of the song to its start values
        mov di,sv0
        mov cx,sv1-sv0
        rep stosb
        mov ax,WORK
        mov es,ax
        mov di,HIST
        mov cx,2048
        xor ax,ax
        rep stosw
        mov di,QU               ; open notes (number+1) of 16 x 128 keys
        mov cx,2048
        rep stosw
        push cs
        pop es
        mov di,kon              ; how often the same key is open again
        mov cx,512
        xor eax,eax
        rep stosd
        xor bx,bx
.iv:    mov si,bx               ; last value of each control
        shl si,4
        mov word [lastv+si],100
        mov word [lastv+si+2],127
        mov word [lastv+si+4],64
        mov byte [c_brng+bx],2
        mov byte [c_rpn+bx],7Fh
        inc bx
        cmp bx,16
        jb .iv
        mov byte [c_isdr+9],1
        mov di,c_ovr
        mov cx,16
        mov al,0FFh
        rep stosb
        ret
import1: mov dword [gp],0
        call gd
        cmp eax,4D546864h       ; MThd
        jne .bad
        call gd
        add eax,[gp]
        push eax
        add dword [gp],4        ; format, tracks
        call gb
        mov bh,al
        call gb
        mov bl,al
        test bh,80h
        jz .d
        mov al,bh               ; SMPTE: -fps, ticks : as 120 bpm
        neg al
        mul bl
        shr ax,1
        mov bx,ax
.d:     cmp bx,8
        jae .d1
        mov bx,96
.d1:    mov [divi],bx
        pop dword [gp]
.t:     mov eax,[gp]
        add eax,8
        cmp eax,[flen]
        ja .tb
        call gd
        mov ecx,eax
        call gd
        mov edx,[gp]
        add eax,edx             ; next chunk
        jc .tb
        cmp ecx,4D54726Bh       ; MTrk
        jne .n
        cmp word [ntrk],MAXTRK
        jae .n
        push eax
        mov bx,[ntrk]
        shl bx,2
        mov [t_end+bx],eax
        call gvar
        mov [t_next+bx],eax
        mov eax,[gp]
        mov [t_ptr+bx],eax
        mov byte [t_run+bx],0
        inc word [ntrk]
        pop eax
.n:     mov [gp],eax
        jmp .t
.bad:   stc
        ret
.tb:    cmp word [ntrk],0
        je .bad
        ; ---- all events in the order of time
.ev:    mov eax,0FFFFFFFFh
        xor bx,bx
        mov si,NONE
        mov cx,[ntrk]
.m:     cmp dword [t_ptr+bx],0
        je .m1
        cmp [t_next+bx],eax
        jae .m1
        mov eax,[t_next+bx]
        mov si,bx
.m1:    add bx,4
        loop .m
        cmp si,NONE
        je .fin
        mov bx,si
        cmp eax,0F00000h        ; (24 bits)
        ja .stop
        mov [itick],eax
.more:  mov eax,[t_ptr+bx]
        cmp eax,[t_end+bx]
        jae .stop
        mov [gp],eax
        call event
        jc .stop
        call gvar
        mov edx,[gp]
        mov [t_ptr+bx],edx
        add [t_next+bx],eax
        or eax,eax
        jz .more
        jmp .ev
.stop:  mov dword [t_ptr+bx],0
        jmp .ev
.fin:   xor bx,bx               ; close what is still open
.cl:    call closeall
        inc bx
        cmp bx,16
        jb .cl
        mov eax,[itick]
        inc eax
        mov [tend],eax
        cmp word [nn],0
        je .bad
        cmp word [ntm],0        ; no tempo at all: 120
        jne .t1
        mov dword [tm],0
        mov dword [tm+4],500000
        mov word [ntm],1
.t1:    cmp dword [tm],0        ; (the first one counts from 0)
        je .t2
        mov dword [tm],0
.t2:    cmp word [nts],0
        jne .t3
        call import.ts44
.t3:    cmp dword [ts],0
        je .t4
        mov dword [ts],0
.t4:    
.t5:    mov si,c_prog
        mov di,c_show
        mov cx,16
        rep movsb
        call timesx
        clc
        ret
import.down: shl ecx,3
.dl:    push ecx
        cmp ecx,2048
        jbe .d2
        mov ecx,2048
.d2:    mov edx,ecx
        shr ecx,2
        pushf
        cli
        call unreal
        cld
.d3:    a32 mov eax,[fs:esi]
        a32 mov [fs:edi],eax
        add esi,4
        add edi,4
        dec cx
        jnz .d3
        popf
        pop ecx
        sub ecx,edx
        jnz .dl
        ret
import.ts44: movzx eax,word [divi]
        shl eax,2
        mov dword [ts],0
        mov [ts+4],eax
        mov word [ts+10],2
        mov word [nts],1
        ret

event:  call gb                 ; BX = track*4. CF = 1: end of track
        cmp al,0FFh
        je .meta
        cmp al,0F0h
        jae .sysex
        test al,80h
        jz .run
        mov [t_run+bx],al
        call gb
        jmp short .d1
.run:   cmp byte [t_run+bx],0
        jne .d1
        stc
        ret
.d1:    mov cl,al               ; CL = data 1, CH = data 2
        and cl,7Fh
        xor ch,ch
        mov dl,[t_run+bx]
        mov dh,dl
        and dh,0F0h
        cmp dh,0C0h
        je .go
        cmp dh,0D0h
        je .go
        call gb
        and al,7Fh
        mov ch,al
.go:    push bx
        movzx bx,dl
        and bl,15
        call midi
        pop bx
        clc
        ret
.sysex: call gvar
        add [gp],eax
        clc
        ret
.meta:  call gb
        mov cl,al
        call gvar
        mov edx,[gp]
        add edx,eax
        push edx
        cmp cl,2Fh
        je .eot
        cmp cl,51h
        je .tempo
        cmp cl,58h
        jne .sk
        call gb                 ; time signature: n / 2^k
        movzx esi,al
        call gb
        mov cl,al
        and cl,7
        movzx eax,word [divi]
        shl eax,2
        imul eax,esi
        shr eax,cl
        cmp eax,16
        jb .sk
        call tsadd
        jmp short .sk
.tempo: xor eax,eax
        call gb
        movzx esi,al
        call gb
        shl esi,8
        movzx eax,al
        or esi,eax
        call gb
        shl esi,8
        movzx eax,al
        or eax,esi
        cmp eax,1000
        jb .sk
        call tmadd
.sk:    pop edx
        mov [gp],edx
        clc
        ret
.eot:   pop edx
        stc
        ret

tsadd:  push bx                 ; EAX = ticks of a bar, ESI = beats
        mov bx,[nts]
        or bx,bx
        jz .new
        imul di,bx,12
        cmp [ts+di-8],eax       ; the same as now
        je .r
        mov edx,[itick]
        cmp [ts+di-12],edx      ; two at one place: the later
        jne .new
        sub di,12
        jmp short .set
.new:   cmp bx,32
        jae .r
        imul di,bx,12
        inc word [nts]
.set:   mov [ts+di+4],eax
        mov edx,[itick]
        mov [ts+di],edx
        mov word [ts+di+10],1   ; chords: a whole bar, or two halves
        cmp si,4
        jb .r
        test si,1
        jnz .r
        mov word [ts+di+10],2
.r:     pop bx
        ret
tmadd:  push bx                 ; EAX = microseconds of a quarter
        mov bx,[ntm]
        or bx,bx
        jz .new
        imul di,bx,12
        cmp [tm+di-8],eax
        je .r
        mov edx,[itick]
        cmp [tm+di-12],edx
        jne .new
        sub di,12
        jmp short .set
.new:   cmp bx,MAXTM
        jae .r
        imul di,bx,12
        inc word [ntm]
.set:   mov [tm+di+4],eax
        mov edx,[itick]
        mov [tm+di],edx
.r:     pop bx
        ret

; BX = channel: close its open notes
closeall: xor cl,cl
.l:     push cx
        push bx
        shl bx,7
        add bl,cl
        mov byte [kon+bx],0
        pop bx
        call noff
        pop cx
        inc cl
        cmp cl,128
        jb .l
        ret
noff:   push es                 ; channel BX, key CL up at [itick]
        mov si,bx
        shl si,7
        movzx ax,cl
        add si,ax
        cmp byte [kon+si],0
        je .c
        dec byte [kon+si]
        pop es
        ret
.c:     call nclose
        pop es
        ret
nclose: mov ax,WORK             ; SI = channel*128 + key
        mov es,ax
        add si,si
        movzx edi,word [es:si+QU]
        mov word [es:si+QU],0
        shr si,1
        or di,di
        jz .r
        dec di
        lea edi,[EXTN+edi*8]
        call extr
        and eax,0FFFFFFh
        mov edx,[itick]
        sub edx,eax
        jnz .1
        inc edx
.1:     cmp edx,0FFFFh
        jbe .2
        mov edx,0FFFFh
.2:     add edi,4
        call extr
        mov ax,dx
        call extw
.r:     ret

; DH = status, BX = channel, CL CH = data
midi:   cmp dh,90h
        je .on
        cmp dh,80h
        je noff
        cmp dh,0B0h
        je .cc
        cmp dh,0C0h
        je .pg
        cmp dh,0E0h
        je .pb
        ret
.on:    or ch,ch
        jz noff
        cmp word [nn],MAXN
        jae .full
        push es
        mov si,bx
        shl si,7
        movzx ax,cl
        add si,ax
        mov ax,WORK
        mov es,ax
        add si,si
        cmp word [es:si+QU],0
        je .o1
        shr si,1                ; the same key is still open: this one ends it
        inc byte [kon+si]
        push cx
        call nclose
        pop cx
        add si,si
.o1:    inc word [es:si+HIST]
        movzx edi,word [nn]
        inc word [nn]
        mov ax,[nn]
        mov [es:si+QU],ax
        pop es
        lea edi,[EXTN+edi*8]
        mov eax,ebx             ; start | channel << 24
        and eax,15
        shl eax,24
        or eax,[itick]
        call extw
        movzx eax,cx            ; velocity, key, length 1
        shl eax,16
        inc ax
        add edi,4
        call extw
        add bx,bx
        inc word [c_cnt+bx]
        shr bx,1
        ret
.full:  mov byte [trunc],1
.r:     ret
.pg:    cmp byte [c_seen+bx],0
        jne .p1
        mov byte [c_seen+bx],1
        mov [c_first+bx],cl
        mov [c_prog+bx],cl
        push bx
        shl bx,4
        movzx ax,cl
        mov [lastv+bx+8],ax
        pop bx
        ret
.p1:    movzx ax,cl
        mov dl,4
        jmp ctladd
.pb:    movzx ax,ch
        shl ax,7
        or al,cl
        sub ax,8192
        movzx dx,byte [c_brng+bx]       ; -> 1/256 semitones
        imul dx
        mov cl,5
        shrd ax,dx,cl
        mov dl,5
        jmp ctladd
.cc:    movzx ax,ch
        mov dl,0
        cmp cl,7
        je ctladd
        inc dl
        cmp cl,11
        je ctladd
        inc dl
        cmp cl,10
        je ctladd
        inc dl
        cmp cl,64
        je .ped
        cmp cl,101
        je .rm
        cmp cl,100
        je .rl
        cmp cl,99
        je .nr
        cmp cl,98
        je .nr
        cmp cl,6
        je .data
        cmp cl,121
        je .rst
        cmp cl,0
        je .bank
        cmp cl,120
        jb .r
        cmp cl,122
        je .r
        jmp closeall
.ped:   shr ax,6
        jmp ctladd
.bank:  cmp ch,127              ; XG drums on another channel
        jne .r
        mov byte [c_isdr+bx],1
        ret
.nr:    mov byte [c_rpn+bx],7Fh
        ret
.rm:    or ch,ch
        jz .r
        mov byte [c_rpn+bx],7Fh
        ret
.rl:    mov [c_rpn+bx],ch
        ret
.data:  cmp byte [c_rpn+bx],0
        jne .r
        cmp ch,24
        ja .r
        mov [c_brng+bx],ch
        ret
.rst:   mov ax,127
        mov dl,1
        call ctladd
        xor ax,ax
        mov dl,5
        call ctladd
        xor ax,ax
        mov dl,3
; a control: BX = channel, DL = kind (0 volume 1 expression 2 pan 3 pedal 4 sound 5 bend), AX = value
ctladd: mov si,bx
        shl si,3
        movzx cx,dl
        add si,cx
        add si,si
        cmp [lastv+si],ax
        je .r
        cmp word [nc],MAXCTL
        jae .r
        push ax
        movzx eax,dl
        shl al,4
        or al,bl
        shl eax,24
        or eax,[itick]
        movzx edi,word [nc]
        inc word [nc]
        lea edi,[EXTC+edi*8]
        call extw
        movzx eax,word [lastv+si]
        shl eax,16
        pop ax
        mov [lastv+si],ax
        add edi,4
        jmp extw
.r:     ret

; the milliseconds at each tempo, the bar number at each time signature
timesx: mov cx,[ntm]
        mov si,tm
        xor eax,eax
.l:     mov [si+8],eax
        dec cx
        jz .b
        push eax
        mov eax,[si+12]
        call dms
        pop edx
        add eax,edx
        add si,12
        jmp .l
.b:     mov cx,[nts]
        mov si,ts
        mov word [si+8],0
.t:     dec cx
        jz .r
        mov eax,[si+12]
        sub eax,[si]
        xor edx,edx
        add eax,[si+4]
        dec eax
        div dword [si+4]
        add ax,[si+8]
        add si,12
        mov [si+8],ax
        jmp .t
.r:     mov eax,[tend]
        dec eax
        call barof
        inc ax
        mov [nbar],ax
        mov eax,[tend]
        call msof
        mov [msend],eax
        ret
dms:    push ebx                ; tick EAX, tempo entry SI -> EAX = ms since that entry
        sub eax,[si]
        mul dword [si+4]
        movzx ebx,word [divi]
        imul ebx,ebx,1000
        cmp edx,ebx
        jae .x
        div ebx
        pop ebx
        ret
.x:     xor eax,eax
        pop ebx
        ret
msof:   push si                 ; EAX tick -> EAX ms
        push cx
        push edx
        mov cx,[ntm]
        imul si,cx,12
        add si,tm
.l:     sub si,12
        cmp eax,[si]
        jae .f
        loop .l
        add si,12
.f:     call dms
        add eax,[si+8]
        pop edx
        pop cx
        pop si
        ret
; EAX tick -> EAX bar (0..), EDX its first tick, ECX its length, BX chords in it
barof:  push si
        mov cx,[nts]
        imul si,cx,12
        add si,ts
.l:     sub si,12
        cmp eax,[si]
        jae .f
        loop .l
        add si,12
.f:     push eax
        sub eax,[si]
        mov ecx,[si+4]
        xor edx,edx
        div ecx
        neg edx
        pop ebx
        add edx,ebx
        movzx ebx,word [si+8]
        add eax,ebx
        mov bx,[si+10]
        pop si
        ret
; AX bar -> EAX its first tick (the end of the song after the last bar)
bartick: push si
        push cx
        push edx
        mov cx,[nts]
        imul si,cx,12
        add si,ts
.l:     sub si,12
        cmp ax,[si+8]
        jae .f
        loop .l
        add si,12
.f:     sub ax,[si+8]
        movzx eax,ax
        mul dword [si+4]
        add eax,[si]
        pop edx
        pop cx
        pop si
        ret
