; draw.inc - the pictures of the player and the editor
font:   mov ax,3
        int 10h
        mov ax,1003h            ; bright backgrounds
        xor bx,bx
        int 10h
        mov ax,1010h            ; colour 6: orange, colour 5: very dark grey (rows of the black keys)
        mov bx,14h
        mov dh,63
        mov cx,2200h
        int 10h
        mov ax,1010h
        mov bx,5
        mov dh,7
        mov cx,080Ah
        int 10h
        call glyphs1
        mov ah,1
        mov cx,2607h
        int 10h
        call fontcopy
        mov ax,WORK             ; nothing of the picture is on the screen yet
        mov es,ax
        mov di,1000h
        mov cx,2000
        mov ax,0FFFFh
        rep stosw
        push cs
        pop es
        ret

; events whose sound has come out of the speaker by now
events: mov dx,[ready]
        shr dx,8
        neg dx
        add dx,[wclk]           ; DX = the block that sounds now
        mov ax,WORK
        mov es,ax
.l:     mov di,[qr]
        cmp di,[qw]
        je .r
        mov ax,dx
        sub ax,[es:di+QU]
        js .r
        movzx bx,byte [es:di+QU+2]
        movzx si,byte [es:di+QU+3]
        mov al,[es:di+QU+4]
        add di,8
        and di,1FFFh
        mov [qr],di
        mov di,bx
        shl di,7
        cmp al,0FFh
        je .all
        or al,al
        jz .off
        cmp al,[c_lvl+bx]
        jbe .o1
        mov [c_lvl+bx],al
.o1:    add di,si
        mov byte [kon+di],3
        cmp byte [c_isdr+bx],0
        je .l
        movzx bx,byte [padof+si]
        mov byte [padlit+bx],2
        jmp .l
.off:   add di,si
        and byte [kon+di],2
        jmp .l
.all:   mov cx,128
.a:     mov byte [kon+di],0
        inc di
        loop .a
        jmp .l
.r:     push cs
        pop es
        ret

at_:    push ax                 ; DH row DL column -> ES:DI in the picture
        mov ax,WORK
        mov es,ax
        mov al,80
        mul dh
        mov di,ax
        xor ax,ax
        mov al,dl
        add di,ax
        add di,di
        pop ax
        ret
txt:    call at_                ; text SI, colour AH
.l:     lodsb
        or al,al
        jz .r
        stosw
        jmp .l
.r:     ret


glyphs0: call vsync             ; the characters of the BIOS, then ours
        mov ax,1104h
        xor bl,bl
        int 10h
        mov ax,1003h
        xor bx,bx
        int 10h
glyphs1:
        mov si,glnum
        mov bp,glyphs
        mov cx,nglyph
.g:     push cx
        push si
        xor dx,dx
        mov dl,[si]
        mov ax,1100h
        mov bx,1000h
        mov cx,1
        int 10h
        pop si
        pop cx
        inc si
        add bp,16
        loop .g
        mov ax,1010h            ; colour 1: a quiet blue
        mov bx,1
        mov dh,0
        mov cx,0028h
        int 10h
        mov ah,1
        mov cx,2607h
        int 10h
        ret
fill:   call at_                ; DH DL, CX cells of AX
        rep stosw
        ret
num:    push bx                 ; AX -> CX digits with zeros at CS:DI
        push dx
        add di,cx
        mov bx,10
.l:     xor dx,dx
        div bx
        add dl,'0'
        dec di
        mov [di],dl
        loop .l
        pop dx
        pop bx
        ret
mmss:   push ebx                ; EAX = ms -> m:ss at DI (4 places)
        push edx
        push cx
        xor edx,edx
        mov ebx,1000
        div ebx
        xor edx,edx
        mov ebx,60
        div ebx
        push dx
        mov cx,2
        cmp al,10
        jae .2
        dec cx
        mov byte [di],' '
        inc di
.2:     push cx
        call num
        pop cx
        add di,cx
        mov byte [di],':'
        inc di
        pop ax
        mov cx,2
        call num
        pop cx
        pop edx
        pop ebx
        ret

frame:  push es
        mov ax,40h
        mov es,ax
        mov ax,[es:6Ch]
        pop es
        mov cx,[wclk]
        mov dx,[ready]
        shr dx,8
        sub cx,dx
        shr cx,4                ; every 21 ms
        cmp ax,[lastt]
        jne .t
        cmp cx,[lastf]
        jne .go
        cmp byte [force],0
        jne .go
        ret
.t:     mov [lastt],ax          ; 18 times a second: lamps go down
        xor bx,bx
.d:     mov al,[c_lvl+bx]
        sub al,8
        jnc .d1
        xor al,al
