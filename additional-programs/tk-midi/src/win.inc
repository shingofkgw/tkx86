; win.inc - the windows on the main picture (Load, Save, messages), loading and saving
; [win] 0 none 1 from where 2 USB 3 drawer to load 4 drawer to save 5 message 6 over the old song ? 8 changes not saved 9 saved 10 sound
FLIST   equ 6E00h               ; the .mid files: cluster, size, name 40   (free after loading)
MAXF    equ 80
DTOP    equ 3                   ; the drawer window, as in BALUS
DLEFT   equ 22
DRIGHT  equ 57
DBOT    equ 18

box:    mov [wt],dh             ; rows DH-CH, columns DL-CL
        mov [wl],dl
        mov [wb],ch
        mov [wr_],cl
        sub cl,dl
        inc cl
        mov ch,0
        mov [ww],cx
.r:     mov dl,[wl]
        mov cx,[ww]
        mov ax,0F20h
        call fill
        mov dl,[wl]
        mov ax,09B3h
        call one
        mov dl,[wr_]
        mov ax,09B3h
        call one
        inc dh
        cmp dh,[wb]
        jbe .r
        mov dh,[wt]
        mov bx,0BFDAh
        call .h
        mov dh,[wb]
        mov bx,0D9C0h
.h:     mov dl,[wl]
        mov cx,[ww]
        mov ax,09C4h
        call fill
        mov ah,9
        mov al,bl
        call one
        mov dl,[wr_]
        mov ah,9
        mov al,bh
        jmp one

dwin:   mov al,[win]
        cmp al,1
        jb .r
        je .src
        cmp al,3
        jb .usb
        cmp al,5
        jb .drw
        je .msg
        cmp al,8
        jb .drw
        je .lose
        cmp al,10
        jb .drw
        jmp sndraw
.r:     ret
.lose:  mov dx,0718h            ; ---- the changes
        mov cx,0E35h
        call box
        PUT 9,28,0Fh,w_lose
        mov si,w_sq
        cmp byte [after],1
        je .q1
        mov si,w_sl
.q1:    mov bl,0
        mov dx,0B1Ch
        mov al,[qsel]
        call .opt2
        mov si,w_qq
        cmp byte [after],1
        je .q2
        mov si,w_ql
.q2:    mov bl,1
        mov dx,0C1Ch
        mov al,[qsel]
        jmp .opt2
.msg:   mov si,[wmsg]           ; ---- a message: two lines, the window as wide as they are
        call .len
        mov bl,cl
        call .len
        cmp cl,bl
        jae .g1
        mov cl,bl
.g1:    mov ch,0
        add cx,8
        mov dl,80
        sub dl,cl
        shr dl,1
        mov dh,9
        add cl,dl
        dec cl
        mov ch,0Eh
        push dx
        call box
        pop dx
        add dx,0204h
        mov si,[wmsg]
        mov ah,0Fh
        call txt
        inc dh
        mov ah,0Fh
        jmp txt
.len:   xor cx,cx               ; SI -> CL = length, SI behind the 0
.n2:    lodsb
        or al,al
        jz .r
        inc cx
        jmp .n2
.src:   mov dx,071Eh            ; ---- from where
        mov cx,0C31h
        call box
        PUT 7,32,0Fh,w_load
        mov bl,0
        mov dx,0922h
        mov si,w_usb
        call .opt
        mov bl,1
        mov dx,0A22h
        mov si,w_drw
.opt:   mov al,[wsrc]
.opt2:  mov bh,0Fh
        cmp bl,al
        jne .o1
        mov ax,093Eh
        call one
        mov bh,0Eh
.o1:    add dl,2
        mov ah,bh
        jmp txt
.usb:   mov dx,050Ch            ; ---- the files
        mov cx,1242h
        call box
        PUT 5,14,0Fh,w_lusb
        mov byte [wi],0
