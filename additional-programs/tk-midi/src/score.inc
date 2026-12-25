; score.inc - the notes as a score, in text mode: a staff is drawn as dots (640 x 96), cut into cells of
; 8 x 16, and equal cells become one new character. There is only one set of characters (block 0): the
; next page is made ahead with the characters that the page on the screen does not use; what does not
; fit is put in at the very moment of turning the page.
; [tuse] of a character: 1 = on the page shown, 2 = on the page being made
; [tst]: 0 = the VGA has the pattern, 1 = to be loaded, 2 = to be loaded when the page turns, 3 = pattern lost
STY     equ 26                  ; top line of the staff in its slot
SLOTS   equ 3                   ; staves on the picture
NBAR    equ 3                   ; bars on a page

; ---- once for a song: key, and the list of staves (8 bytes: channel, clef, lowest, highest key, octave shift)
mkscore: push es
        mov di,pcs              ; how long each of the 12 notes sounds
        mov cx,12
        xor eax,eax
        rep stosd
        xor bx,bx
.n:     call getnote
        mov esi,eax
        shr esi,24
        and si,15
        cmp byte [c_isdr+si],0
        jne .n1
        movzx ecx,dx
        shr ecx,4
        shr edx,16
        mov al,dl
        add al,12
        add al,[keyofs+1]
        aam 12
        movzx si,al
        shl si,2
        add [pcs+si],ecx
.n1:    inc bx
        cmp bx,[nn]
        jb .n
        mov dword [kbst],0
        mov cl,0                ; 0, 1, -1, 2, -2 ... : the fewest signs win
.k:     mov al,cl
        inc al
        shr al,1
        test cl,1
        jnz .k1
        neg al
.k1:    mov [ktry],al
        cbw
        imul ax,ax,7            ; the lowest note of the scale's pattern
        add ax,84
        mov dl,12
        div dl
        mov dl,ah
        xor edi,edi
        mov si,major
        mov ch,7
.k2:    lodsb
        add al,dl
        cmp al,12
        jb .k3
        sub al,12
.k3:    movzx bx,al
        shl bx,2
        add edi,[pcs+bx]
        dec ch
        jnz .k2
        cmp edi,[kbst]
        jbe .k4
        mov [kbst],edi
        mov al,[ktry]
        mov [ksig],al
.k4:    inc cl
        cmp cl,12
        jbe .k
        mov di,kalt             ; what the signs in front do to each step
        mov cx,7
        xor al,al
        rep stosb
        mov si,ordsh
        mov dl,1
        mov cl,[ksig]
        or cl,cl
        jns .a
        neg cl
        mov si,ordfl
        mov dl,-1
.a:     mov [nsig],cl
        xor ch,ch
        jcxz .a2
.a1:    lodsb
        movzx bx,al
        mov [kalt+bx],dl
        loop .a1
.a2:    mov al,[nsig]           ; where the first bar starts, how wide a bar is
        sub al,3
        jns .a3
        xor al,al
.a3:    add al,8
        mov [xbar],al
        neg al
        add al,80
        xor ah,ah
        mov dl,NBAR
        div dl
        mov [bw_],al
        ; ---- staves
        mov byte [nstv],0
        mov byte [cur],0
.s:     mov al,[cur]
        cmp al,[nmel]
        jae .e
        movzx bx,al
        movzx bx,byte [list+bx]
        call .hist              ; -> AL 5 %, AH 95 %, CL average
        mov dl,ah
        sub dl,al
        cmp dl,26               ; a wide keyboard track: two staves
        jb .one
        call effprog
        cmp al,8
        jb .two
        cmp al,16
        jb .one
        cmp al,24
        jae .one
.two:   mov al,52
        mov ah,127
        mov cx,64               ; (CH clef)
        call .add
        mov al,0
        mov ah,51
        mov cx,0100h+45
        call .add
        jmp short .nx
.one:   mov al,0
        mov ah,127
        mov ch,0
        cmp cl,57
        jae .o1
        mov ch,1
.o1:    call .add
.nx:    inc byte [cur]
        jmp .s
.e:     pop es
        ret
.add:   push bx                 ; BX channel, AL AH keys, CH clef, CL average
        movzx di,byte [nstv]
        cmp di,31
        jae .ar
        inc byte [nstv]
        shl di,3
        mov [stv+di],bl
        mov [stv+di+1],ch
        mov [stv+di+2],al
        mov [stv+di+3],ah
        mov dl,[cur]
        mov [stv+di+5],dl
        mov dl,0
        mov bh,72               ; the middle of the clef
        or ch,ch
        jz .c
        mov bh,50
.c:     mov al,bh
        add al,11
        cmp cl,al
        jbe .c1
        sub cl,12
        sub dl,12
        jmp .c
.c1:    sub al,22
        cmp cl,al
        jae .c2
        add cl,12
        add dl,12
        jmp .c
.c2:    cmp byte [stv+di+3],127  ; many notes high above the staff: an octave down
        jne .c4
        cmp byte [stv+di+2],0
        jne .c4
        mov al,[hhi]
        add al,dl
        mov ah,[hlo]
        add ah,dl
        cmp bh,50
        je .c3
        cmp al,81
        jbe .c4
        cmp ah,64
        jb .c4
        sub dl,12
        jmp short .c4
.c3:    cmp al,62
        jbe .c4
        cmp ah,48
        jb .c4
        sub dl,12
.c4:    mov [stv+di+4],dl
.ar:    pop bx
        ret
.hist:  push bx
        push es
        mov ax,WORK
        mov es,ax
        mov si,bx
        shl si,8
        xor edi,edi             ; sum, sum of keys
        xor ebp,ebp
        xor cx,cx
.h1:    movzx eax,word [es:si+HIST]
        add edi,eax
        movzx edx,cx
        imul eax,edx
        add ebp,eax
        add si,2
        inc cx
        cmp cx,128
        jb .h1
        mov eax,ebp
        xor edx,edx
        or edi,edi
        jnz .h2
        inc edi
.h2:    div edi
        mov [havg],al
        mov eax,edi             ; 5 %
        xor edx,edx
        mov ecx,20
        div ecx
        mov ebp,eax
        sub si,256
        xor cx,cx
        xor edx,edx