.d1:    mov [c_lvl+bx],al
        inc bx
        cmp bx,16
        jb .d
        xor bx,bx
.p:     cmp byte [padlit+bx],0
        je .p1
        dec byte [padlit+bx]
.p1:    inc bx
        cmp bx,10
        jb .p
.go:    mov [lastf],cx
        mov byte [force],0
        call events
        cmp byte [dirty],0
        je .nd
        mov byte [dirty],0
        mov di,chc
        mov cx,512
        xor eax,eax
        rep stosd
.nd:    call now
        mov [vnow],eax
        mov ax,WORK
        mov es,ax
        xor di,di
        mov cx,2000
        mov ax,0720h
        rep stosw
        push cs
        pop es
        call dhead
        call dpanel
        cmp byte [scr],1
        jb .kb
        je .ro
        call dscore
        jmp short .sh
.kb:    call dmain
        call dwin
        jmp short .sh
.ro:    call droll
        call dwin
.sh:    push cs
        pop es
        mov di,kon              ; short notes were seen now
        mov cx,512
.la:    and dword [di],01010101h
        add di,4
        loop .la
        call flip               ; (score: the other page, in the pause between two pictures)
        push ds                 ; only what has changed -> screen
        mov ax,WORK
        mov ds,ax
        mov ax,0B800h
        mov es,ax
        xor si,si
        mov cx,1000
.c:     mov eax,[si]
        cmp eax,[si+1000h]
        je .cn
        mov [si+1000h],eax
        mov [es:si],eax
.cn:    add si,4
        loop .c
        pop ds
        push cs
        pop es
        ret

; ================= the same in all pictures
%macro PUT 4
        mov dx,%1*256+%2
        mov ah,%3
        mov si,%4
        call txt
%endmacro
BARW    equ 47                  ; the line in the second row
VL      equ 7                   ; the note view starts in this column
PX      equ 38                  ; the panel: column and width
PW      equ 41
one:    push cx                 ; one cell AX at DH DL
        mov cx,1
        call fill
        pop cx
        ret
dhead:  PUT 0,1,9Fh,t_tk
        cmp byte [song_],0
        je .r
        PUT 0,18,0Eh,t_name
        sub si,t_name-19        ; two places behind it
        mov [ncol],si
        push cs
        pop es
        mov eax,[vnow]
        call msof
        mov di,t_now
        call mmss
        mov dword [t_now+5],' / '
        mov eax,[msend]
        mov di,t_now+8
        cmp eax,600000
        jae .1
        dec di                  ; (one digit less: no hole)
.1:     call mmss
        mov byte [di+2],0
        add di,2-t_now          ; DI = length
        mov si,t_now
        cmp byte [si],' '
        jne .2
        inc si
        dec di
.2:     mov ax,di               ; at the right end
        mov dx,004Fh
        sub dl,al
        cmp byte [scr],0
        je .t
        inc dh                  ; (of the green line)
.t:     mov ah,0Ah
        cmp byte [rev],0
        je .t1
        mov ah,0Ch
.t1:
        call txt
        cmp byte [scr],0
        je .r
        push cs
        pop es
        mov eax,[vnow]          ; bar
        call barof
        inc ax
        mov di,t_bar+4
        mov cx,3
        call num
        mov ax,[nbar]
        mov di,t_bar+10
        mov cx,3
        call num
        PUT 0,66,0Fh,t_bar
        mov dx,0108h
        mov ah,0Fh
        mov si,t_prog
        cmp byte [rev],0
        je .pr
        inc dx
        mov si,t_rev
.pr:    call txt
        cmp byte [scr],1
        jne .g
        movzx bx,byte [ech]     ; the track, behind it the speaker
        call chname
        mov dx,[ncol]
        mov ah,0Fh
        mov si,t_ch
        call txt
        sub si,t_ch             ; (SI is behind the 0)
        add si,[ncol]
        mov dx,si
        call icon
.g:     mov eax,[vnow]          ; the way through the song
        mov ecx,BARW
        mul ecx
        div dword [tend]
        mov bp,ax
        mov dx,0112h
        call at_
        xor cx,cx
.b:     mov ax,023Dh            ; a green net: still to come
        cmp cx,bp
        jae .b1
        mov ax,0A7Dh
.b1:    cmp byte [rev],0        ; backwards: red
        je .b2
        xor ah,6                ; 2 -> 4, A -> C
.b2:    stosw
        inc cx
        cmp cx,BARW
        jb .b
.r:     ret
icon:   push dx                 ; speaker sign of track BX at DH DL
        mov ax,0A86h
        cmp byte [m_on+bx],0
        jne .1
        mov ah,0Ch
