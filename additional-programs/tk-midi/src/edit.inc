; edit.inc - the edit mode of the piano roll ([F2] in the roll)
;   the + stands on the line of "now": up / down moves it, left / right moves the music under it
;   a note that is held is not in the table: g0 g1; go0 go1 = as it was (NOTE_ = there was none)
NOTE_   equ 0FFFFFFFFh
MAXU    equ 1000
EXTU    equ EXTB+10000h         ; undo: 1000 x 16 bytes (before, after)

editon: mov byte [edit],1
        xor al,al
        mov [rev],al
        mov [foc],al
        mov [egrab],al
        mov byte [vman],1
        mov byte [force],1
        call ehover.any         ; a note under the line ? there is the +
        jnc .1
        mov al,[ekey]           ; else where it was, or in the middle
        mov ah,[vtop]
        sub ah,al
        cmp ah,2*VR
        jb .r
        mov al,[vtop]
        sub al,VR
.1:     mov [ekey],al
.r:     jmp esee
editoff: call release
        mov byte [edit],0
        cmp byte [solo],0
        je .1
        mov byte [solo],0
        call facall
.1:     mov byte [force],1
        call mkscore            ; the score of what there is now
        call pinval
        call stvsee
        jmp vrange

; highest and lowest key of the track -> [rhi_] [rlo_]
vrange: mov dx,007Fh            ; DL low, DH high
        xor bx,bx
.l:     cmp bx,[nn]
        jae .e
        push dx
        call getnote
        mov ecx,edx
        pop dx
        call mine
        jne .n
        shr ecx,16
        cmp cl,dl
        jae .a
        mov dl,cl
.a:     cmp cl,dh
        jbe .n
        mov dh,cl
.n:     inc bx
        jmp .l
.e:     cmp dl,dh
        jbe .s
        mov dx,3C3Ch
.s:     mov [rlo_],dl
        mov [rhi_],dh
        ret
; the roll: AL = +12 / -12 keys, half an octave beyond the notes at most
vscroll: mov byte [vman],1
        cbw
        mov cx,ax
        call trans
        cbw
        mov bx,ax
        mov al,[rhi_]
        mov ah,0
        add ax,bx
        add ax,6                ; the top row: highest note and half an octave
        mov dl,[rlo_]
        mov dh,0
        add dx,bx
        add dx,2*VR-1-6
        cmp ax,dx
        jge .1
        xchg ax,dx
.1:     mov bl,[vtop]           ; DX ... AX
        mov bh,0
        add bx,cx
        cmp bx,ax
        jle .2
        mov bx,ax
.2:     cmp bx,dx
        jge .3
        mov bx,dx
.3:     cmp bx,127
        jle .4
        mov bx,127
.4:     cmp bx,2*VR-1
        jge .5
        mov bx,2*VR-1
.5:     mov [vtop],bl
        ret
; are there notes above / below what is seen ?
varrow: call trans
        mov ah,[rhi_]
        add ah,al
        push ax
        cmp ah,[vtop]
        jle .1
        mov dx,0300h+VL-1
        mov ax,0E18h
        call one
.1:     pop ax
        add al,[rlo_]
        mov ah,[vtop]
        sub ah,2*VR-1
        cmp al,ah
        jge .2
        mov dx,(2+VR)*256+VL-1
        mov ax,0E19h
        call one
.2:     ret

songkey: call trans             ; -> AL = the key of the song at the +, CF = 1: there is none
        neg al
        add al,[ekey]
        cmp al,128
        cmc
        ret
; the note of the track under the + -> [ehov]
ehover: mov word [ehov],NONE
        cmp byte [edit],0
        je .r
        mov al,[playing]
        or al,[egrab]
        jnz .r
        call songkey
        jc .r
        mov [ekk],al
.go:    mov eax,[curt]
        call t2c
        mov [ec_],eax
        mov eax,[curt]
        call lookback
.l:     cmp bx,[nn]
        jae .r
        call getnote
        call mine
        jne .n
        push eax
        and eax,0FFFFFFh
        call t2c
        cmp eax,[ec_]
        ja .end
        mov ecx,eax
        movzx eax,dx
        call t2c
        or eax,eax
        jnz .1
        inc ax