.h3:    movzx eax,word [es:si+HIST]
        add edx,eax
        cmp edx,ebp
        ja .h4
        add si,2
        inc cx
        jmp .h3
.h4:    mov [hlo],cl
        mov si,bx
        shl si,8
        add si,254
        mov cx,127
        xor edx,edx
.h5:    movzx eax,word [es:si+HIST]
        add edx,eax
        cmp edx,ebp
        ja .h6
        sub si,2
        dec cx
        jmp .h5
.h6:    mov dl,[keyofs+1]
        add [hlo],dl
        add [havg],dl
        add cl,dl
        mov ah,cl
        mov [hhi],cl
        mov al,[hlo]
        mov cl,[havg]
        pop es
        pop bx
        ret
major   db 0,2,4,5,7,9,11
ordsh   db 3,0,4,1,5,2,6        ; F C G D A E B  (steps, C = 0)
ordfl   db 6,2,5,1,4,0,3
stsh    db 0,0,1,1,2,3,3,4,4,5,5,6
alsh    db 0,1,0,1,0,0,1,0,1,0,1,0
stfl    db 0,1,1,2,2,3,4,4,5,5,6,6
alfl    db 0,-1,0,-1,0,0,-1,0,-1,0,-1,0
sigsh   db 0,3,-1,2,5,1,4       ; places of the signs, half steps of the staff from the top line (treble)
sigfl   db 4,1,5,2,6,3,7

; ---- which staves are on the picture: the chosen track is among them
stvsee: xor bx,bx               ; first and last staff of the track
        mov dl,255
        mov dh,0
        mov cl,[nstv]
        or cl,cl
        jz .r
.l:     mov al,[stv+bx+5]
        cmp al,[sel]
        jne .n
        mov ax,bx
        shr ax,3
        cmp dl,255
        jne .l1
        mov dl,al
.l1:    mov dh,al
.n:     add bx,8
        dec cl
        jnz .l
        cmp dl,255
        je .r
        mov al,[stop_]
        cmp dl,al
        jae .d
        mov al,dl
.d:     mov ah,al
        add ah,SLOTS-1
        cmp dh,ah
        jbe .s
        mov al,dh
        sub al,SLOTS-1
.s:     cmp al,[stop_]
        je .r
        mov [stop_],al
        jmp pinval
.r:     ret
pinval: mov word [pgno],NONE    ; no page is good any more
        mov word [pgno+2],NONE
        mov byte [bstep],0
        mov byte [bbuf],255
        ret

; ---- every picture: let a page be made (one staff at a time), show the right one
dscore: mov eax,[vnow]
        call barof
        mov [sbar],ax
        mov [sbt],edx
        mov [sbl],ecx
        xor dx,dx
        mov cx,NBAR
        div cx
        mul cx
        mov [want],ax           ; the page that is heard now
        mov bl,[shown]
        xor bh,bh
        add bx,bx
        cmp [pgno+bx],ax
        jne .miss
        mov cx,ax               ; it is there: is the next one, too ?
        add cx,NBAR
        cmp byte [rev],0
        je .f
        sub cx,2*NBAR
        js .show
.f:     cmp cx,[nbar]
        jae .show
        xor bx,2
        cmp [pgno+bx],cx
        je .show
        mov ax,cx
        call build
        jmp short .show
.miss:  xor bx,2                ; not shown yet
        cmp [pgno+bx],ax
        je .flip
        mov ax,[want]
        call build
        mov ax,[want]
        cmp [pgno+bx],ax
        jne .show
.flip:  mov al,[shown]
        mov bl,al
        xor bh,bh
        add bx,bx
        mov word [pgno+bx],NONE ; the old page loses its characters
        xor al,1
        mov [shown],al
        mov byte [flipq],1
.show:  ; ---- the picture
        mov bl,[shown]
        xor bh,bh
        add bx,bx
        mov ax,[dpage+bx]
        mov [spage],ax
        cmp ax,NONE
        je .none
        mov ax,WORK
        mov es,ax
        mov si,0
        cmp byte [shown],0
        je .c
        mov si,PAGEB
.c:     push ds
        mov ax,SCT
        mov ds,ax
        mov di,3*160
        mov cx,17*80
        rep movsw
        mov cx,80               ; the lowest row: over the line of the panel
.sep:   lodsw
        cmp al,' '
        je .sp1
        mov [es:di],ax
.sp1:   add di,2
        loop .sep
        pop ds
        call live
        call sband
        call shead
.none:  jmp snames

; names over the staves
snames: mov byte [slot],0
.l:     mov al,[stop_]
        add al,[slot]
        cmp al,[nstv]
        jae .r
        movzx si,al
        shl si,3
        movzx bx,byte [stv+si]
        mov cl,[stv+si+2]
        cmp cl,52               ; the lower staff of two: no name; (key 0-51: CL = 0, highest 51)
        push si
        cmp byte [stv+si+3],51
        je .n
        call chname
        mov al,[slot]
        mov ah,6
        mul ah
        add al,3
        mov dh,al
        mov dl,[xbar]
        push dx
        call icon
        pop dx
        add dl,3
        mov ah,0Bh
        pop si
        push si
        mov al,[stv+si+5]
        cmp al,[sel]
        jne .c
        mov ah,0Eh
        cmp byte [foc],0
        je .c
        mov ah,0Fh
.c:     mov si,t_ch
        call txt
        pop si
        push si
        mov al,[stv+si+4]       ; written an octave (or two) away
        or al,al
        jz .n
        mov si,t_8vb
        jns .o
        mov si,t_8va
.o:     mov ah,7
        inc dl
        push si
        mov si,t_ch
.len:   lodsb
        inc dl
        or al,al
        jnz .len
        pop si
        call txt
.n:     pop si
        inc byte [slot]
        cmp byte [slot],SLOTS
        jb .l
.r:     cmp byte [stop_],0      ; more above, more below
        je .m1
        mov dx,034Eh
        mov ax,0E18h
        call one
.m1:    mov al,[stop_]
        add al,SLOTS
        cmp al,[nstv]
        jae .m2
        mov dx,134Eh
        mov ax,0E19h
        call one
.m2:    ret
t_8va   db '8va',0
t_8vb   db '8vb',0

; bar numbers and chords
shead:  mov ax,[spage]
        mov [vbar],ax
        mov al,[xbar]
        mov [hx],al