.u:     mov al,[ftop]
        add al,[wi]
        cmp al,[nmid]
        jae .ue
        mov bl,0Fh
        mov dh,[wi]
        add dh,7
        mov dl,10h
        cmp al,[fsel]
        jne .u1
        push ax
        mov ax,093Eh
        call one
        pop ax
        mov bl,0Eh
.u1:    call fentry
        add dl,2
        mov ah,bl
        mov si,fbuf+8
        call txt
        mov eax,[fbuf+4]
        add eax,1023
        shr eax,10
        cmp eax,99999
        jbe .u2
        mov eax,99999
.u2:    mov di,t_kb
        call dec5
        mov dl,37h
        mov ah,bl
        mov si,t_kb
        call txt
        inc byte [wi]
        cmp byte [wi],10
        jb .u
.ue:    cmp byte [ftop],0
        je .a1
        mov dx,0740h
        mov ax,0E18h
        call one
.a1:    mov al,[ftop]
        add al,10
        cmp al,[nmid]
        jae .a2
        mov dx,1040h
        mov ax,0E19h
        call one
.a2:
.note:  mov si,[wnote]          ; Loading, Saving, Saved: the line at the bottom
        or si,si
        jz .n0
        mov dx,111Ah
        cmp byte [win],2
        jne .n1
        mov dl,12h
.n1:    mov ah,0Ah
        jmp txt
.n0:    ret
.drw:   mov dx,DTOP*256+DLEFT   ; ---- the drawers of a cabinet
        mov cx,DBOT*256+DRIGHT
        call box
        mov dx,DTOP*256+DLEFT+2
        mov si,w_load
        cmp byte [win],3
        je .d0
        mov si,w_save_
.d0:    mov ah,0Fh
        call txt
        mov dx,(DTOP+2)*256+DLEFT+4
        mov si,w_cab
        mov ah,0Fh
        call txt
        mov al,[cab]
        add al,'0'
        mov ah,0Eh
        stosw
        mov ax,0F20h
        stosw
        stosw
        mov si,w_arr
        mov ah,9
        call txt.l
        xor bx,bx
.d:     mov cl,0Fh              ; CL = colour of the row
        push bx
        call dcan
        pop bx
        je .d2
        mov cl,8
.d2:    mov dh,bl
        add dh,DTOP+4
        mov dl,DLEFT+4
        cmp bl,[csel]
        jne .d3
        mov ax,093Eh
        call one
        cmp cl,8
        je .d3
        mov cl,0Eh
.d3:    add dl,2
        call at_
        mov ah,cl
        mov al,[cab]
        add al,'0'
        stosw
        mov al,bl
        add al,'0'
        stosw
        add di,4
        movzx si,byte [dkind+bx]
        cmp si,7
        jbe .d4
        mov si,6
.d4:    mov al,[kchars+si]
        stosw
        add di,4
        imul si,bx,13
        add si,dname
        cmp byte [dkind+bx],0
        jne .d5
        cmp byte [win],4        ; an empty one: the name can be typed
        jne .dn
        cmp bl,[csel]
        jne .dn
        mov si,sname
        call txt.l
        mov ax,7120h
        test byte [lastt],8
        jz .d6
        mov ah,0Fh
.d6:    stosw
        jmp short .dn
.d5:    call txt.l
.dn:    inc bx
        cmp bx,10
        jb .d
        cmp byte [win],6
        jne .note
        PUT 17,26,0Eh,w_over
        ret

; ---- keys
openld: call tomain             ; F9
        mov al,2
        cmp byte [emod],0
        jne asksave
        mov byte [win],1
        ret
asksave: mov [after],al         ; the changes are not saved yet
        mov byte [qsel],0
        mov byte [win],8
        ret
opensv: cmp byte [song_],0      ; F10
        je .r
        call tomain
        mov byte [after],0