.1:     call one
        pop dx
        inc dl
        mov ax,0A87h
        cmp byte [m_on+bx],0
        jne one
        mov ax,0C88h
        jmp one

slider: push ax                 ; DH DL = the line, AL = place of the knob 0-24, CH its colour
        push dx
        push cx
        mov cx,25
        mov ax,08C4h
        call fill
        pop cx
        pop dx
        push dx
        add dl,12
        mov ax,07C5h
        call one
        pop dx
        pop ax
        add dl,al
        mov ah,ch
        mov al,222
        jmp one
itemc:  mov ah,7                ; colour of the word of item BL
        cmp byte [foc],0
        je .r
        mov ah,0Fh
        cmp bl,[item]
        jne .r
        mov ah,0Eh
.r:     ret
itemv:  mov ah,0Fh              ; and of its number
        cmp byte [foc],0
        je .r
        cmp bl,[item]
        jne .r
        mov ah,0Eh
.r:     ret
dpanel: mov bh,8                ; the frame of the panel, open at the bottom; yellow = chosen
        cmp byte [edit],0
        je .fr0
        mov bh,0Eh
        cmp byte [egrab],0
        je .fr
        mov bh,0Ch
        jmp short .fr
.fr0:   cmp byte [foc],0
        je .fr
        mov bh,0Eh
.fr:    mov dx,1400h+PX
        mov cx,PW
        mov ah,bh
        mov al,0C4h
        call fill
        mov dx,1400h+PX
        mov al,0DAh
        call one
        mov dx,1400h+PX+PW-1
        mov al,0BFh
        call one
        mov dh,15h
.v:     mov dl,PX
        mov al,0B3h
        call one
        mov dl,PX+PW-1
        call one
        inc dh
        cmp dh,18h
        jb .v
        ; left: the player
        mov si,s_first          ; [Space]: where it goes
        mov al,[playing]
        or al,[edit]
        jnz .sp
        cmp dword [curt],0
        jne .sp
        mov si,s_last
.sp:    mov dx,1503h
        mov ah,0Fh
        call txt
        PUT 22,1,9,k_shift
        mov si,s_play
        mov ah,0Fh
        cmp byte [playing],0
        je .p
        mov si,s_pause
        mov ah,0Eh
.p:     mov dx,150Ch
        call txt
        PUT 22,10,9,k_enter
        mov ah,0Fh
        cmp byte [foc],0
        je .a
        mov ah,8
.a:     push ax
        mov dx,1513h
        mov si,s_rew
        call txt
        pop ax
        mov dx,1518h
        mov si,s_ff
        call txt
        mov ah,9
        cmp byte [foc],0
        je .a1
        mov ah,8
.a1:    push ax
        mov dx,1613h
        mov si,k_left
        call txt
        pop ax
        mov dx,1618h
        mov si,k_right
        call txt
        mov ah,0Ah
        mov si,s_fwd
        cmp byte [rev],0
        je .a2
        mov ah,0Ch
        mov si,s_back
.a2:    mov dx,1520h
        call txt
        mov ah,9
        cmp byte [edit],0
        je .a3
        mov dx,1520h            ; (no way back in the edit mode)
        mov cx,2
        mov ax,0720h
        call fill
        mov ah,8
.a3:    mov dx,161Fh
        mov si,k_alt
        call txt
        cmp byte [edit],0
        je .vtk
        call epanel
        call eline
        jmp .fl
.vtk:   ; right: volume, tempo, key
        mov bl,0
        call itemc
        mov dx,1529h
        mov si,t_volume
        call txt
        mov dx,1530h
        call at_
        xor cl,cl
.vb:    mov ax,0ADBh
        cmp cl,[gvol]
        jb .v1
        mov ax,08B0h
.v1:    stosw
        inc cl
        cmp cl,24
        jb .vb
        push cs
        pop es
        movzx ax,byte [gvol]
        mov cl,' '
        call num3
        mov bl,0
        call itemv
        mov dx,154Ah
        call txt
        mov bl,1
        call itemc
        mov dx,1629h
        mov si,t_tempo
        call txt
        movzx eax,word [speed]  ; 50-200 %
        sub eax,10000
        mov ecx,5000
        js .t1
        mov ecx,10000