.l:     mov ax,[vbar]
        cmp ax,[nbar]
        jae .r
        push cs
        pop es
        inc ax
        mov cl,' '
        call num3
.t:     cmp byte [si],' '
        jne .t1
        inc si
        jmp .t
.t1:    mov dh,2
        mov dl,[hx]
        mov ah,8
        call txt
        mov ax,[vbar]
        xor dx,dx
        call chordat
        mov [ch0],al
        mov bl,al
        mov cl,4
        mov ch,0
        call .chd
        mov ax,[vbar]
        call bartick
        call barof              ; (BX = halves)
        cmp bx,2
        jne .n
        mov ax,[vbar]
        mov dx,1
        call chordat
        cmp al,[ch0]
        je .n
        mov bl,al
        mov cl,13
        mov ch,1
        call .chd
.n:     mov al,[bw_]
        add [hx],al
        inc word [vbar]
        mov ax,[vbar]
        sub ax,[spage]
        cmp ax,NBAR
        jb .l
.r:     ret
.chd:   cmp bl,2                ; chord BL, CL columns from the bar, CH half
        jb .r
        push cx
        push cs
        pop es
        call chtext
        pop cx
        mov ah,0Fh
        mov dx,[vbar]
        cmp dx,[sbar]
        jne .w
        push eax                ; is it now ?
        mov eax,[vnow]
        sub eax,[sbt]
        add eax,eax
        cmp eax,[sbl]
        setae dl
        pop eax
        cmp dl,ch
        je .y
        cmp ch,0                ; (one chord for the whole bar)
        jne .w
        push ax
        push cx
        mov ax,[vbar]
        mov dx,1
        call chordat
        cmp al,[ch0]
        pop cx
        pop ax
        jne .w
.y:     mov ah,0Eh
.w:     mov si,t_chd
        mov dh,2
        mov dl,[hx]
        add dl,cl
        jmp txt
rootr:  add al,[keyofs+1]       ; root of a chord, moved by KEY -> AX
        jns .1
        add al,12
.1:     cmp al,12
        jb .2
        sub al,12
.2:     xor ah,ah
        ret
chtext: sub bl,2                ; BL -> t_chd "F#m7"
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
        mov cx,6
        rep movsb
        mov byte [di],0
        ret

; what sounds now is red
live:   mov bl,[shown]
        xor bh,bh
        mov cl,[nev+bx]
        xor ch,ch
        xor si,si
        or bl,bl
        jz .0
        mov si,MAXEV*12
.0:     jcxz .r
        cmp byte [playing],0
        je .r
        mov ebp,[vnow]
        mov ax,EVS
        mov fs,ax
        mov ax,WORK
        mov es,ax
.l:     cmp [fs:si],ebp
        ja .n
        cmp [fs:si+4],ebp
        jbe .n
        mov al,[fs:si+9]        ; row, up to row
        mov dl,[fs:si+10]
        mov ah,80
        mov dh,al
        mul ah
        xor bh,bh
        mov bl,[fs:si+8]
        add ax,bx
        mov di,ax
        add di,di
.c:     cmp dh,21
        jae .n
        mov ah,[es:di+1]
        cmp ah,0Fh
        jne .c1
        mov byte [es:di+1],0Ch
.c1:    cmp byte [fs:si+11],0   ; a second column of heads
        je .c2
        cmp byte [es:di+3],0Fh
        jne .c2
        mov byte [es:di+3],0Ch
.c2:    add di,160
        inc dh
        cmp dh,dl
        jbe .c
.n:     add si,12
        loop .l
.r:     ret

; the blue band
sband:  mov ax,[sbar]
        sub ax,[spage]
        cmp ax,NBAR
        jae live.r
        mul byte [bw_]
        mov bx,ax
        mov eax,[vnow]
        sub eax,[sbt]
        movzx ecx,byte [bw_]
        sub cx,3
        mul ecx
        mov ecx,[sbl]
        shr ecx,1
        add eax,ecx
        xor edx,edx
        div dword [sbl]
        add bx,ax
        mov dl,[xbar]
        add dl,2
        add dl,bl
        mov dh,2
        call at_
        mov cx,18
.l:     or byte [es:di+1],10h
        add di,160
        loop .l
        ret

; ================= making a page. AX = its first bar; one staff at each call
build:  push bx
        mov bl,[shown]
        xor bl,1
        cmp bl,[bbuf]           ; the same work as before ?
        jne .new
        cmp ax,[bpage]
        je .go
.new:   mov [bbuf],bl
        mov [bpage],ax
        mov byte [bstep],0
        call drop
        xor bh,bh
        mov byte [nev+bx],0
        add bx,bx
        mov word [pgno+bx],NONE
.go:    mov al,[bstep]
        cmp al,SLOTS
        jae .end
        mov [bslot],al
        call staff_
        call cells
        mov al,1
        call upload
        inc byte [bstep]
        pop bx
        ret
.end:   mov bl,[bbuf]
        xor bh,bh
        add bx,bx
        mov ax,[bpage]
        mov [pgno+bx],ax
        mov [dpage+bx],ax
        mov byte [bbuf],255
        pop bx
        ret

; the staff on the dots
staff_: mov ax,SCN
        mov es,ax
        xor di,di
        mov cx,8192/4
        xor eax,eax
        rep stosd
        push cs
        pop es
        mov al,[stop_]
        add al,[bslot]
        cmp al,[nstv]
        jae .r
        movzx si,al
        shl si,3
        add si,stv
        mov di,cstv
        mov cx,8
        rep movsb
        mov byte [inkf],0
        mov dx,STY
        mov cx,5
.s:     push cx
        mov cx,8
        mov bx,639
        call hl
        pop cx
        add dx,8
        loop .s
        mov cx,8
        call bline
        mov byte [inkf],1
        mov word [topd],45
        mov cx,10
        mov dx,STY-12
        mov si,b_g
        cmp byte [cstv+1],0
        je .g
        mov word [topd],33
        mov dx,STY
        mov si,b_f
.g:     call bm
        ; the signs
        xor bx,bx
.k:     cmp bl,[nsig]
        jae .kb
        mov al,[sigsh+bx]
        mov si,b_sh
        cmp byte [ksig],0
        jge .k1
        mov al,[sigfl+bx]
        mov si,b_flat