.a:     mov si,t_name           ; the name is there already
        mov di,sname
        mov cx,12
        rep movsb
        mov byte [sname+12],0
        mov si,e_drw
        mov byte [wback],0
        cmp byte [hdok],0
        je wsay
        mov byte [win],4
        mov al,[odrw]           ; its own drawer
        cmp al,100
        jae .1
        aam
        mov [cab],ah
        mov [csel],al
.1:     jmp readcab
.r:     ret
wdone:  mov byte [win],0        ; saved: and now ?
        mov word [wnote],0
        mov byte [force],1
        mov al,[after]
        mov byte [after],0
        cmp al,1
        jb .r
        je .q
        mov byte [win],1
.r:     ret
.q:     mov byte [leave_],1
        ret
tomain: mov byte [foc],0
        xor ah,ah
        jmp setview
wsay:   mov [wmsg],si
        mov byte [win],5
        mov byte [force],1
        ret
wkeys:  mov bl,[win]
        cmp bl,8
        je .ch
        cmp bl,9
        je .r
        cmp bl,10
        je sndkey
        cmp bl,2
        jb .src
        je .usb
        cmp bl,5
        jb .drw
        je .msg
        cmp al,'y'              ; over the old song ?
        je .yes
        cmp al,'Y'
        je .yes
        cmp al,'n'
        je .no
        cmp al,'N'
        je .no
        cmp al,27
        jne .r
.no:    mov byte [win],4
.r:     ret
.yes:   mov byte [win],4
        mov byte [lreq],3
        ret
.ch:    cmp al,27               ; save them, or not ?
        je .c0
        cmp al,13
        je .c1
        cmp ah,48h
        je .c2
        cmp ah,50h
        jne .r
        mov byte [qsel],1
        ret
.c2:    mov byte [qsel],0
        ret
.c0:    mov byte [after],0
        jmp .close
.c1:    cmp byte [qsel],0
        je opensv.a
        jmp wdone
.msg:                           ; (any key)
.m1:    mov al,[wback]
        mov [win],al
        ret
.src:   cmp al,27
        je .close
        cmp al,13
        je .open
        cmp ah,48h
        je .s0
        cmp ah,50h
        jne .r
        mov byte [wsrc],1
        ret
.s0:    mov byte [wsrc],0
        ret
.close: mov byte [after],0
        mov byte [win],0
        ret
.open:  mov byte [wback],1
        cmp byte [wsrc],0
        jne .od
        call usb_find
        mov si,e_usb
        jc wsay
        call usb_open
        mov si,e_mid
        cmp al,1
        je wsay
        mov si,e_read
        ja wsay
        mov byte [win],2
        mov al,[fsel]           ; the same place as before, if it is there
        cmp al,[nmid]
        jb .r
        mov byte [fsel],0
        mov byte [ftop],0
        ret
.od:    mov si,e_drw
        cmp byte [hdok],0
        je wsay
        mov byte [win],3
        jmp readcab
.usb:   cmp al,27
        je .back
        cmp al,13
        je .uent
        cmp ah,48h
        je .uup
        cmp ah,50h
        jne .r
        mov al,[fsel]
        inc al
        cmp al,[nmid]
        jae .r
        mov [fsel],al
        sub al,[ftop]
        cmp al,10
        jb .r
        inc byte [ftop]
        ret
.uup:   cmp byte [fsel],0
        je .r
        dec byte [fsel]
        mov al,[fsel]
        cmp al,[ftop]
        jae .r
        mov [ftop],al
        ret
.back:  mov byte [win],1
        ret
.uent:  mov al,[fsel]
        call fentry
        mov si,e_big
        cmp dword [fbuf+4],FILEMAX
        ja wsay
        mov byte [lreq],1
        ret
.drw:   cmp al,27
        je .desc
        cmp al,13
        je .dent
        cmp al,8
        je .bs
        cmp ah,48h
        je .dup
        cmp ah,50h
        je .ddn
        cmp ah,4Bh
        je .dl
        cmp ah,4Dh
        je .dr
        cmp al,' '
        jb .r2
        cmp al,7Eh
        ja .r2
        call .typ
        jne .r2
        cmp bx,12
        jae .r2
        mov [sname+bx],al
        mov byte [sname+bx+1],0