.1:     add ecx,eax
        pop eax
        cmp ecx,[ec_]
        jbe .n
        shr edx,16
        cmp byte [ekk],0FFh     ; (any key)
        je .hit
        cmp dl,[ekk]
        jne .n
.hit:   mov [ehov],bx
.n:     inc bx
        jmp .l
.end:   pop eax
.r:     ret
.any:   mov word [ehov],NONE    ; -> AL = key on the screen of a note under the line, CF = 1: none
        mov byte [ekk],0FFh
        call .go
        mov bx,[ehov]
        cmp bx,NONE
        stc
        je .r
        call getnote
        shr edx,16
        call trans
        add al,dl
        clc
        ret

; ---- the table above 1 MB
nfind:  mov [u4],eax            ; note EAX EDX -> BX, CF = 1: not there
        and eax,0FFFFFFh
        mov ecx,eax
        call lower
.l:     cmp bx,[nn]
        jae .no
        push edx
        call getnote
        mov esi,edx
        pop edx
        cmp eax,[u4]
        jne .n
        cmp esi,edx
        je .yes
.n:     and eax,0FFFFFFh
        cmp eax,ecx
        ja .no
        inc bx
        jmp .l
.yes:   clc
        ret
.no:    stc
        ret
ncount: push ebx                ; EAX = dword 0 -> BX = 2 * channel
        shr eax,23
        and ax,1Eh
        mov si,ax
        pop ebx
        ret
ndel:   call getnote            ; BX = number: out of the table
        call ncount
        dec word [c_cnt+si]
        movzx eax,bx
        lea edi,[EXTN+eax*8]
        lea esi,[edi+8]
        movzx ecx,word [nn]
        dec word [nn]
        sub ecx,eax
        dec ecx
        jz .1
        call import.down
.1:     jmp cinit
nins:   push eax                ; EAX EDX = note: into the table
        push edx
        mov [u4],eax
        call ncount
        inc word [c_cnt+si]
        mov eax,[u4]
        and eax,0FFFFFFh
        call lower
        movzx eax,bx
        movzx ecx,word [nn]
        lea esi,[EXTN+ecx*8-4]  ; the rest one place up, from the end
        lea edi,[esi+8]
        sub ecx,eax
        add ecx,ecx
.l:     jecxz .e
        mov edx,512
        cmp ecx,edx
        jae .1
        mov edx,ecx
.1:     sub ecx,edx
        pushf
        cli
        call unreal
.c:     a32 mov eax,[fs:esi]
        a32 mov [fs:edi],eax
        sub esi,4
        sub edi,4
        dec dx
        jnz .c
        popf
        jmp .l
.e:     inc word [nn]
        pop edx
        pop eax
        movzx edi,bx
        lea edi,[EXTN+edi*8]
        call extw
        push eax
        push edx
        and eax,0FFFFFFh        ; does the song get longer ?
        movzx edx,dx
        add eax,edx
        cmp eax,[tend]
        jbe .2
        mov [tend],eax
        call timesx
.2:     pop edx
        mov eax,edx
        add edi,4
        call extw
        pop eax
        jmp cinit
echg:   mov byte [dirty],1      ; after a change: chords, next note
        mov byte [emod],1
        mov eax,[curt]
        jmp seek

preview: cmp byte [pvcnt],0     ; the held note sounds a little
        je .1
        call pvoff
.1:     movzx bx,byte [ech]
        mov cl,[g1+2]
        mov ch,[g1+3]
        mov [pvch],bl
        mov [pvkey],cl
        mov byte [pvcnt],200
        mov byte [c_vol+bx],100 ; it is heard even when the track is off or its volume is down
        mov byte [c_exp+bx],127
        call chgain
        add bx,bx
        mov word [m_fac+bx],256
        shr bx,1
        jmp sound