.k1:    cbw
        cmp byte [cstv+1],0
        je .k2
        add ax,2
.k2:    shl ax,2
        add ax,STY-5
        cmp si,b_flat
        jne .k3
        sub ax,3
.k3:    mov dx,ax
        mov cx,bx
        shl cx,3
        add cx,40
        call bm
        inc bx
        jmp .k
.kb:    mov byte [bk],0
.b:     call sbars
        inc byte [bk]
        cmp byte [bk],NBAR
        jb .b
.r:     ret
bline:  mov dx,STY              ; bar line at CX
        mov bx,STY+32
        jmp vl

; one bar of it
sbars:  mov al,[bk]
        mul byte [bw_]
        add al,[xbar]
        xor ah,ah
        shl ax,3
        mov [bx0],ax
        movzx cx,byte [bw_]
        shl cx,3
        add cx,ax
        dec cx
        cmp cx,639
        jbe .x
        mov cx,639
.x:     mov byte [inkf],0
        call bline
        mov ax,[bpage]
        add al,[bk]
        adc ah,0
        cmp ax,[nbar]
        jae .r0
        call bartick
        mov [bs0],eax
        call barof
        mov [bl0],ecx
        lea eax,[ecx*4]
        movzx ecx,word [divi]
        shr ecx,1
        add eax,ecx
        xor edx,edx
        movzx ecx,word [divi]
        div ecx
        cmp eax,32
        jbe .n0
        mov eax,32
.n0:    or ax,ax
        jnz .n1
        inc ax
.n1:    mov [n16],ax
        mov di,ocnt             ; ---- collect
        mov cx,(32+256+128)/4
        xor eax,eax
        rep stosd
        mov eax,[bs0]
        movzx ecx,word [divi]
        shr ecx,3
        sub eax,ecx
        jnc .c0
        xor eax,eax
.c0:    call lower
.c:     cmp bx,[nn]
        jae .cd
        call getnote
        inc bx
        mov esi,eax
        and eax,0FFFFFFh
        sub eax,[bs0]
        js .c1
        cmp eax,[bl0]
        jae .cd
.c1:    shr esi,24
        mov cx,si
        and cl,15
        cmp cl,[cstv]
        jne .c
        shl eax,2
        movzx ecx,word [divi]
        shr ecx,1
        add eax,ecx
        js .c
        push edx
        xor edx,edx
        movzx ecx,word [divi]
        div ecx
        pop edx
        cmp ax,[n16]
        jae .c
        movzx ecx,dx            ; length
        shr edx,16
        add dl,[keyofs+1]
        cmp dl,[cstv+2]
        jb .c
        cmp dl,[cstv+3]
        ja .c
        add dl,[cstv+4]
        mov dh,52               ; far outside the staff there is no room: by octaves nearer
        cmp byte [cstv+1],0
        je .fo
        mov dh,31
.fo:    cmp dl,dh
        jge .fo1
        add dl,12
        jmp .fo
.fo1:   add dh,34
.fo2:   cmp dl,dh
        jbe .fo3
        sub dl,12
        jmp .fo2
.fo3:   mov si,ax
        shl si,2
        cmp [olen+si],ecx
        jae .c2
        mov [olen+si],ecx
.c2:    shr si,2
        call .ins
        jmp .c
.r0:    ret
.ins:   push bx                 ; key DL into the heap SI, from low to high, no key twice
        mov bx,si
        shl bx,3
        add bx,opit
        mov cl,[ocnt+si]
        xor ch,ch
        cmp cl,8
        jae .ir
        jcxz .ip
.i1:    cmp [bx],dl
        je .ir
        ja .i2
        inc bx
        loop .i1
        jmp short .ip
.i2:    xchg [bx],dl            ; push the rest up
        inc bx
        loop .i2
.ip:    mov [bx],dl
        inc byte [ocnt+si]
.ir:    pop bx
        ret
.cd:    ; ---- what follows what: notes and rests
        mov byte [nn_],0
        xor bp,bp               ; BP = time
        xor si,si
.o:     cmp si,[n16]
        jae .oe
        cmp byte [ocnt+si],0
        jne .o1
        inc si
        jmp .o
.o1:    mov ax,si               ; a rest up to here
        sub ax,bp
        mov dl,255
        call pieces
        mov bx,si               ; up to the next one
.o2:    inc bx
        cmp bx,[n16]
        jae .o3
        cmp byte [ocnt+bx],0
        je .o2
.o3:    mov ax,bx
        sub ax,si               ; the gap
        cmp ax,4
        jbe .o4
        push ax
        mov di,si
        shl di,2
        mov eax,[olen+di]       ; the length in 16ths, rounded up generously
        imul eax,eax,40
        movzx ecx,word [divi]
        lea ecx,[ecx*9]
        add eax,ecx
        xor edx,edx
        movzx ecx,word [divi]
        imul ecx,ecx,10
        div ecx
        cmp ax,2
        jae .o5
        mov ax,2
.o5:    pop cx
        cmp ax,cx
        jbe .o4
        mov ax,cx
.o4:    mov dx,si
        call pieces
        mov si,bx
        jmp .o
.oe:    mov ax,[n16]
        sub ax,bp
        mov dl,255
        cmp ax,[n16]
        jne .oe1
        mov cl,[nn_]            ; nothing at all: a whole rest
        mov di,evl
        mov byte [di],0
        mov byte [di+1],16
        mov byte [di+2],255
        mov byte [di+3],0
        mov byte [nn_],1
        jmp short .draw
.oe1:   call pieces
.draw:  mov di,amem             ; ---- draw
        mov cx,96/4
        mov eax,7F7F7F7Fh
        rep stosd
        mov byte [nstem],0
        mov di,evl
        mov cl,[nn_]
        xor ch,ch
        jcxz .r1
.d:     push cx
        push di
        call dev
        pop di
        pop cx
        add di,4
        loop .d
        call stems
.r1:    ret

; AX 16ths from time BP, DL = place of the notes (255 rest): split into values one can write
pieces: push si
        push bx
        xor bh,bh               ; BH = 2: tied to the one before
.l:     or ax,ax
        jz .r
        mov cx,ax
        cmp cx,16
        jbe .t
        mov cx,16