.r2:    ret
.bs:    call .typ
        jne .r2
        or bx,bx
        jz .r2
        mov byte [sname+bx-1],0
        ret
.typ:   cmp byte [win],4        ; ZF = 1: a name can be typed, BX = its length
        jne .t1
        movzx bx,byte [csel]
        cmp byte [dkind+bx],0
        jne .t1
        xor bx,bx
.t2:    cmp byte [sname+bx],0
        je .t1
        inc bx
        jmp .t2
.t1:    ret
.desc:  cmp byte [win],3
        je .back
        jmp .close
.dup:   cmp byte [csel],0
        je .r2
        dec byte [csel]
        ret
.ddn:   cmp byte [csel],9
        jae .r2
        inc byte [csel]
        ret
.dl:    cmp byte [cab],0
        je .r2
        dec byte [cab]
        jmp readcab
.dr:    cmp byte [cab],9
        jae .r2
        inc byte [cab]
        jmp readcab
.dent:  movzx bx,byte [csel]
        mov al,[dkind+bx]
        cmp byte [win],4
        je .sent
        cmp al,5
        jne .r2
        mov byte [lreq],2
        ret
.sent:  cmp al,7
        je .ask
        or al,al
        jnz .r2
        cmp byte [sname],0
        je .r2
        mov byte [lreq],3
        ret
.ask:   mov byte [win],6
        ret

; the labels of the 10 drawers (the music goes on)
;   then: a cursor on a drawer that cannot be chosen goes to the first one that can (as in Wa-pro)
readcab: call rdcab
        movzx bx,byte [csel]
        call .can
        je .r
        xor bx,bx
.f:     call .can
        je .s
        inc bx
        cmp bx,10
        jb .f
.r:     ret
.s:     mov [csel],bl
        ret
.can:   push bx
        call dcan
        pop bx
        ret
dcan:   mov al,[dkind+bx]       ; ZF = 1: drawer BX can be chosen
        cmp byte [win],3
        je .l
        or al,al                ; to save: an empty one, or that of this song
        je .r
        cmp al,7
        ret
.l:     cmp al,5
.r:     ret
rdcab:  xor bx,bx
.l:     mov al,[cab]
        mov ah,10
        mul ah
        add al,bl
        call hd_dlba
        push ax
        add ax,255
        call hd_read
        mov byte [dkind+bx],0FFh
        jc .n
        mov al,[secbuf+12]
        cmp al,4
        jbe .k
        xor al,al
.k:     mov [dkind+bx],al
        imul di,bx,13
        add di,dname
        mov si,secbuf
        mov cx,12
        rep movsb
        mov byte [di],0
        cmp al,1                ; a P: is it a song ?
        jne .n
        pop ax
        push ax
        call hd_read
        jc .n
        mov si,secbuf+256
        mov di,magic
        mov cx,8
        repe cmpsb
        jne .n
        mov byte [dkind+bx],5
        cmp byte [win],3
        je .n
        mov al,[cab]            ; the same song: its own drawer, or the same name
        mov ah,10
        mul ah
        add al,bl
        cmp al,[odrw]
        je .own
        imul si,bx,13
        add si,dname
        mov di,t_name
        mov cx,12
.cm:    mov al,[di]
        or al,al
        jz .cz
        inc di
        jmp short .cc
.cz:    mov al,' '
.cc:    cmp al,[si]
        jne .n
        inc si
        loop .cm
.own:   mov byte [dkind+bx],7
.n:     pop ax
        push bx
        call pump
        pop bx
        inc bx
        cmp bx,10
        jb .l
        ret