.t1:    imul eax,eax,12
        cdq
        idiv ecx
        add al,12
        push ax
        mov bl,1
        call itemv
        mov ch,ah
        pop ax
        mov dx,1630h
        call slider
        push cs
        pop es
        call bpm
        mov cl,' '
        call num3
        mov bl,1
        call itemv
        mov dx,164Ah
        call txt
        mov bl,2
        call itemc
        mov dx,1729h
        mov si,t_key
        call txt
        mov ax,[keyofs]
        sar ax,8
        push ax
        add al,12
        push ax
        mov bl,2
        call itemv
        mov ch,ah
        pop ax
        mov dx,1730h
        call slider
        pop ax
        push cs
        pop es
        mov cl,'+'
        or ax,ax
        jg .k1
        jz .k0
        neg ax
        mov cl,'-'
        jmp short .k1
.k0:    mov cl,' '
.k1:    call num3
        mov bl,2
        call itemv
        mov dx,174Ah
        call txt
        ; the last line
        PUT 24,1,9,k_tab
        mov ah,9
        cmp byte [foc],0
        je .f
        mov ah,0Eh
.f:     mov dx,1807h
        mov si,s_tab
        call txt
        PUT 24,13,9,k_f1
        mov ah,9
        mov si,k_f2
        cmp byte [scr],1        ; in the roll it leads to the edit mode
        jne .f2
        mov ah,0Eh
        mov si,k_edit
.f2:    mov dx,1818h
        call txt
        PUT 24,35,9,k_f3
        mov dx,182Fh            ; which sound
        mov ah,9
        cmp byte [ncodec],0
        jne .s8
        mov ah,8
.s8:    mov si,k_f8
        call txt
        mov si,s_hd
        cmp byte [spk],0
        je .s9
        mov si,s_pc
.s9:    cmp ah,8
        je .s10
        mov ah,0Fh
.s10:   mov dx,1834h
        call txt
.fl:    PUT 24,56,9,k_f9
        mov ah,8                ; (nothing to save: grey)
        cmp byte [song_],0
        je .s11
        mov ah,9
.s11:   mov dx,1843h
        mov si,k_f10
        call txt
        mov al,[scr]
        cmp al,1
        je .w2
        mov al,11               ; where we are: white
        mul byte [scr]
        add al,13+5
        mov dl,al
        mov dh,24
        call at_
        mov cx,5
.w1:    mov byte [es:di+1],0Fh
        add di,2
        loop .w1
.w2:    ret
num3:   mov di,t_num            ; AX -> SI "  8", CL = sign
        mov byte [t_num+3],0
        push cx
        mov cx,3
        call num
        pop cx
        mov si,t_num
        cmp byte [t_num],'0'
        jne .r
        mov byte [t_num],' '
        mov [t_num],cl
        cmp byte [t_num+1],'0'
        jne .r
        mov byte [t_num],' '
        mov [t_num+1],cl
.r:     ret

; ================= the keyboards
dmain:  mov byte [slot],0
.tr:    mov al,[top]
        add al,[slot]
        cmp al,[nscr]
        jae .te
        movzx bx,al
        mov [isel],al
        call track
        inc byte [slot]
        mov al,[slot]
        cmp al,[nslot]
        jb .tr
.te:    mov al,[nlist]          ; the drums are always the lowest line
        cmp al,[nscr]
        je .nd
        dec al
        mov [isel],al
        movzx bx,al
        mov byte [slot],SHOWN-1
        call track
.nd:    cmp byte [top],0        ; more above, more below
        je .m1
        mov dx,024Eh
        mov ax,0E18h
        call one
.m1:    mov al,[top]
        add al,[nslot]
        cmp al,[nscr]
        jae .m2
        mov dx,0F4Eh
        mov ax,0E19h
        call one
.m2:    ret

chname: push es                 ; BX = channel -> t_ch "03 Piano"
        push cs
        pop es
        push bx
        mov al,bl
        inc al
        aam
        add ax,3030h
        xchg al,ah
        mov [t_ch],ax
        mov si,t_drums
        cmp byte [song_],0      ; an empty player has no names
        jne .n0
        mov si,t_blank+56
        jmp short .n
.n0:    cmp byte [c_isdr+bx],0
        jne .n
        movzx ax,byte [c_prog+bx]
        imul si,ax,14
        add si,gmname
.n:     mov di,t_ch+3
        mov cx,14
        rep movsb
        pop bx
        pop es
        ret

track:  mov bl,[list+bx]        ; BX = number in the list
        mov al,[slot]
        mov ah,3
        mul ah
        add al,2
        mov ah,[isel]           ; the drums: one empty line before them
        cmp ah,[nscr]
        jb .r0
        inc al
.r0:    mov [trow],al
        call chname
        mov dh,[trow]
        mov dl,1
        mov ah,7
        cmp byte [m_on+bx],0
        jne .n1
        mov ah,8
.n1:    mov byte [mbg],0
        mov al,[isel]
        cmp al,[sel]
        jne .n2
        mov ah,0Fh
        cmp byte [foc],0
        jne .n2
        mov ah,0Eh
        cmp byte [ctl_],0
        je .n2
        mov byte [mbg],10h