.t:     call .ok
        je .y
        dec cx
        jmp .t
.y:     movzx si,byte [nn_]
        cmp si,40
        jae .n
        inc byte [nn_]
        shl si,2
        push ax
        mov ax,bp
        mov [evl+si],al
        mov [evl+si+1],cl
        mov [evl+si+2],dl
        pop ax
        mov bl,bh
        cmp ax,cx
        je .y1
        or bl,1                 ; tied to the next
.y1:    mov [evl+si+3],bl
.n:     add bp,cx
        sub ax,cx
        mov bh,2
        jmp .l
.r:     pop bx
        pop si
        ret
.ok:    push ax                 ; ZF: length CX can stand at BP
        cmp cx,5
        je .no
        cmp cx,7
        je .no
        cmp cx,8
        jbe .k0
        cmp cx,12
        je .k0
        cmp cx,16
        jne .no
.k0:    mov ax,bp
        and ax,3
        add ax,cx
        cmp ax,4
        jbe .yes
        test bp,3
        jnz .k2
        cmp cx,8
        jb .yes
        test bp,7
        jnz .no
        cmp cx,12
        jne .yes
        or bp,bp
        jz .yes
        jmp short .no
.k2:    cmp cx,4                ; a quarter between two beats
        jne .no
        mov ax,bp
        and ax,7
        cmp ax,2
        je .yes
.no:    or sp,sp
        pop ax
        ret
.yes:   cmp al,al
        pop ax
        ret

; column of time AX in the bar -> CX dots
xof:    push dx
        movzx cx,byte [bw_]
        sub cx,3
        mul cx
        mov cx,[n16]
        shr cx,1
        add ax,cx
        xor dx,dx
        div word [n16]
        add ax,2
        shl ax,3
        add ax,[bx0]
        mov cx,ax
        pop dx
        ret

; one note (or rest) DI
dev:    movzx ax,byte [di]
        call xof
        mov [ex],cx
        mov al,[di+1]
        mov [en],al
        cmp byte [di+2],255
        jne .note
        mov byte [inkf],0
        mov dx,STY+9
        cmp al,16
        je .bar
        mov dx,STY+13
        cmp al,8
        jae .bar
        mov si,b_r4
        mov dx,STY+10
        cmp al,4
        jae .rb
        mov si,b_r8
        mov dx,STY+12
        cmp al,2
        jae .rb
        mov si,b_r16
        mov dx,STY+10
.rb:    call bm
.rd:    mov al,[en]
        call dotted
        jne .r
        mov cx,[ex]
        add cx,12
        mov dx,STY+12
        jmp dot
.r:     ret
.bar:   push cx
        add cx,2
        lea bx,[ecx+9]
        mov al,4
.b1:    call hl
        inc dx
        dec al
        jnz .b1
        pop cx
        jmp .rd
.note:  mov byte [inkf],1
        mov al,[di+3]
        mov [etie],al
        movzx bx,byte [di+2]
        mov [et0],bl
        mov cl,[ocnt+bx]
        mov [ecnt],cl
        shl bx,3
        add bx,opit
        mov [epit],bx
        ; heights
        xor si,si
        xor bp,bp               ; sum
        mov word [ymin],7FFFh
        mov word [ymax],8000h
.h:     mov bx,[epit]
        mov al,[bx+si]
        call keyinfo            ; AX = height, DL sign, BX step
        shl si,1
        mov [eys+si],ax
        shr si,1
        add bp,ax
        cmp ax,[ymin]
        jge .h1
        mov [ymin],ax
.h1:    cmp ax,[ymax]
        jle .h2
        mov [ymax],ax
.h2:    inc si
        mov ax,si
        cmp al,[ecnt]
        jb .h
        mov ax,STY+16           ; stem up ?
        mul si
        cmp bp,ax
        mov byte [eup],1
        jge .u
        mov byte [eup],0
.u:     mov word [elast],7FFFh
        mov byte [e2nd],0
        xor si,si
.p:     shl si,1
        mov ax,[eys+si]
        shr si,1
        mov [eq],ax
        mov dx,STY+40           ; lines below, lines above
.l1:    cmp dx,ax
        jg .l2
        call ledger
        add dx,8
        jmp .l1
.l2:    mov dx,STY-8
.l3:    cmp dx,ax
        jl .l4
        call ledger
        sub dx,8
        jmp .l3
.l4:    mov word [edx_],0
        mov cx,[elast]
        sub cx,ax
        cmp cx,4                ; a step above the last one: on the other side
        jne .l5
        mov word [edx_],8
        mov byte [e2nd],1
.l5:    test byte [etie],2      ; the sign
        jnz .noa
        mov bx,[epit]
        mov al,[bx+si]
        push si
        call keyinfo
        call sign
        pop si
.noa:   push si
        mov si,b_head
        cmp byte [en],8
        jb .hd
        mov si,b_holl
.hd:    mov cx,[ex]
        add cx,[edx_]
        mov dx,[eq]
        sub dx,3
        call bm
        pop si
        mov ax,[eq]
        mov [elast],ax
        cmp word [edx_],0
        je .l6
        mov word [elast],7FFFh
.l6:    mov al,[en]
        call dotted
        jne .l7
        mov cx,[ex]
        add cx,10
        add cx,[edx_]
        mov dx,[eq]
        sub dx,3
        test dl,7               ; (on a line: a little higher)
        mov ax,[eq]
        sub ax,STY
        test al,7
        jz .l8
        add dx,2
.l8:    call dot
.l7:    inc si
        mov ax,si
        cmp al,[ecnt]
        jb .p
        call liveadd
        test byte [etie],1      ; the bow to the next: one, at the outer side
        jz .st
        movzx ax,byte [di]
        add al,[en]
        call xof
        mov bx,cx
        add bx,2
        mov cx,[ex]
        add cx,5
        mov dx,[ymax]
        add dx,6
        mov ax,-1
        cmp byte [eup],0
        jne .t1
        mov dx,[ymin]
        sub dx,6
        mov ax,1
.t1:    call hl
        add dx,ax
        dec cx
        call px
        mov cx,bx
        inc cx
        call px