; ---- what the keys do
grab:   cmp byte [playing],0
        jne .r
        call ehover
        mov bx,[ehov]
        cmp bx,NONE
        je .r
        call getnote
        mov [g0],eax
        mov [g1],edx
        mov [go0],eax
        mov [go1],edx
        and eax,0FFFFFFh
        mov ecx,eax
        mov eax,[curt]
        call t2c
        call c2t
        sub ecx,eax
        mov [goff],ecx          ; its start, seen from the +
        mov al,[emod]
        push ax
        call ndel
        mov byte [egrab],1
        call echg
        pop ax
        mov [emod],al
        call preview
.r:     ret
release: cmp byte [egrab],0
        je .r
        mov byte [egrab],0
        mov eax,[g0]
        mov edx,[g1]
        call nins
        mov eax,[g0]
        cmp eax,[go0]
        jne .c
        mov eax,[g1]
        cmp eax,[go1]
        je .same
.c:     call upush
        call echg
        jmp vrange
.same:  mov byte [dirty],1      ; (nothing has changed)
        mov eax,[curt]
        jmp seek
.r:     ret
eadd:   mov al,[playing]
        or al,[egrab]
        jnz .r
        cmp word [nn],MAXN
        jae .r
        call songkey
        jc .r
        push ax
        call ehover
        pop ax
        cmp word [ehov],NONE
        jne .r
        movzx ecx,al
        shl ecx,16
        mov ax,[divi]
        shr ax,1
        mov cx,ax
        mov [g1],ecx            ; key, length: an 8th
        mov eax,[curt]
        call t2c
        call c2t
        movzx edx,byte [ech]
        shl edx,24
        or edx,eax
        mov [g0],edx
        call lower              ; as loud as the note before
        mov cl,96
        mov si,2000
.v:     or bx,bx
        jz .v1
        dec bx
        push cx
        call getnote
        pop cx
        call mine
        je .v2
        dec si
        jnz .v
        jmp short .v1
.v2:    shr edx,24
        mov cl,dl
.v1:    mov [g1+3],cl
        mov dword [go0],NOTE_
        mov dword [goff],0
        mov byte [egrab],1
        mov byte [force],1
        jmp preview
.r:     ret
edel:   cmp byte [egrab],0
        je .r
        mov byte [egrab],0
        mov byte [force],1
        cmp dword [go0],NOTE_   ; it was new: as if nothing had been
        je .r
        mov dword [g0],NOTE_
        call upush
        call echg
        jmp vrange
.r:     ret
elen:   cmp byte [egrab],0      ; DL = 1 / -1: a 16th longer, shorter
        je .r
        movzx ecx,word [divi]
        shr ecx,2
        movzx eax,word [g1]
        or dl,dl
        js .s
        add eax,ecx
        cmp eax,0FFFFh
        ja .r
        jmp short .1
.s:     sub eax,ecx
        jbe .r
.1:     mov [g1],ax
        mov byte [force],1
.r:     ret
eside:  movsx ecx,dl            ; DL = 1 / -1: a 16th to the side
        mov eax,[curt]
        call t2c
        add eax,ecx
        js .r
        call c2t
        cmp eax,[tend]
        ja .r
        cmp byte [egrab],0
        je .1
        mov ecx,eax
        add ecx,[goff]
        js .r
        cmp ecx,0F00000h
        ja .r
        mov edx,[g0]
        and edx,0FF000000h
        or edx,ecx
        mov [g0],edx
.1:     jmp seek
.r:     ret
eupdn:  mov al,[ekey]           ; DL = 1 / -1: a key up, down
        add al,dl
        cmp al,128
        jae .r
        push ax
        call trans
        mov ah,al
        pop bx
        mov al,bl
        sub al,ah
        cmp al,128
        jae .r
        mov [ekey],bl
        mov byte [force],1
        push ax
        call esee
        pop ax
        cmp byte [egrab],0
        je .r
        mov [g1+2],al
        jmp preview
.r:     ret
esee:   mov al,[ekey]           ; the + is always seen
        cmp al,[vtop]
        jbe .1
        mov [vtop],al
        ret
.1:     add al,2*VR-1
        cmp al,[vtop]
        jae .r
        mov [vtop],al