.n2:    mov si,t_ch
        call txt
        mov al,[isel]           ; what can be done with it
        cmp al,[sel]
        jne .n3
        cmp byte [foc],0
        jne .n3
        mov dh,[trow]
        add dh,2
        mov dl,4
        mov ah,9
        mov si,k_trk
        call txt
        mov byte [es:di-19],7   ; the +
        mov byte [es:di-43],7   ; the /
.n3:    mov dh,[trow]
        inc dh
        mov dl,1
        call icon
        mov dh,[trow]           ; meter: as long as the volume
        inc dh
        mov dl,4
        call at_
        mov al,[c_lvl+bx]
        mul byte [m_vol+bx]
        add ax,64
        shr ax,7
        mov dl,al
        cmp byte [m_on+bx],0
        jne .m0
        mov dl,0
.m0:    xor dh,dh
.m:     mov ax,08DDh
        cmp byte [mbg],0
        je .m5
        mov ah,7
.m5:    cmp dh,[m_vol+bx]
        jb .m4
        mov al,' '
.m4:    cmp dh,dl
        jae .m1
        mov ah,0Ah
        cmp dh,8
        jb .m1
        mov ah,0Eh
        cmp dh,10
        jb .m1
        mov ah,0Ch
.m1:    or ah,[mbg]
        stosw
        inc dh
        cmp dh,12
        jb .m
.me:    cmp byte [c_isdr+bx],0
        jne pads
        ; keys: colours of base-1 .. base+60
        mov ah,7
        cmp byte [m_on+bx],0
        jne .k0
        mov ah,8
.k0:    mov al,[c_base+bx]
        dec al
        mov dx,[keyofs]
        sub al,dh               ; AL = key of the song
        mov si,bx
        shl si,7
        xor di,di
        mov cx,62
.kc:    mov dl,ah
        cmp ah,8
        je .kd
        cmp al,128
        jae .kd
        push bx
        movzx bx,al
        cmp byte [kon+si+bx],0
        pop bx
        je .kd
        mov dl,12
.kd:    mov [kcol+di],dl
        inc al
        inc di
        loop .kc
        mov dh,[trow]
        mov dl,17
        call at_
        mov si,1
        xor bx,bx               ; 0-11
.q:     mov al,[kcol+si]
        cmp byte [ktype+bx],1
        je .bl
        mov ah,al
        mov al,1                ; E, B: 8 dots of the key, the 9th is the black line
        cmp byte [ktype+bx],2
        je .w
        shl ah,4
        mov al,' '
.w:     mov [es:di+160],ax
        jmp short .st
.bl:    mov dl,[kcol+si-1]
        mov dh,[kcol+si+1]
        push ax
        mov ah,dh
        shl ah,4
        mov al,2
        cmp dl,dh
        je .b0
        or ah,dl
        mov al,0DDh
.b0:    push bx                 ; the line between two white keys: its place
        mov bl,[kline+bx]
        cmp dl,dh
        je .b3
        inc bl
.b3:    mov al,bl
        pop bx
.b1:    mov [es:di+160],ax
        pop ax
        mov ah,0
        cmp al,12
        jne .b2
        mov ah,0C0h
.b2:    mov al,' '
.st:    stosw
        inc si
        inc bx
        cmp bx,12
        jb .q1
        xor bx,bx
.q1:    cmp si,61
        jb .q
        ret
ktype   db 0,1,0,1,2,0,1,0,1,0,1,2
kline   db 0,164,0,168,0,0,164,0,166,0,168,0

pads:   mov dh,[trow]
        mov dl,17
        call at_
        mov si,t_pads
        xor cx,cx
.l:     mov ah,70h
        cmp byte [m_on+bx],0
        jne .o
        mov ah,80h
        jmp short .d
.o:     push bx
        mov bx,cx
        cmp byte [padlit+bx],0
        pop bx
        je .d
        mov ah,0CFh
.d:     mov dx,5
.c:     lodsb
        stosw
        mov al,' '
        mov [es:di+158],ax
        dec dx
        jnz .c
        add di,2
        inc cx
        cmp cx,10
        jb .l
        ret

; ================= the piano roll
droll:  mov eax,[vnow]
        call t2c
        sub eax,VNOW
        mov [vfirst],eax
        mov eax,[vnow]          ; once a bar: are the rows right ?
        call barof
        cmp ax,[vfbar]
        je .f0
        cmp byte [vman],0
        jne .f0
        mov [vfbar],ax
        call vfit2