.st:    cmp byte [en],16
        jae .r2
        movzx bx,byte [nstem]
        inc byte [nstem]
        imul bx,bx,10
        mov ax,[ex]
        mov [stl+bx],ax
        mov ax,[ymin]
        mov [stl+bx+2],ax
        mov ax,[ymax]
        mov [stl+bx+4],ax
        mov al,[en]
        mov [stl+bx+6],al
        mov al,[eup]
        mov [stl+bx+7],al
        mov al,[di]
        shr al,2
        mov [stl+bx+8],al
.r2:    ret
dotted: cmp al,3                ; ZF: with a dot
        je .r
        cmp al,6
        je .r
        cmp al,12
.r:     ret
dot:    call px
        inc cx
        call px
        inc dx
        call px
        dec cx
        jmp px
ledger: push ax
        mov cx,[ex]
        mov bx,cx
        sub cx,2
        add bx,9
        call hl
        pop ax
        ret
; AL = key as written -> AX its height, BX = step (octave*7 + 0-6), DL = 1 sharp, -1 flat, 0
keyinfo: push si
        aam 12
        movzx bx,al
        mov dl,[alsh+bx]
        mov cl,[stsh+bx]
        cmp byte [ksig],0
        jge .1
        mov dl,[alfl+bx]
        mov cl,[stfl+bx]
.1:     mov al,ah
        mov ah,7
        mul ah
        xor ch,ch
        add ax,cx
        mov bx,ax
        mov ax,[topd]
        sub ax,bx
        shl ax,2
        add ax,STY
        pop si
        ret
sign:   mov al,[amem+bx]        ; is a sign needed ? (what held in this bar, else the key)
        cmp al,7Fh
        jne .1
        mov ax,bx
        mov cl,7
        div cl
        movzx si,ah
        mov al,[kalt+si]
.1:     mov [amem+bx],dl
        cmp al,dl
        je .r
        mov si,b_sh
        mov cx,5
        cmp dl,0
        jg .d
        mov si,b_na
        je .d
        mov si,b_flat
        mov cx,8
.d:     mov dx,[eq]
        sub dx,cx
        mov cx,[ex]
        sub cx,8
        call bm
.r:     ret
liveadd: movzx bx,byte [bbuf]   ; for the red colour: from, to, column, rows
        mov al,[nev+bx]
        cmp al,MAXEV
        jae .r
        inc byte [nev+bx]
        xor ah,ah
        imul si,ax,12
        or bl,bl
        jz .1
        add si,MAXEV*12
.1:     push es
        mov ax,EVS
        mov es,ax
        movzx eax,byte [di]
        call .tick
        mov [es:si],eax
        movzx eax,byte [di]
        movzx ecx,byte [en]
        add eax,ecx
        call .tick
        mov [es:si+4],eax
        mov ax,[ex]
        shr ax,3
        mov [es:si+8],al
        mov al,[bslot]
        mov ah,6
        mul ah
        add al,3
        mov cl,al
        mov ax,[ymin]
        sub ax,3
        jns .2
        xor ax,ax
.2:     shr ax,4
        add al,cl
        mov [es:si+9],al
        mov ax,[ymax]
        add ax,3
        jns .3
        xor ax,ax
.3:     shr ax,4
        add al,cl
        mov [es:si+10],al
        mov al,[e2nd]
        mov [es:si+11],al
        pop es
.r:     ret
.tick:  movzx ecx,word [divi]
        imul eax,ecx
        shr eax,2
        add eax,[bs0]
        ret

; stems, flags, beams: beat by beat
stems:  mov byte [inkf],1
        xor si,si
        mov al,[nstem]
        xor ah,ah
        imul ax,ax,10
        mov [ste],ax
.g:     cmp si,[ste]
        jae .r
        mov di,si               ; SI .. DI = one beat
        mov al,[stl+si+8]
        xor cx,cx               ; how many can be joined
        mov byte [bup],2
.g1:    cmp di,[ste]
        jae .g2
        cmp [stl+di+8],al
        jne .g2
        cmp byte [stl+di+6],4
        jae .g3
        inc cx
        cmp byte [bup],2
        jne .g3
        mov ah,[stl+di+7]
        mov [bup],ah
.g3:    add di,10
        jmp .g1
.g2:    mov [bcnt],cl
        mov word [bend_],7FFFh  ; where the beam is
        cmp byte [bup],1
        je .e0
        mov word [bend_],8000h
.e0:    mov bx,si
.e1:    mov ax,[stl+bx+2]       ; each one: x and end of the stem
        mov cl,[stl+bx+7]
        cmp byte [bcnt],2
        jb .e2
        cmp byte [stl+bx+6],4
        jae .e2
        mov cl,[bup]
        mov [stl+bx+7],cl
.e2:    sub ax,24
        or cl,cl
        jnz .e3
        mov ax,[stl+bx+4]
        add ax,24
.e3:    cmp ax,0
        jge .e4
        xor ax,ax
.e4:    cmp ax,95
        jle .e5
        mov ax,95
.e5:    cmp byte [stl+bx+6],4
        jae .e8
        cmp byte [bup],1
        jne .e6
        cmp ax,[bend_]
        jge .e8
        jmp short .e7
.e6:    cmp ax,[bend_]
        jle .e8
.e7:    mov [bend_],ax
.e8:    call .stem
        add bx,10
        cmp bx,di
        jb .e1
        cmp byte [bcnt],2
        jb .next
        ; the stems up to the beam, and the beam
        mov word [bx1],NONE
        mov bx,si
.b1:    cmp byte [stl+bx+6],4
        jae .b2
        mov ax,[bend_]
        call .stem
        mov cx,[stl+bx]
        cmp byte [bup],0
        je .b3
        add cx,7
.b3:    mov [bx2],cx
        cmp word [bx1],NONE
        jne .b4
        mov [bx1],cx
.b4:    cmp byte [stl+bx+6],1   ; 16ths: a second beam
        jne .b2
        mov dx,bx               ; the next one is a 16th, too ?
        add dx,10
        cmp dx,di
        jae .b5
        push bx
        mov bx,dx
        cmp byte [stl+bx+6],1
        mov dx,[stl+bx]
        pop bx
        jne .b5
        cmp byte [bup],0
        je .b6
        add dx,7
.b6:    mov ax,cx
        jmp short .b8