.r:     ret

; ---- undo
uaddr:  movzx edi,word [upos]
        shl edi,4
        add edi,EXTU
        ret
upush:  call uaddr
        mov eax,[go0]
        call extw
        add edi,4
        mov eax,[go1]
        call extw
        add edi,4
        mov eax,[g0]
        call extw
        add edi,4
        mov eax,[g1]
        call extw
        call unext
        mov word [rcount],0
        cmp word [ucount],MAXU
        jae .r
        inc word [ucount]
.r:     ret
unext:  inc word [upos]
        cmp word [upos],MAXU
        jb .r
        mov word [upos],0
.r:     ret
uget:   call uaddr
        mov si,u0
.l:     call extr
        mov [si],eax
        add edi,4
        add si,4
        cmp si,u0+16
        jb .l
        ret
estop:  call release
        cmp byte [playing],0
        je .r
        call toggle
.r:     ret
undo:   call estop
        cmp word [ucount],0
        je .r
        dec word [ucount]
        inc word [rcount]
        dec word [upos]
        jns .1
        mov word [upos],MAXU-1
.1:     call uget
        mov eax,[u0+8]
        mov edx,[u0+12]
        mov ecx,[u0]
        mov ebp,[u0+4]
        jmp short uswap
.r:     ret
redo:   call estop
        cmp word [rcount],0
        je .r
        dec word [rcount]
        inc word [ucount]
        call uget
        call unext
        mov eax,[u0]
        mov edx,[u0+4]
        mov ecx,[u0+8]
        mov ebp,[u0+12]
        jmp short uswap
.r:     ret
uswap:  cmp eax,PROG_
        je sndset
        mov [g0],ecx            ; EAX EDX out, ECX EBP in; then the + goes there
        mov [g1],ebp
        cmp eax,NOTE_
        je .in
        push eax
        push edx
        call nfind
        jc .n
        call ndel
.n:     pop edx
        pop eax
.in:    cmp dword [g0],NOTE_
        je .see
        mov eax,[g0]
        mov edx,[g1]
        call nins
        mov eax,[g0]
        mov edx,[g1]
.see:   push eax
        push edx
        call echg
        call vrange
        pop edx
        pop eax
        push eax                ; its track
        shr eax,24
        and al,15
        cmp al,[ech]
        je .same
        xor bx,bx
.f:     cmp [list+bx],al
        je .f1
        inc bx
        cmp bl,[nlist]
        jb .f
        jmp short .same
.f1:    mov [sel],bl
        push edx
        call setsel
        call facall
        call vrange
        pop edx
.same:  shr edx,16
        call trans
        add al,dl
        cmp al,128
        jae .k
        mov [ekey],al
.k:     call esee
        pop eax
        and eax,0FFFFFFh
        call t2c
        call c2t
        jmp seek

; ---- the keys of the edit mode
edkeys: mov dl,1
        cmp ah,48h
        je eupdn
        cmp ah,4Dh
        je .side
        cmp ah,74h
        je elen
        neg dl
        cmp ah,50h
        je eupdn
        cmp ah,4Bh
        je .side
        cmp ah,73h
        je elen
        cmp ah,53h
        je edel
        cmp al,8
        je edel
        cmp al,27
        je editoff
        cmp al,13
        je .play
        cmp al,' '
        je .sel
        cmp ah,52h
        je eadd
        cmp al,'a'
        je eadd
        cmp al,'A'
        je eadd
        cmp al,9
        je .solo
        cmp ah,3Ch
        je editoff
        cmp ah,3Bh
        je .v
        cmp ah,3Dh
        je .v
        cmp ah,3Eh
        je undo
        cmp ah,3Fh
        je redo
        cmp ah,42h
        je sndsw
        cmp ah,43h
        je openld
        cmp ah,44h
        je opensv
        ret
.v:     sub ah,3Bh
        jmp setview
.side:  cmp byte [playing],0    ; while it plays: bars, as always
        je eside
        jmp barmove
.sel:   cmp byte [egrab],0
        jne release
        jmp grab
.play:  call release
        jmp toggle