fentry: pusha                   ; AL = number of a file -> fbuf
        push es
        push ds
        push cs
        pop es
        mov ah,0
        imul si,ax,48
        mov ax,FLIST
        mov ds,ax
        mov di,fbuf
        mov cx,24
        rep movsw
        pop ds
        pop es
        popa
        ret

; ---- what the keys have asked for. CF = 1: start playing anew
request: mov al,[lreq]
        mov byte [lreq],0
        cmp al,3
        je .save
        push ax
        mov word [wnote],w_wait
        mov byte [force],1
        call frame
        call relall
        call sndoff
        pop ax
        cmp al,1
        jne .d
        mov al,[fsel]           ; (the picture has used fbuf)
        call fentry
        call ldusb
        jmp short .e
.d:     call lddrw
.e:     mov word [wnote],0
        jc .err
        mov al,0FFh             ; from a drawer: that is its own
        cmp byte [win],3
        jne .o
        mov al,[cab]
        mov ah,10
        mul ah
        add al,[csel]
.o:     mov [odrw],al
        mov byte [song_],1
        mov byte [win],0
        call mixer0
        call mkscore
        cmp byte [trunc],0
        je .ok
        mov byte [wback],0
        mov si,e_many
        call wsay
.ok:    stc
        ret
.err:   mov byte [odrw],0FFh
        push si
        call blank
        pop si
        mov byte [wback],1
        call wsay
        stc
        ret
.save:  mov word [wnote],w_save
        mov byte [force],1
        call frame
        call now
        push eax
        mov byte [playing],0    ; it stays quiet
        call relall
        call sndoff
        call dosave
        push si
        call pinval
        call sndon
        pop si
        pop eax
        push si
        call seek
        pop si
        mov word [wnote],0
        cmp si,w_saved
        je .good
        mov byte [wback],0
        mov byte [after],0
        call wsay
        clc
        ret
.good:  mov al,[cab]
        mov ah,10
        mul ah
        add al,[csel]
        mov [odrw],al
        call rdcab              ; now it is in the list
        mov word [wnote],w_saved
        mov byte [win],9
        mov byte [force],1
        mov ax,40h
        mov es,ax
        mov ax,[es:6Ch]
        mov [wtick],ax
        push cs
        pop es
        clc
        ret

ldusb:  mov eax,[fbuf]          ; fbuf -> the song
        mov [ul_clo],eax
        mov eax,[fbuf+4]
        mov [flen],eax
        mov [ul_rlo],eax
        mov byte [ul_sidx],0
        mov si,fbuf+8           ; its name without .mid
        mov di,t_name
.nm:    lodsb
        stosb
        or al,al
        jnz .nm
.dot:   dec di
        cmp di,t_name
        jbe .l0
        cmp byte [di],'.'
        jne .dot
        mov byte [di],0
.l0:    mov byte [t_name+20],0
        mov dword [fpos],EXTF
.l:     call usb_fnext
        jc .bad
        jcxz .end
        movzx ecx,cx
        mov edi,[fpos]
        add [fpos],ecx
        mov si,usb_buf
        add cx,3
        shr cx,2
        pushf
        cli
        call unreal
.c:     lodsd
        a32 mov [fs:edi],eax
        add edi,4
        dec cx
        jnz .c
        popf
        jmp .l
.end:   mov eax,[fpos]
        sub eax,EXTF
        cmp eax,[flen]
        jne .bad
        call import
        mov si,e_bad
        ret
.bad:   mov si,e_read
        stc
        ret

curdrw: mov al,[cab]            ; -> AX = LBA of the chosen drawer
        mov ah,10
        mul ah
        add al,[csel]
        jmp hd_dlba
lddrw:  call curdrw
        mov [dlba],ax
        add ax,255
        call hd_read
        mov si,e_drw
        jc .r
        mov eax,[secbuf+13]
        dec eax
        cmp eax,OUTMAX
        cmc
        jc .r
        shr ax,9
        inc ax
        mov [nsec],ax
        mov si,secbuf
        mov di,t_name
        mov cx,12
        rep movsb