.b5:    cmp cx,[bx1]            ; else a short piece
        je .b7
        mov ax,cx
        sub ax,6
        mov dx,cx
        jmp short .b8
.b7:    mov ax,cx
        mov dx,cx
        add dx,6
.b8:    push bx
        mov cx,ax
        mov bx,dx
        mov dx,[bend_]
        add dx,5
        cmp byte [bup],0
        jne .b9
        sub dx,12
.b9:    call .thick
        pop bx
.b2:    add bx,10
        cmp bx,di
        jb .b1
        mov cx,[bx1]
        mov bx,[bx2]
        mov dx,[bend_]
        cmp byte [bup],0
        jne .ba
        sub dx,2
.ba:    call .thick
.next:  mov si,di
        jmp .g
.r:     ret
.thick: call hl
        inc dx
        call hl
        inc dx
        jmp hl
.stem:  push bx                 ; stem of BX up to height AX; alone: with its flags
        push si
        push di
        mov di,ax
        mov cx,[stl+bx]
        push bx
        cmp byte [stl+bx+7],0
        je .s1
        add cx,7
        mov dx,ax               ; up: from its end to the lowest head
        mov bx,[stl+bx+4]
        jmp short .s4
.s1:    mov dx,[stl+bx+2]       ; down: from the highest head to its end
        mov bx,ax
.s4:    call vl
        pop bx
        cmp byte [stl+bx+6],4
        jae .s9
        cmp byte [bcnt],2
        jae .s9
        mov dx,di
        inc cx
        mov si,b_fl
        cmp byte [stl+bx+7],0
        jne .s5
        mov si,b_fd
        sub dx,6
.s5:    call bm
        cmp byte [stl+bx+6],1
        jne .s9
        add dx,6
        cmp byte [stl+bx+7],0
        jne .s6
        sub dx,12
.s6:    call bm
.s9:    pop di
        pop si
        pop bx
        ret

; ---- dots. CX = x, DX = y
px:     cmp cx,640
        jae .r
        cmp dx,96
        jae .r
        push ax
        push bx
        push di
        push es
        mov ax,SCN
        mov es,ax
        mov bx,cx
        shr bx,3
        mov ax,dx
        imul di,ax,80
        add di,bx
        shr ax,4
        imul ax,ax,80
        add bx,ax
        mov al,[inkf]
        or [es:bx+INKO],al
        push cx
        and cl,7
        mov al,80h
        shr al,cl
        pop cx
        or [es:di],al
        pop es
        pop di
        pop bx
        pop ax
.r:     ret
hl:     push cx                 ; CX .. BX at DX
.l:     cmp cx,bx
        jg .r
        call px
        inc cx
        jmp .l
.r:     pop cx
        ret
vl:     push dx                 ; DX .. BX at CX
.l:     cmp dx,bx
        jg .r
        call px
        inc dx
        jmp .l
.r:     pop dx
        ret
bm:     push ax                 ; shape SI at CX DX
        push bx
        push cx
        push dx
        push si
        mov bl,[si+1]
        add si,2
.y:     lodsd
        push cx
.x:     add eax,eax
        jnc .n
        call px
.n:     inc cx
        or eax,eax
        jnz .x
        pop cx
        inc dx
        dec bl
        jnz .y
        pop si
        pop dx
        pop cx
        pop bx
        pop ax
        ret

; ---- the staff -> cells of the page
cells:  mov byte [cr_],0
.r:     mov al,[bslot]
        mov ah,6
        mul ah
        add al,[cr_]
        cmp al,18
        jae .e
        mov ah,80
        mul ah
        add ax,ax
        mov [cdst],ax
        cmp byte [bbuf],0
        je .r1
        add word [cdst],PAGEB
.r1:    mov byte [cc_],0
.c:     mov ax,SCN
        mov es,ax
        mov al,[cr_]
        xor ah,ah
        imul di,ax,1280
        movzx bx,byte [cc_]
        add di,bx
        mov si,pat
        mov cx,16
        xor ah,ah
.g:     mov al,[es:di]
        mov [si],al
        or ah,al
        inc si
        add di,80
        loop .g
        mov dx,0720h
        or ah,ah
        jz .put
        mov al,[cr_]
        xor ah,ah
        imul di,ax,80
        add di,bx
        mov dh,7
        cmp byte [es:di+INKO],0
        je .f
        mov dh,0Fh
.f:     call find
        mov dl,al
.put:   mov ax,SCT
        mov es,ax
        mov di,[cdst]
        mov [es:di],dx
        add word [cdst],2
        inc byte [cc_]
        cmp byte [cc_],80
        jb .c
        inc byte [cr_]
        cmp byte [cr_],6
        jb .r
.e:     push cs
        pop es
        ret
drop:   push bx                 ; a page that was begun is given up
        xor bx,bx
.l:     and byte [tuse+bx],1
        cmp byte [tst+bx],2
        jne .n
        mov byte [tst+bx],3
.n:     inc bx
        cmp bx,NTILE
        jb .l
        pop bx
        ret
find:   push dx                 ; [pat] -> AL = its character
        mov ax,SCT
        mov es,ax
        mov di,2*PAGEB
        xor bx,bx
        mov eax,[pat+4]
        mov edx,[pat+8]
.l:     cmp [es:di+4],eax
        jne .n
        cmp [es:di+8],edx
        jne .n
        mov ebp,[pat]
        cmp [es:di],ebp
        jne .n
        mov ebp,[pat+12]
        cmp [es:di+12],ebp
        jne .n
        cmp byte [tst+bx],3
        jne .y
.n:     add di,16
        inc bx
        cmp bx,NTILE
        jb .l
        ; ---- a new one. With 9 dots only C0-DF join their right neighbour: those are first in the
        ; list, for patterns that reach the right edge
        mov cl,0                ; a character that no page uses
.try:   call .edge
        jnz .e1
        mov bx,NTILE-1
.d1:    cmp [tuse+bx],cl
        je .got
        dec bx
        jns .d1
        jmp short .none
.e1:    push cx                 ; the empty staff has the first five for itself
        mov si,pat
        mov cx,16
        xor bx,bx
.pl:    lodsb
        or al,al
        jz .pl1
        cmp al,0FFh
        je .pl1
        mov bx,5
.pl1:   loop .pl
        pop cx