.f0:
        ; the notes -> two small maps
        push cs
        pop es
        mov di,barcol
        mov cx,38
        xor ax,ax
        rep stosw
        mov ax,MAPS
        mov es,ax
        xor di,di
        mov cx,2*VR*VW
        xor ax,ax
        rep stosw
        push cs
        pop es
        call ehover
        mov eax,[vfirst]
        or eax,eax
        jns .f
        xor eax,eax
.f:     call c2t
        call lookback
        mov eax,[vfirst]
        add eax,VW+1
        call c2t
        mov [vendt],eax
.l:     cmp bx,[nn]
        jae .le
        call getnote
        call mine
        jne .n
        mov ecx,eax
        and ecx,0FFFFFFh
        cmp ecx,[vendt]
        jae .le
        push bx
        mov cl,11
        push eax
        mov esi,eax
        and esi,0FFFFFFh
        call endof
        cmp eax,[vnow]
        pop eax
        ja .p1
        mov cl,3                ; it is over
        jmp short .d
.p1:    cmp esi,[vnow]
        ja .d
        cmp byte [playing],0
        je .d
        mov cl,12               ; it sounds
.d:     pop bx
        cmp bx,[ehov]           ; the note under the +
        jne .d1
        mov cl,14
.d1:    push bx
        call putnote
        pop bx
.n:     inc bx
        jmp .l
.le:    cmp byte [egrab],0      ; the held note
        je .le1
        mov eax,[g0]
        mov edx,[g1]
        mov cl,12
        call putnote
.le1:   ; bars, chords, ruler
        mov dx,(3+VR)*256+VL
        mov cx,VW
        mov ax,08C4h
        call fill
        call dbars
        mov byte [vr],0
.row:   call drow
        inc byte [vr]
        cmp byte [vr],VR
        jb .row
        mov dx,(3+VR)*256+VL+VNOW
        mov ax,0F1Eh
        call one
        jmp varrow

trans:  mov al,[keyofs+1]       ; -> AL = how far the chosen track is moved (KEY); drums stay
        push bx
        movzx bx,byte [ech]
        cmp byte [c_isdr+bx],0
        pop bx
        je .r
        mov al,0
.r:     ret
; EAX EDX = note, CL colour -> the maps
putnote: push eax
        push MAPS
        pop es
        and eax,0FFFFFFh
        call t2c
        sub eax,[vfirst]
        mov si,ax               ; SI = column (signed)
        pop eax
        movzx eax,dx
        call t2c
        or ax,ax
        jnz .1
        inc ax
.1:     mov bp,ax               ; BP = columns
        shr edx,16
        call trans
        add dl,al
        mov al,[vtop]
        sub al,dl
        js .r
        cmp al,2*VR
        jae .r
        mov ah,VW
        mul ah
        mov di,ax               ; start of the row
        mov al,dl               ; letter
        aam 12
        movzx bx,al
        mov bl,[letter+bx]      ; 80h = sharp
        mov [ltr_],bl
        movzx bx,byte [ech]
        cmp byte [c_isdr+bx],0
        je .2
        mov byte [ltr_],7Fh
.2:     xor dx,dx               ; DX = place in the note
.l:     cmp dx,bp
        jae .r
        mov bx,si
        add bx,dx
        js .n
        cmp bx,VW
        jge .r
        add bx,di
        mov [es:bx],cl
        mov ax,dx
        inc ax
        cmp ax,bp
        sete al                 ; AL = 1: the last place
        mov ah,[ltr_]
        cmp ah,7Fh
        je .s
        cmp dx,1
        ja .s
        je .sh
        test ah,80h
        jz .nat
        cmp bp,1
        jne .nat
        movzx ax,ah             ; sharp in one place
        and al,7Fh
        push bx
        mov bx,ax
        mov al,[combo+bx]
        pop bx
        jmp short .s
.nat:   and ah,7Fh
        shl al,3
        add al,ah
        add al,2
        jmp short .s
.sh:    test ah,80h
        jz .s
        shl al,3
        add al,9
.s:     mov [es:bx+VG],al
.n:     inc dx
        jmp .l
.r:     push cs
        pop es
        ret
letter  db 2,82h,3,83h,4,5,85h,6,86h,0,80h,1
combo   db 22,0,18,19,0,20,21

; bars: lines, numbers, chords
dbars:  mov eax,[vfirst]
        or eax,eax
        jns .0
        xor eax,eax
.0:     call c2t
        call barof
        mov [vbar],ax