.tr:    mov byte [di],0
        dec di
        cmp di,t_name
        jb .l0
        cmp byte [di],' '
        jbe .tr
.l0:    mov ax,OUTS
        mov es,ax
        xor di,di
.l:     mov ax,[dlba]
        call hd_read
        jc .bad
        inc word [dlba]
        mov si,secbuf
        mov cx,256
        rep movsw
        dec word [nsec]
        jnz .l
        push cs
        pop es
        call unpack
.bad:   push cs
        pop es
        mov si,e_drw
.r:     ret

dosave: call pack               ; -> SI = the message
        mov si,e_fit
        jc .r
        call curdrw
        mov [dlba],ax
        mov ax,[outp]
        dec ax
        shr ax,9
        inc ax
        mov [nsec],ax
        xor bx,bx
.l:     push ds
        mov ax,OUTS
        mov ds,ax
        mov si,bx
        mov di,secbuf
        mov cx,256
        rep movsw
        mov bx,si
        pop ds
        mov ax,[dlba]
        call hd_write
        jc .bad
        inc word [dlba]
        dec word [nsec]
        jnz .l
        call curdrw             ; the label
        add ax,255
        mov [dlba],ax
        call hd_read
        jc .bad
        movzx bx,byte [csel]
        cmp byte [dkind+bx],7
        je .old
        mov di,secbuf
        mov cx,256
        xor ax,ax
        rep stosw
        mov byte [secbuf+12],1
        mov si,w_note
        mov di,secbuf+17
        mov cx,120
        rep movsb
.old:   mov di,secbuf           ; (an old one gets the new name, its note stays)
        mov si,sname
        mov cx,12
.o:     mov al,[si]
        or al,al
        jz .o1
        inc si
        stosb
        loop .o
        jmp short .o2
.o1:    mov al,' '
        rep stosb
.o2:    movzx eax,word [outp]
        mov [secbuf+13],eax
        mov ax,[dlba]
        call hd_write
        jc .bad
        mov byte [emod],0
        mov si,w_saved
.r:     ret
.bad:   mov si,e_wr
        ret

; no song: empty keyboards
blank:  call clrsong
        mov byte [song_],0
        mov word [divi],480
        mov dword [tm+4],500000
        mov word [ntm],1
        call import.ts44
        mov dword [tend],1
        mov byte [t_name],0
        call cinit
        call timesx
        mov word [keyofs],0
        mov byte [solo],0
        xor bx,bx
.l:     mov byte [c_base+bx],36
        mov byte [m_vol+bx],10
        mov byte [m_on+bx],1
        call fac
        inc bx
        cmp bx,16
        jb .l
        mov dword [list],03020100h
        mov word [list+4],0904h
        mov byte [nlist],6
        mov byte [nmel],5
        mov byte [nscr],5
        mov byte [nslot],SHOWN-1
        mov byte [sel],0
        mov byte [top],0
        mov byte [nstv],0
        ret

w_load  db '[ Load ]',0
w_usb   db 'USB memory',0
w_drw   db 'Drawer',0
w_lusb  db '[ Load: USB ]',0
w_cab   db 'Cabinet No. ',0
w_arr   db '(',1Bh,' ',1Ah,')',0
w_over  db 'Save over this song? (Y/N)',0
w_lose  db 'Changes not saved yet',0
w_sq    db 'Save and Quit',0
w_qq    db 'Quit without saving',0
w_sl    db 'Save and Load',0
w_ql    db 'Load without saving',0
w_save_ db '[ Save ]',0
w_wait  db 'Loading ...',0
w_save  db 'Saving ...',0
w_saved db 'Saved',0
w_note  db 'A song of TK-MIDI.            '
        db 'Open it in TK-MIDI:           '
        db '[F9] Load, Drawer.            '
        times 30 db ' '
kchars  db ' PTIB',0Dh,'?',0Dh