.d2:    cmp [tuse+bx],cl
        je .got
        inc bx
        cmp bx,NTILE
        jb .d2
.none:  inc cl                  ; one of the page on the screen: loaded when it goes
        cmp cl,1
        je .try
        jmp short .full
.got:   mov al,1
        or cl,cl
        jz .g1
        inc al
.g1:    mov [tst+bx],al
        mov di,bx
        shl di,4
        add di,2*PAGEB
        mov si,pat
        mov cx,8
        rep movsw
.y:     or byte [tuse+bx],2
        mov al,[tcodes+bx]
        pop dx
        ret
.edge:  push cx                 ; ZF = 0: a dot at the right edge
        mov si,pat
        mov cx,16
        xor al,al
.ed:    or al,[si]
        inc si
        loop .ed
        pop cx
        test al,1
        ret
.full:  mov byte [tfull],1      ; no character left: the one that looks most like it
        mov di,2*PAGEB
        xor bx,bx
        mov dx,0FFFFh
        mov word [fbest],0
.f1:    test byte [tuse+bx],2
        jz .f3
        push bx
        xor ah,ah
        xor si,si
.f2:    mov bl,[pat+si]
        xor bl,[es:di]
        inc di
        xor bh,bh
        add ah,[popc+bx]
        inc si
        cmp si,16
        jb .f2
        sub di,16
        pop bx
        mov al,ah
        xor ah,ah
        cmp ax,dx
        jae .f3
        mov dx,ax
        mov [fbest],bx
.f3:    add di,16
        inc bx
        cmp bx,NTILE
        jb .f1
        mov bx,[fbest]
        jmp .y

; ---- characters
planes: pushf                   ; the CPU sees plane 2
        cli
        mov dx,3C4h
        mov ax,0402h
        out dx,ax
        mov ax,0604h
        out dx,ax
        mov dx,3CEh
        mov ax,0204h
        out dx,ax
        mov ax,0005h
        out dx,ax
        mov ax,0406h
        out dx,ax
        popf
        ret
planet: pushf                   ; text again
        cli
        mov dx,3C4h
        mov ax,0302h
        out dx,ax
        mov ax,0204h
        out dx,ax
        mov dx,3CEh
        mov ax,0004h
        out dx,ax
        mov ax,1005h
        out dx,ax
        mov ax,0E06h
        out dx,ax
        popf
        ret
fontcopy: mov cx,256            ; how many dots are in a byte
        xor bx,bx
.b:     mov al,bl
        xor ah,ah
.b1:    shr al,1
        adc ah,0
        or al,al
        jnz .b1
        mov [popc+bx],ah
        inc bx
        loop .b
        ret
upload: push si                 ; the patterns with [tst] = AL -> the VGA
        push di
        push es
        push bx
        mov cl,al
        call planes
        mov ax,0A000h
        mov es,ax
        mov ax,SCT
        mov fs,ax
        xor bx,bx
.l:     cmp [tst+bx],cl
        jne .n
        mov byte [tst+bx],0
        mov si,bx
        shl si,4
        add si,2*PAGEB
        movzx di,byte [tcodes+bx]
        shl di,5
        push cx
        mov cx,16
.c:     mov al,[fs:si]
        mov [es:di],al
        inc si
        inc di
        loop .c
        pop cx
.n:     inc bx
        cmp bx,NTILE
        jb .l
        call planet
        pop bx
        pop es
        pop di
        pop si
        ret
vsync:  push ax
        push cx
        push dx
        mov dx,3DAh
        mov cx,0FFFFh
.1:     in al,dx
        test al,8
        jz .2
        loop .1
.2:     mov cx,0FFFFh
.3:     in al,dx
        test al,8
        jnz .4
        loop .3
.4:     pop dx
        pop cx
        pop ax
        ret
flip:   cmp byte [flipq],0       ; the page is turned: its last characters, then (caller) its cells
        je .r
        mov byte [flipq],0
        cmp byte [scr],2
        jne .r
        call vsync
        mov al,2
        call upload
        xor bx,bx
.l:     shr byte [tuse+bx],1
        inc bx
        cmp bx,NTILE
        jb .l
.r:     ret
scoreon: xor bx,bx              ; the score begins: all characters of the list are free
.l:     mov byte [tuse+bx],0
        mov byte [tst+bx],3
        inc bx
        cmp bx,NTILE
        jb .l
        mov word [dpage],NONE
        mov word [dpage+2],NONE
        mov byte [flipq],0
        call pinval
        call stvsee
        mov ax,0B800h           ; nothing on the screen may use them now
        mov es,ax
        call vsync
        mov di,320
        mov cx,18*80
        mov ax,0720h
        rep stosw
        mov ax,WORK
        mov es,ax
        mov di,1000h+320
        mov cx,18*80
        mov ax,0720h
        rep stosw
        push cs
        pop es
        cmp byte [wide8],0
        jne dots8
        ret
scoreoff: cmp byte [wide8],0    ; and ends: the usual characters again
        je .1
        call dots9
.1:     jmp glyphs0
; characters 8 dots wide (no gaps between the lines), and 9 dots again
dots8:  call vsync
        pushf
        cli
        mov dx,3C4h
        mov ax,0100h
        out dx,ax
        mov al,1
        out dx,al
        inc dx
        in al,dx
        or al,1
        out dx,al
        mov dx,3CCh
        in al,dx
        and al,0F3h             ; 25 MHz
        mov dx,3C2h
        out dx,al
        mov dx,3C4h
        mov ax,0300h
        out dx,ax
        mov ah,0
        call pan
        popf
        ret
dots9:  call vsync
        pushf
        cli
        mov dx,3C4h
        mov ax,0100h
        out dx,ax
        mov al,1
        out dx,al
        inc dx
        in al,dx
        and al,0FEh
        out dx,al
        mov dx,3CCh
        in al,dx
        and al,0F3h
        or al,4                 ; 28 MHz
        mov dx,3C2h
        out dx,al
        mov dx,3C4h
        mov ax,0300h
        out dx,ax
        mov ah,8
        call pan
        popf
        ret
pan:    mov dx,3DAh             ; AH = shift of the picture
        in al,dx
        mov dx,3C0h
        mov al,13h
        out dx,al
        mov al,ah
        out dx,al
        mov al,20h
        out dx,al
        ret