.l:     mov ax,[vbar]
        call bartick
        cmp eax,[tend]
        jae .r
        push eax
        call barof
        pop eax
        mov [bt0],eax
        mov [btl],ecx
        mov [bth],bx
        call t2c
        sub eax,[vfirst]
        cmp eax,VW
        jge .r
        mov [bcol],ax
        ; the ruler
        mov cx,ax
        mov eax,[bt0]
        add eax,[btl]
        call t2c
        sub eax,[vfirst]
        mov bp,ax               ; next bar
        mov dh,3+VR
.q:     cmp cx,bp
        jge .qe
        cmp cx,VW
        jge .qe
        or cx,cx
        js .qn
        mov dl,cl
        add dl,VL
        call at_
        mov ax,08C2h
        cmp cx,[bcol]
        jne .q1
        mov ax,07C5h
        mov bx,cx
        mov byte [barcol+bx],1
.q1:    stosw
.qn:    add cx,4
        jmp .q
.qe:    mov cx,[bcol]
        cmp cx,-4
        jl .ch
        push cs
        pop es
        mov ax,[vbar]
        inc ax
        mov di,t_num
        push cx
        mov cx,1
        cmp ax,10
        jb .d
        inc cx
        cmp ax,100
        jb .d
        inc cx
.d:     mov bx,cx
        mov byte [t_num+bx],0
        call num
        pop cx
        inc cx
        mov si,t_num
        mov dh,3+VR
        mov bl,7
        call cliptxt
.ch:    ; chords
        mov ax,[vbar]
        xor dx,dx
        call chordat
        mov [ch0],al
        mov [ch1],al
        cmp word [bth],2
        jne .one
        mov ax,[vbar]
        mov dx,1
        call chordat
        mov [ch1],al
        cmp al,[ch0]
        je .one
        mov eax,[bt0]
        mov ecx,[btl]
        shr ecx,1
        mov bl,[ch0]
        call chrun
        mov eax,[bt0]
        mov ecx,[btl]
        shr ecx,1
        add eax,ecx
        mov bl,[ch1]
        call chrun
        jmp short .nx
.one:   mov eax,[bt0]
        mov ecx,[btl]
        mov bl,[ch0]
        call chrun
.nx:    inc word [vbar]
        jmp .l
.r:     ret

; the chord BL from tick EAX, ECX long
chrun:  mov [chnow],byte 0
        cmp eax,[vnow]
        ja .1
        lea edx,[eax+ecx]
        cmp edx,[vnow]
        jbe .1
        mov byte [chnow],1
.1:     push bx
        lea edx,[eax+ecx]
        call t2c
        sub eax,[vfirst]
        xchg eax,edx
        call t2c
        sub eax,[vfirst]
        mov cx,dx               ; CX first column, AX behind the last
        mov bp,ax
        push cx
.f:     cmp cx,bp
        jge .e
        cmp cx,VW
        jge .e
        or cx,cx
        js .n
        mov dl,cl
        add dl,VL
        mov dh,2
        call at_
        mov ax,0720h
        cmp byte [chnow],0
        je .f1
        mov ah,0E0h
.f1:    stosw
.n:     inc cx
        jmp .f
.e:     pop cx
        pop bx
        or cx,cx
        js cliptxt.r
        cmp cx,VW
        jge cliptxt.r
        mov dl,cl
        add dl,VL
        mov dh,2
        call at_
        mov ax,08B3h
        cmp byte [chnow],0
        je .b1
        mov ax,0E0DDh           ; (black up to the line)
.b1:    stosw
        cmp bl,2
        jb cliptxt.r
        inc cx
        push cs
        pop es
        sub bl,2
        mov al,bl
        and bx,7
        shr al,3
        call rootr
        imul si,ax,3
        add si,nname
        mov di,t_chd
.c1:    lodsb
        or al,al
        jz .c2
        stosb
        jmp .c1
.c2:    imul si,bx,6
        add si,ctname
        mov dx,6
.c3:    lodsb
        stosb
        dec dx
        jnz .c3
        mov byte [di],0
        mov si,t_chd
        mov dh,2
        mov bl,0Fh
        cmp byte [chnow],0
        je cliptxt
        mov bl,0E0h
; text SI in the view from column CX (signed) in row DH, colour BL; what is outside is not drawn
cliptxt: lodsb
        or al,al
        jz .r
        cmp cx,VW
        jge .r
        or cx,cx
        js .n
        push ax
        mov dl,cl
        add dl,VL
        call at_
        pop ax
        mov ah,bl
        stosw
.n:     inc cx
        jmp cliptxt
.r:     ret