.start: call release
        mov byte [playing],0
        call relall
        xor eax,eax
        jmp seek
.solo:  xor byte [solo],1
        mov byte [force],1
        jmp facall
; Shift = to the start, Alt = the sound (AH = newly pressed)
edmods: test ah,3               ; to the start; not while a note is held
        jz .1
        cmp byte [egrab],0
        je edkeys.start
        ret
.1:     test ah,8
        jnz sndwin
        ret

; ---- the panel (rows 21-23): what can be done now
epanel: mov ah,0Fh
        cmp byte [egrab],0
        je .e
        mov bl,9
        PUT 21,41,9,k_space
        PUT 21,49,0Fh,e_rel
        PUT 21,57,9,e_ctrl
        mov byte [es:di-5],7
        PUT 21,67,0Fh,e_len
        PUT 23,41,9,e_arr
        PUT 23,49,0Fh,e_move
        PUT 23,57,9,e_kdel
        PUT 23,67,0Fh,e_del
        ret
.e:     mov cx,0F09h            ; Shift: a note must be there
        cmp word [ehov],NONE
        jne .1
        mov cx,0808h
.1:     mov ah,cl
        mov dx,1529h
        mov si,k_space
        call txt
        mov ah,ch
        mov dx,1531h
        mov si,e_grab
        call txt
        call cansnd             ; Alt: the sound
        mov cx,0F09h
        je .5
        mov cx,0808h
.5:     mov ah,cl
        mov dx,1539h
        mov si,k_alt
        call txt
        mov ah,ch
        mov dx,1543h
        mov si,e_snd
        call txt
        mov cx,0F09h            ; Ins: no note may be there
        cmp byte [playing],0
        jne .2
        cmp word [ehov],NONE
        je .3
.2:     mov cx,0808h
.3:     mov ah,cl
        mov dx,1739h
        mov si,k_ins
        call txt
        mov ah,ch
        mov dx,1743h
        mov si,e_add
        call txt
        PUT 23,41,9,k_tab
        mov ah,0Fh
        cmp byte [solo],0
        je .4
        mov ah,0Eh
.4:     mov dx,1731h
        mov si,e_solo
        jmp txt
eline:  PUT 24,1,9,k_f1         ; the last line
        PUT 24,12,0Eh,k_f2
        PUT 24,23,9,k_f3
        mov ah,9
        cmp word [ucount],0
        jne .1
        cmp byte [egrab],0
        jne .1
        mov ah,8
.1:     mov dx,1822h
        mov si,e_undo
        call txt
        mov ah,9
        cmp word [rcount],0
        jne .2
        mov ah,8
.2:     mov dx,182Dh
        mov si,e_redo
        jmp txt

; the + in row [vr] of the roll
eplus:  mov al,[vtop]
        sub al,[ekey]
        mov ah,al
        shr al,1
        cmp al,[vr]
        jne .r
        and ah,1
        mov al,[rowb+VNOW]      ; AL = colour of the note there
        cmp ah,0
        je .1
        mov al,[rowb+VW+VNOW]
.1:     mov ch,170
        add ch,ah
        or al,al
        jz .2
        add ch,2                ; on a note: cut out of it
        jmp short .3
.2:     mov al,0Fh
.3:     mov bl,al               ; (behind it black, as behind the whole line)
        mov dh,[vr]
        add dh,3
        mov dl,VL+VNOW
        mov al,ch
        mov ah,bl
        jmp one
.r:     ret

e_grab  db 'Select',0
e_rel   db 'Set',0
e_ctrl  db '[Ctrl]+',1Bh,1Ah,0
e_len   db 'Length',0
e_arr   db 1Bh,1Ah,18h,19h,0
e_move  db 'Move',0
e_kdel  db '[Del]',0
e_del   db 'Delete',0
e_add   db 'Add',0
k_ins   db '[Ins]',0
e_snd   db 'Instrument',0
e_solo  db 'Solo',0
e_undo  db '[F4] Undo',0
e_redo  db '[F5] Redo',0
k_edit  db '[F2] Edit',0