; one row (two keys) of the view
drow:   mov dh,[vr]
        add dh,3
        mov dl,0
        call at_
        mov al,[vtop]
        mov ah,[vr]
        add ah,ah
        sub al,ah
        mov [ku],al             ; the two keys
        call kinfo
        mov [ku0],ax            ; AL colour of columns 0-3, AH of 4-6
        mov [tu],dl
        mov al,[ku]
        dec al
        call kinfo
        mov [kl0],ax
        mov [tlo_],dl
        mov cx,3
        mov al,[ku0]
        mov ah,[kl0]
        call .cells
        mov cx,3
        mov al,[ku0+1]
        mov ah,[kl0+1]
        call .cells
        ; C3, C4 ..
        mov al,[ku]
        call .cname
        mov al,[ku]
        dec al
        call .cname
        ; the notes
        mov al,[vr]
        add al,al
        mov ah,VW
        mul ah
        mov si,ax
        push ds
        push cs
        pop es
        mov ax,MAPS
        mov ds,ax
        mov di,rowb
        mov cx,2*VW
        push si
        rep movsb
        pop si
        add si,VG
        mov cx,2*VW
        rep movsb
        pop ds
        mov dh,[vr]
        add dh,3
        mov dl,VL
        call at_
        xor si,si
        xor cx,cx
.x:     mov al,[rowb+si]        ; upper
        mov ah,[rowb+si+VW]     ; lower
        or ax,ax
        jz .em
        or al,al
        jz .lo
        or ah,ah
        jz .up
        shl ah,4
        or ah,al
        mov al,0DFh
        jmp short .st
.up:    movzx bx,byte [rowb+2*VW+si]
        add bx,bx
        mov ah,[tlo_]
        shl ah,4
        or ah,al
        mov al,[gcodes+bx]
        jmp short .st
.lo:    movzx bx,byte [rowb+3*VW+si]
        add bx,bx
        mov al,[tu]
        shl al,4
        or ah,al
        mov al,[gcodes+bx+1]
        jmp short .st
.em:    mov ax,0FB3h
        cmp cx,VNOW
        je .st
        movsx ebx,cx
        add ebx,[vfirst]
        mov ax,0720h
        js .st                  ; before the song
        mov bx,cx
        mov ax,08B3h
        cmp byte [barcol+bx],0
        jne .st
        mov ah,[tlo_]
        shl ah,4
        or ah,[tu]
        mov al,0DFh
.st:    stosw
        inc si
        inc cx
        cmp cx,VW
        jb .x
        cmp byte [edit],0
        jne eplus
        ret
.cells: cmp al,ah
        jne .c1
        shl ah,4
        mov al,' '
        jmp short .c2
.c1:    shl ah,4
        or ah,al
        mov al,0DFh
.c2:    rep stosw
        ret
.cname: mov bl,al
        aam 12
        or al,al
        jnz .cr
        or ah,ah
        jz .cr
        push ax
        mov bl,78h
        mov dh,[vr]
        add dh,3
        mov dl,3
        call at_
        mov ah,bl
        mov al,'C'
        stosw
        pop ax
        mov al,ah
        add al,'0'-1
        mov ah,bl
        stosw
.cr:    ret
; AL key -> AL colour in front, AH behind, DL colour of its row
kinfo:  push bx
        mov bl,al
        push ax
        call trans              ; the key of the song that sounds as this one
        sub bl,al
        pop ax
        cmp bl,128
        jb .in
        xor bh,bh
        mov dh,0
        jmp short .t1
.in:
        push si
        movzx si,byte [ech]
        shl si,7
        xor bh,bh
        cmp byte [kon+si+bx],0
        pop si
        mov dh,0
        jz .t1
        mov dh,12
.t1:    aam 12
        movzx bx,al
        mov dl,0
        mov ax,0707h
        cmp byte [ktype+bx],1
        je .b
        or dh,dh
        jz .r
        mov al,dh
        mov ah,dh
.r:     pop bx
        ret
.b:     mov dl,5
        mov al,dh               ; (0 = black)
        pop bx
        ret
dec5:   push ebx                ; EAX -> 5 places at [DI]
        push cx
        push edx
        mov cx,5
        add di,4
        mov ebx,10
.l:     xor edx,edx
        div ebx
        add dl,'0'
        mov [di],dl
        dec di
        dec cx
        jz .r
        or eax,eax
        jnz .l
.f:     mov byte [di],' '
        dec di
        loop .f
.r:     pop edx
        pop cx
        pop ebx
        ret
print:  push es                 ; DH row DL col, BL colour, SI text (0 = end)
        push di
        mov ax,0B800h
        mov es,ax
        mov al,80
        mul dh
        mov di,ax
        xor ax,ax
        mov al,dl
        add di,ax
        add di,di
        mov ah,bl
.l:     lodsb
        or al,al
        jz .e
        stosw
        jmp .l
.e:     pop di
        pop es
        ret

