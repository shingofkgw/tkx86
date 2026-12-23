; StatSheet ver.1 - TKx86 P program (tkx86p.bin)  NASM, needs 386 + FPU
; Loaded by TKx86 to 5000:0000, ends with INT 20h
; text mode 80x25, statistics spreadsheet for TKx86
cpu 386
bits 16
org 0

A_GN    equ 02h
A_GB    equ 0Ah
A_GD    equ 08h
A_W     equ 0Fh
A_Y     equ 0Eh
A_TB    equ 6Ah
A_TN    equ 62h
A_TW    equ 6Fh
A_TD    equ 64h
A_CUR   equ 20h
A_INV   equ 0F0h
A_SEL   equ 0E0h
A_YB    equ 0E0h
A_GT    equ 03h
A_O1    equ 0Eh
A_O2    equ 0Ch
A_O1B   equ 0E0h
A_O2B   equ 0C0h
A_TO1   equ 6Eh
A_TO2   equ 6Ch
A_TG    equ 6Ah
A_HD    equ 1Fh
A_GL    equ 05h
A_HS    equ 10h
CABSEL  equ 0FEh

NROW    equ 99
NCOL    equ 7
CSZ     equ 11

K_UP    equ 48h
K_DN    equ 50h
K_LT    equ 4Bh
K_RT    equ 4Dh
K_PGUP  equ 49h
K_PGDN  equ 51h
K_HOME  equ 47h
K_END   equ 4Fh
K_DEL   equ 53h
K_CLT   equ 73h
K_CRT   equ 74h
K_F1    equ 3Bh
K_F2    equ 3Ch
K_F3    equ 3Dh
K_F5    equ 3Fh
K_F9    equ 43h
K_F10   equ 44h

%macro AT 2
        mov di,((%1)*80+(%2))*2
%endmacro

section .text
start:
        push ds
        pop es
        mov di,bss_start
        mov cx,bss_end-bss_start
        xor al,al
        rep stosb
        mov ax,3
        int 10h
        mov ax,1003h
        xor bl,bl
        int 10h
        mov ah,1
        mov cx,2000h
        int 10h
        push cs
        pop es
        mov ax,1100h
        mov bx,1000h
        mov cx,4
        mov dx,1
        mov bp,glyphs
        int 10h
        mov si,cornerg
        mov cx,5
.cg:    push cx
        push si
        lodsb
        movzx dx,al
        mov bp,si
        mov ax,1100h
        mov bx,1000h
        mov cx,1
        int 10h
        pop si
        add si,17
        pop cx
        loop .cg
        mov si,led_glyphs
        mov cx,LED_N
.lg:    push cx
        push si
        lodsb
        movzx dx,al
        mov bp,si
        mov ax,1100h
        mov bx,1000h
        mov cx,1
        int 10h
        pop si
        add si,17
        pop cx
        loop .lg
        mov si,paltab
.pl:    lodsb
        cmp al,0FFh
        je .pd
        mov bl,al
        xor bh,bh
        lodsb
        mov dh,al
        lodsb
        mov ch,al
        lodsb
        mov cl,al
        mov ax,1010h
        int 10h
        jmp .pl
.pd:    mov ax,0B800h
        mov es,ax
        finit
        push es
        push ds
        pop es
        mov byte [nohdd],0
        call find_hdd
        jnc .hd
        mov byte [nohdd],1
.hd:    pop es
        mov byte [cab_no],0
        mov byte [curdrw],0FFh
        call new_sheet
main_loop:
        call recompute
        call draw_sheet
        call getkey
        call handle_key
        jmp main_loop

exit_prog:
        int 20h

getkey:
        mov ah,10h
        int 16h
        ret

isext:  test al,al
        jz .y
        cmp al,0E0h
.y:     ret

; ---------------------------------------------------------------- keys
handle_key:
        mov word [msg],0
        cmp byte [quitask],0
        je .noq
        mov bl,[quitask]
        mov byte [quitask],0
        or al,20h
        cmp al,'y'
        jne .r
        cmp bl,2
        je save_over
        jmp exit_prog
.noq:   cmp byte [editing],0
        je .ned
        cmp al,1Bh
        jne .e1
        mov byte [editing],0
        ret
.e1:    cmp al,0Dh
        jne .e2
        call commit
        jmp move_down
.e2:    cmp al,08h
        jne .e3
        jmp ed_bksp
.e3:    call isext
        jne .e4
        push ax
        call commit
        pop ax
        jmp .nav
.e4:    cmp al,20h
        jb .r
        cmp al,7Eh
        ja .r
        cmp al,'|'
        je .r
        jmp ed_addchar
.ned:   call isext
        je .nav
        cmp al,1Bh
        jne .n1
        mov byte [quitask],1
        mov word [msg],m_quit
        ret
.n1:    cmp al,08h
        jne .n2
        call ed_load
        mov byte [editing],1
        jmp ed_bksp
.n2:    cmp al,0Dh
        jne .n3
        jmp move_down
.n3:    cmp al,09h
        jne .n4
        jmp move_right
.n4:    cmp al,20h
        jb .r
        cmp al,7Eh
        ja .r
        cmp al,'|'
        je .r
        mov byte [editing],1
        mov byte [elen],0
        jmp ed_addchar
.r:     ret
.nav:   cmp ah,K_UP
        je move_up
        cmp ah,K_DN
        je move_down
        cmp ah,K_LT
        je move_left
        cmp ah,K_RT
        je move_right
        cmp ah,K_PGUP
        je .pgup
        cmp ah,K_PGDN
        je .pgdn
        cmp ah,K_HOME
        je .home
        cmp ah,K_END
        je .end
        cmp ah,K_DEL
        je .del
        cmp ah,K_CLT
        je .wl
        cmp ah,K_CRT
        je .wr
        cmp ah,K_F1
        je .f1
        cmp ah,K_F2
        je .f2
        cmp ah,K_F3
        je .f3
        cmp ah,K_F9
        je .f9
        cmp ah,K_F10
        je load_menu
        ret
.pgup:  sub word [crow],21
        jns .r
        mov word [crow],0
        ret
.pgdn:  add word [crow],21
        cmp word [crow],NROW-1
        jbe .r
        mov word [crow],NROW-1
        ret
.home:  mov word [ccol],0
        ret
.end:   mov word [ccol],NCOL-1
        ret
.del:   mov cx,[crow]
        mov dx,[ccol]
        call cellp
        mov byte [si],0
        ret
.wl:    mov bx,[ccol]
        cmp byte [colw+bx],3
        jbe .r
        dec byte [colw+bx]
        ret
.wr:    mov bx,[ccol]
        cmp byte [colw+bx],10
        jae .r
        inc byte [colw+bx]
        ret
.f1:    mov al,1
        jmp choose
.f2:    mov al,2
        jmp choose
.f3:    mov al,3
        jmp choose
.f9:    jmp do_save

move_up:
        cmp word [crow],0
        je .r
        dec word [crow]
.r:     ret
move_down:
        cmp word [crow],NROW-1
        jae .r
        inc word [crow]
.r:     ret
move_left:
        cmp word [ccol],0
        je .r
        dec word [ccol]
.r:     ret
move_right:
        cmp word [ccol],NCOL-1
        jae .r
        inc word [ccol]
.r:     ret

ed_addchar:
        movzx bx,byte [elen]
        cmp bx,10
        jae .r
        mov [ebuf+bx],al
        inc byte [elen]
.r:     ret
ed_bksp:
        cmp byte [elen],0
        je .r
        dec byte [elen]
.r:     ret
ed_load:
        mov cx,[crow]
        mov dx,[ccol]
        call cellp
        movzx cx,byte [si]
        mov [elen],cl
        inc si
        mov di,ebuf
.l:     jcxz .d
        mov al,[si]
        mov [di],al
        inc si
        inc di
        dec cx
        jmp .l
.d:     ret
commit:
        mov cx,[crow]
        mov dx,[ccol]
        call cellp
        movzx cx,byte [elen]
        mov [si],cl
        inc si
        mov di,ebuf
.l:     jcxz .d
        mov al,[di]
        mov [si],al
        inc si
        inc di
        dec cx
        jmp .l
.d:     mov byte [editing],0
        ret

; ---------------------------------------------------------------- cells
cellp:  push ax
        mov ax,cx
        imul ax,ax,NCOL
        add ax,dx
        imul ax,ax,CSZ
        add ax,cells
        mov si,ax
        pop ax
        ret

cellkind:
        push bx
        push cx
        push si
        movzx cx,byte [si]
        test cx,cx
        jz .empty
        inc si
        xor bx,bx
        mov al,[si]
        cmp al,'-'
        je .sg
        cmp al,'+'
        jne .lp
.sg:    inc si
        dec cx
        jz .text
.lp:    mov al,[si]
        cmp al,'.'
        jne .nd
        test bh,bh
        jnz .text
        mov bh,1
        jmp .nx
.nd:    cmp al,'0'
        jb .text
        cmp al,'9'
        ja .text
        inc bl
.nx:    inc si
        dec cx
        jnz .lp
        test bl,bl
        jz .text
        mov al,1
        jmp .out
.text:  mov al,2
        jmp .out
.empty: xor al,al
.out:   pop si
        pop cx
        pop bx
        ret

loadnum:
        pusha
        movzx cx,byte [si]
        inc si
        fldz
        xor bx,bx
        xor dx,dx
        mov al,[si]
        cmp al,'-'
        jne .p
        mov bl,1
        jmp .sk
.p:     cmp al,'+'
        jne .lp
.sk:    inc si
        dec cx
.lp:    jcxz .end
        mov al,[si]
        cmp al,'.'
        jne .dg
        mov bh,1
        jmp .nx
.dg:    fimul word [w10]
        sub al,'0'
        xor ah,ah
        mov [tmpw],ax
        fiadd word [tmpw]
        test bh,bh
        jz .nx
        inc dx
.nx:    inc si
        dec cx
        jmp .lp
.end:   mov cx,dx
.dv:    jcxz .sg2
        fidiv word [w10]
        dec cx
        jmp .dv
.sg2:   test bl,bl
        jz .r
        fchs
.r:     popa
        ret

cellcmp:
        push ax
        push cx
        push si
        push di
        mov al,[si]
        cmp al,[di]
        jne .x
        movzx cx,al
.l:     jcxz .eq
        inc si
        inc di
        mov al,[si]
        cmp al,[di]
        jne .x
        dec cx
        jmp .l
.eq:    xor ax,ax
.x:     pop di
        pop si
        pop cx
        pop ax
        ret

; DX=col, BX=vals, BP=rows -> CX=count
getnums:
        push ax
        push bx
        push dx
        push si
        push bp
        push di
        xor di,di
        mov cx,[dstart]
.r:     call cellp
        call cellkind
        cmp al,1
        jne .nx
        call loadnum
        fstp qword [bx]
        add bx,8
        mov [bp],cx
        add bp,2
        inc di
.nx:    inc cx
        cmp cx,NROW
        jb .r
        mov cx,di
        pop di
        pop bp
        pop si
        pop dx
        pop bx
        pop ax
        ret

; DX=col -> kbuf (ptr,count), [kn]
countkinds:
        pusha
        mov word [kn],0
        mov cx,[dstart]
.r:     call cellp
        cmp byte [si],0
        je .nx
        mov bx,kbuf
        mov bp,[kn]
.s:     test bp,bp
        jz .new
        mov di,[bx]
        call cellcmp
        je .f
        add bx,4
        dec bp
        jmp .s
.f:     inc word [bx+2]
        jmp .nx
.new:   mov [bx],si
        mov word [bx+2],1
        inc word [kn]
.nx:    inc cx
        cmp cx,NROW
        jb .r
        popa
        ret

; DX=col -> SI title cell ptr or 0
coltitle:
        push cx
        cmp byte [hashdr],0
        je .no
        xor cx,cx
        call cellp
        cmp byte [si],0
        jne .ok
.no:    xor si,si
.ok:    pop cx
        ret

; ---------------------------------------------------------------- recompute
recompute:
        pusha
        mov byte [hdr_auto],0
        mov byte [anynum],0
        mov byte [anytxt],0
        xor dx,dx
.c1:    xor cx,cx
        call cellp
        call cellkind
        mov [kfirst],al
        mov word [cnum],0
        mov word [ctxt],0
        mov cx,1
.r1:    call cellp
        call cellkind
        cmp al,1
        jne .r1a
        inc word [cnum]
.r1a:   cmp al,2
        jne .r1b
        inc word [ctxt]
.r1b:   inc cx
        cmp cx,NROW
        jb .r1
        cmp word [ctxt],0
        jne .at
        cmp byte [kfirst],2
        jne .at2
.at:    mov byte [anytxt],1
.at2:   cmp word [ctxt],0
        jne .nx
        cmp byte [kfirst],2
        jne .n2
        cmp word [cnum],0
        je .nx
        mov byte [hdr_auto],1
        jmp .nx
.n2:    mov ax,[cnum]
        cmp byte [kfirst],1
        jne .n3
        inc ax
.n3:    test ax,ax
        jz .nx
        mov byte [anynum],1
.nx:    inc dx
        cmp dx,NCOL
        jb .c1
        mov al,[hdr_auto]
        test al,al
        jnz .set
        cmp byte [anynum],0
        jne .set
        mov al,[anytxt]
.set:   mov [hashdr],al
        movzx ax,al
        mov [dstart],ax
        mov word [nnumc],0
        mov word [nchic],0
        xor dx,dx
.c2:    mov word [cnum],0
        mov word [ctxt],0
        mov cx,[dstart]
.r2:    call cellp
        call cellkind
        cmp al,1
        jne .r2a
        inc word [cnum]
.r2a:   cmp al,2
        jne .r2b
        inc word [ctxt]
.r2b:   inc cx
        cmp cx,NROW
        jb .r2
        mov bx,dx
        mov byte [coltype+bx],0
        mov byte [colkinds+bx],0
        cmp word [ctxt],0
        je .t1
        mov byte [coltype+bx],2
        call countkinds
        mov ax,[kn]
        mov [colkinds+bx],al
        cmp ax,2
        jb .t3
        cmp ax,4
        ja .t3
        inc word [nchic]
        jmp .t3
.t1:    cmp word [cnum],0
        je .t3
        mov byte [coltype+bx],1
        inc word [nnumc]
.t3:    inc dx
        cmp dx,NCOL
        jb .c2
        popa
        ret

; ---------------------------------------------------------------- FPU helpers
ffloor: fstcw [cw_old]
        mov ax,[cw_old]
        and ax,0F3FFh
        or ax,0400h
        mov [cw_new],ax
        fldcw [cw_new]
        frndint
        fldcw [cw_old]
        ret

; st0=z -> 2^z
pow2:   fst qword [p2z]
        frndint
        fst qword [p2i]
        fld qword [p2z]
        fsub qword [p2i]
        f2xm1
        fld1
        faddp st1,st0
        fscale
        fstp st1
        ret

; st0=y -> e^y
fexp:   fldl2e
        fmulp st1,st0
        jmp pow2

; st0 value, AL decimals -> numbuf, SI=numbuf ; pops
fmt:    pusha
        mov [fdec],al
        movzx cx,al
        jcxz .ns
.sc:    fimul word [w10]
        loop .sc
.ns:    frndint
        fistp dword [tmpd]
        mov eax,[tmpd]
        mov di,numbuf
        cmp eax,80000000h
        je .big
        test eax,eax
        jns .pos
        mov byte [di],'-'
        inc di
        neg eax
.pos:   mov bx,dgtbuf
        xor cx,cx
        mov esi,10
.dl:    xor edx,edx
        div esi
        add dl,'0'
        mov [bx],dl
        inc bx
        inc cx
        test eax,eax
        jnz .dl
        movzx dx,byte [fdec]
        inc dx
.pad:   cmp cx,dx
        jae .out
        mov byte [bx],'0'
        inc bx
        inc cx
        jmp .pad
.out:   jcxz .done
        movzx dx,byte [fdec]
        test dx,dx
        jz .nd
        cmp cx,dx
        jne .nd
        mov byte [di],'.'
        inc di
.nd:    dec bx
        mov al,[bx]
        mov [di],al
        inc di
        dec cx
        jmp .out
.big:   mov dword [di],'###'
        add di,3
.done:  mov byte [di],0
        popa
        mov si,numbuf
        ret

fmt_auto:
        fld st0
        frndint
        fsub st0,st1
        fabs
        fcomp qword [c_eps]
        fstsw ax
        sahf
        jb .int
        mov al,2
        call fmt
        jmp trimz
.int:   xor al,al
        jmp fmt

trimz:  push si
        push bx
        mov bx,si
        xor si,si
.f:     mov al,[bx]
        test al,al
        jz .e
        cmp al,'.'
        jne .n
        mov si,bx
.n:     inc bx
        jmp .f
.e:     test si,si
        jz .x
.t:     dec bx
        cmp byte [bx],'0'
        jne .t2
        mov byte [bx],0
        jmp .t
.t2:    cmp byte [bx],'.'
        jne .x
        mov byte [bx],0
.x:     pop bx
        pop si
        ret

; ---------------------------------------------------------------- screen helpers
mkpos:  push ax
        push dx
        mov al,dh
        mov ah,80
        mul ah
        xor dh,dh
        add ax,dx
        shl ax,1
        mov di,ax
        pop dx
        pop ax
        ret

puts:   push si
.l:     lodsb
        test al,al
        jz .r
        stosw
        jmp .l
.r:     pop si
        ret

strlen: push si
        xor cx,cx
.l:     cmp byte [si],0
        je .r
        inc si
        inc cx
        jmp .l
.r:     pop si
        ret

; SI cell, CX max, AH attr, DI -> CX written
putcs:  push si
        push bx
        movzx bx,byte [si]
        cmp bx,cx
        jae .a
        mov cx,bx
.a:     inc si
        push cx
.l:     jcxz .d
        lodsb
        stosw
        dec cx
        jmp .l
.d:     pop cx
        pop bx
        pop si
        ret

itoa:   pusha
        mov di,numbuf+10
        mov byte [di],0
        mov bx,10
.l:     xor dx,dx
        div bx
        add dl,'0'
        dec di
        mov [di],dl
        test ax,ax
        jnz .l
        mov [itp],di
        popa
        mov si,[itp]
        ret

; st0 -> print at DI attr AH (pops)
pn_auto:
        push ax
        call fmt_auto
        pop ax
        jmp puts
pn_dec: push ax
        mov al,bl
        call fmt
        pop ax
        jmp puts
; right aligned: DI = end position
pnr_auto:
        push ax
        call fmt_auto
        pop ax
pnr_s:  call strlen
        shl cx,1
        sub di,cx
        jmp puts

; DH row DL col SI str AH attr
lbl:    call mkpos
        jmp puts

cls:    xor di,di
        mov cx,2000
        mov ax,0020h
        rep stosw
        ret
barrow: call mkpos
        mov cx,80
        mov ax,6020h
        rep stosw
        ret

; DH row, DL col, AL char, AH attr
pch:    push di
        call mkpos
        mov [es:di],ax
        pop di
        ret

; BL col -> letter + space + title at DI; AH letter attr, [pc_a2] title attr
put_colname:
        push ax
        push cx
        push dx
        push si
        mov al,'A'
        add al,bl
        stosw
        mov al,' '
        stosw
        movzx dx,bl
        call coltitle
        test si,si
        jz .x
        mov ah,[pc_a2]
        mov cx,8
        call putcs
.x:     pop si
        pop dx
        pop cx
        pop ax
        ret

; BL col, AH attr -> title only (or "Column B") at DI
put_name:
        push cx
        push dx
        push si
        movzx dx,bl
        call coltitle
        test si,si
        jz .c
        mov cx,10
        call putcs
        jmp .x
.c:     mov si,s_column
        call puts
        mov al,'A'
        add al,bl
        stosw
.x:     pop si
        pop dx
        pop cx
        ret
; BL col -> CX printed length of put_name
namelen_c:
        push dx
        push si
        movzx dx,bl
        call coltitle
        mov cx,8
        test si,si
        jz .x
        movzx cx,byte [si]
        cmp cx,10
        jbe .x
        mov cx,10
.x:     pop si
        pop dx
        ret

; CX row -> print row label at DI attr AH
rowlabel:
        push cx
        push dx
        push si
        cmp byte [coltype],2
        jne .ad
        xor dx,dx
        call cellp
        cmp byte [si],0
        je .ad
        push cx
        mov cx,7
        call putcs
        pop cx
        jmp .x
.ad:    mov al,'A'
        add al,[ccol]
        stosw
        mov ax,cx
        inc ax
        push ax
        call itoa
        pop ax
        mov ah,[rl_attr]
        call puts
.x:     pop si
        pop dx
        pop cx
        ret

; ---------------------------------------------------------------- big digits
; SI str, DH row, DL col, AH attr
bigputs:
        pusha
        mov [bp_attr],ah
.ch:    lodsb
        test al,al
        jz .done
        mov bx,bigchars
        xor cx,cx
.f:     cmp byte [bx],0
        je .sp
        cmp al,[bx]
        je .got
        inc bx
        inc cx
        jmp .f
.sp:    mov cx,16
.got:   mov bx,cx
        imul bx,bx,5
        add bx,bigfont
        push si
        xor di,di
.cr:    mov al,[bx+di]
        mov [bg_t],al
        mov byte [bg_b],0
        cmp di,4
        jae .nb
        mov al,[bx+di+1]
        mov [bg_b],al
.nb:    mov byte [bg_m],4
        xor cx,cx
.cb:    mov al,' '
        mov ah,[bg_m]
        test [bg_t],ah
        jz .nt
        mov al,0DFh
        test [bg_b],ah
        jz .put
        mov al,0DBh
        jmp .put
.nt:    test [bg_b],ah
        jz .put
        mov al,0DCh
.put:   push dx
        add dl,cl
        push ax
        mov ax,di
        shr ax,1
        add dh,al
        pop ax
        mov ah,[bp_attr]
        call pch
        pop dx
        shr byte [bg_m],1
        inc cx
        cmp cx,3
        jb .cb
        add di,2
        cmp di,6
        jb .cr
        pop si
        add dl,4
        jmp .ch
.done:  popa
        ret

; ---------------------------------------------------------------- stats
; SI vals, CX n
compute_stats:
        pusha
        mov [s_n],cx
        mov [st_src],si
        mov di,sortbuf
.cp:    mov eax,[si]
        mov [di],eax
        mov eax,[si+4]
        mov [di+4],eax
        add si,8
        add di,8
        loop .cp
        call sort_buf
        mov si,[st_src]
        fldz
        mov cx,[s_n]
.m:     fadd qword [si]
        add si,8
        loop .m
        fidiv word [s_n]
        fstp qword [s_mean]
        fldz
        cmp word [s_n],2
        jb .sdz
        fstp st0
        fldz
        mov si,[st_src]
        mov cx,[s_n]
.s:     fld qword [si]
        fsub qword [s_mean]
        fmul st0,st0
        faddp st1,st0
        add si,8
        loop .s
        mov ax,[s_n]
        dec ax
        mov [tmpw],ax
        fidiv word [tmpw]
        fsqrt
.sdz:   fstp qword [s_sd]
        mov eax,[sortbuf]
        mov [s_min],eax
        mov eax,[sortbuf+4]
        mov [s_min+4],eax
        mov bx,[s_n]
        dec bx
        shl bx,3
        mov eax,[sortbuf+bx]
        mov [s_max],eax
        mov eax,[sortbuf+bx+4]
        mov [s_max+4],eax
        mov ax,1
        call quant
        fstp qword [s_q1]
        mov ax,2
        call quant
        fstp qword [s_med]
        mov ax,3
        call quant
        fstp qword [s_q3]
        fld qword [s_q3]
        fsub qword [s_q1]
        fmul qword [c_1p5]
        fld qword [s_q1]
        fsub st0,st1
        fstp qword [s_lf]
        fadd qword [s_q3]
        fstp qword [s_hf]
        mov si,sortbuf
        mov cx,[s_n]
.wl:    fld qword [si]
        fcomp qword [s_lf]
        fstsw ax
        sahf
        jae .wlf
        add si,8
        loop .wl
.wlf:   mov eax,[si]
        mov [s_lo],eax
        mov eax,[si+4]
        mov [s_lo+4],eax
        mov si,sortbuf
        mov bx,[s_n]
        dec bx
        shl bx,3
        add si,bx
        mov cx,[s_n]
.wh:    fld qword [si]
        fcomp qword [s_hf]
        fstsw ax
        sahf
        jbe .whf
        sub si,8
        loop .wh
.whf:   mov eax,[si]
        mov [s_hi],eax
        mov eax,[si+4]
        mov [s_hi+4],eax
        mov word [s_nout],0
        mov word [s_outi],0FFFFh
        fldz
        fstp qword [s_outd]
        mov si,[st_src]
        xor bx,bx
.o:     fld qword [si]
        fcom qword [s_lf]
        fstsw ax
        sahf
        jb .isout
        fcom qword [s_hf]
        fstsw ax
        sahf
        ja .isout
        fstp st0
        jmp .on
.isout: inc word [s_nout]
        fsub qword [s_med]
        fabs
        fcom qword [s_outd]
        fstsw ax
        sahf
        jbe .od
        fst qword [s_outd]
        mov [s_outi],bx
.od:    fstp st0
.on:    add si,8
        inc bx
        cmp bx,[s_n]
        jb .o
        popa
        ret

sort_buf:
        pusha
        cmp word [s_n],2
        jb .done
        mov bx,1
.i:     mov si,bx
        shl si,3
        add si,sortbuf
        mov eax,[si]
        mov [skey],eax
        mov eax,[si+4]
        mov [skey+4],eax
        mov di,si
.j:     cmp di,sortbuf
        je .ins
        fld qword [skey]
        fcomp qword [di-8]
        fstsw ax
        sahf
        jae .ins
        mov eax,[di-8]
        mov [di],eax
        mov eax,[di-4]
        mov [di+4],eax
        sub di,8
        jmp .j
.ins:   mov eax,[skey]
        mov [di],eax
        mov eax,[skey+4]
        mov [di+4],eax
        inc bx
        cmp bx,[s_n]
        jb .i
.done:  popa
        ret

quant:  push ax
        push bx
        push dx
        mov bx,[s_n]
        dec bx
        imul ax,bx
        mov dx,ax
        and dx,3
        shr ax,2
        mov bx,ax
        shl bx,3
        fld qword [sortbuf+bx]
        test dx,dx
        jz .r
        fld qword [sortbuf+bx+8]
        fsub qword [sortbuf+bx]
        mov [tmpw],dx
        fimul word [tmpw]
        fidiv word [w4]
        faddp st1,st0
.r:     pop dx
        pop bx
        pop ax
        ret

; map struct: +0 min, +8 rng, +16 zero, +18 span, +20 base
; BX struct, SI lo ptr, DI hi ptr, AX span, DX base
map_setup:
        mov [bx+18],ax
        mov [bx+20],dx
        fld qword [si]
        fstp qword [bx]
        fld qword [di]
        fsub qword [si]
        fst qword [bx+8]
        ftst
        fstsw ax
        sahf
        mov byte [bx+16],0
        jne .nz
        mov byte [bx+16],1
.nz:    fstp st0
        ret

map_v:  cmp byte [bx+16],0
        jne .z
        fsub qword [bx]
        fdiv qword [bx+8]
        fimul word [bx+18]
        frndint
        fistp word [tmpw]
        mov ax,[tmpw]
        test ax,ax
        jns .a
        xor ax,ax
.a:     cmp ax,[bx+18]
        jle .b
        mov ax,[bx+18]
.b:     add ax,[bx+20]
        ret
.z:     fstp st0
        mov ax,[bx+18]
        shr ax,1
        add ax,[bx+20]
        ret

bin_v:  cmp byte [bx+16],0
        jne .z
        fsub qword [bx]
        fdiv qword [bx+8]
        fimul word [bx+18]
        call ffloor
        fistp word [tmpw]
        mov ax,[tmpw]
        test ax,ax
        jns .a
        xor ax,ax
.a:     cmp ax,[bx+18]
        jl .b
        mov ax,[bx+18]
        dec ax
.b:     ret
.z:     fstp st0
        mov ax,[bx+18]
        shr ax,1
        ret

; two-sided p from [tp_t], [tp_d] -> st0
tp:     fld qword [tp_d]
        fsqrt
        fstp qword [tmpq]
        fld qword [tp_t]
        fabs
        fdiv qword [tmpq]
        fld1
        fpatan
        fstp qword [tp_e]
        mov si,tp_e
        call integ
        fstp qword [tp_ae]
        mov si,c_pi2
        call integ
        fstp qword [tp_ah]
        fld qword [tp_ae]
        fdiv qword [tp_ah]
        fstp qword [tmpq]
        fld1
        fsub qword [tmpq]
        ftst
        fstsw ax
        sahf
        jae .ok
        fstp st0
        fldz
.ok:    ret

integ:  pusha
        fld qword [tp_d]
        fsub qword [c_one]
        fstp qword [ig_pw]
        fld qword [si]
        fidiv word [w512]
        fstp qword [ig_h]
        fldz
        fstp qword [ig_s]
        xor cx,cx
.l:     mov [tmpw],cx
        fild word [tmpw]
        fadd qword [c_half]
        fmul qword [ig_h]
        fcos
        ftst
        fstsw ax
        sahf
        jbe .zero
        fld qword [ig_pw]
        fxch
        fyl2x
        call pow2
        jmp .add
.zero:  fstp st0
        fldz
.add:   fadd qword [ig_s]
        fstp qword [ig_s]
        inc cx
        cmp cx,512
        jb .l
        fld qword [ig_s]
        fmul qword [ig_h]
        popa
        ret

; erfc(st0), st0>=0
erfc:   fst qword [ef_u]
        fmul qword [c_erfp]
        fadd qword [c_one]
        fld1
        fdiv st0,st1
        fstp st1
        fst qword [ef_t]
        fmul qword [c_ea5]
        fadd qword [c_ea4]
        fmul qword [ef_t]
        fadd qword [c_ea3]
        fmul qword [ef_t]
        fadd qword [c_ea2]
        fmul qword [ef_t]
        fadd qword [c_ea1]
        fmul qword [ef_t]
        fstp qword [ef_y]
        fld qword [ef_u]
        fmul st0,st0
        fchs
        call fexp
        fmul qword [ef_y]
        ret

; chi-square survival: [cq_x], [cq_k] -> st0
chiq:   pusha
        mov cx,[cq_k]
        test cx,1
        jnz .odd
        fld1
        fst qword [cq_t]
        fstp qword [cq_s]
        shr cx,1
        mov bx,1
.e:     cmp bx,cx
        jae .ee
        fld qword [cq_x]
        fmul qword [c_half]
        mov [tmpw],bx
        fidiv word [tmpw]
        fmul qword [cq_t]
        fst qword [cq_t]
        fadd qword [cq_s]
        fstp qword [cq_s]
        inc bx
        jmp .e
.ee:    fld qword [cq_x]
        fmul qword [c_half]
        fchs
        call fexp
        fmul qword [cq_s]
        jmp .x
.odd:   fld qword [cq_x]
        fsqrt
        fstp qword [cq_z]
        fldz
        fstp qword [cq_s]
        fld qword [cq_z]
        fstp qword [cq_t]
        shr cx,1
        mov bx,1
.o:     cmp bx,cx
        ja .oe
        fld qword [cq_t]
        fadd qword [cq_s]
        fstp qword [cq_s]
        fld qword [cq_z]
        fmul st0,st0
        fmul qword [cq_t]
        mov ax,bx
        shl ax,1
        inc ax
        mov [tmpw],ax
        fidiv word [tmpw]
        fstp qword [cq_t]
        inc bx
        jmp .o
.oe:    fld qword [cq_x]
        fmul qword [c_half]
        fchs
        call fexp
        fmul qword [c_s2pi]
        fmul qword [cq_s]
        fstp qword [cq_t]
        fld qword [cq_z]
        fmul qword [c_rs2]
        call erfc
        fadd qword [cq_t]
.x:     ftst
        fstsw ax
        sahf
        jae .ok
        fstp st0
        fldz
.ok:    popa
        ret

; st0 = p (pops), AL=1 compact -> SI=pbuf
make_pstr:
        pusha
        mov [mp_c],al
        mov di,pbuf
        mov byte [di],'p'
        inc di
        fcom qword [c_p001]
        fstsw ax
        sahf
        jae .eq
        fstp st0
        mov si,s_lt
        cmp byte [mp_c],0
        je .c1
        mov si,s_ltc
.c1:    call .cpy
        mov si,s_0001
        call .cpy
        mov byte [mp_sig],1
        jmp .star
.eq:    mov si,s_eq
        cmp byte [mp_c],0
        je .c2
        mov si,s_eqc
.c2:    call .cpy
        mov byte [mp_sig],0
        fcom qword [c_p05]
        fstsw ax
        sahf
        jae .ns
        mov byte [mp_sig],1
.ns:    mov al,3
        call fmt
        call .cpy
.star:  cmp byte [mp_sig],0
        je .end
        cmp byte [mp_c],0
        jne .end
        mov byte [di],' '
        inc di
        mov byte [di],'*'
        inc di
.end:   mov byte [di],0
        popa
        mov si,pbuf
        ret
.cpy:   lodsb
        test al,al
        jz .cr
        mov [di],al
        inc di
        jmp .cpy
.cr:    ret

; ---------------------------------------------------------------- sheet drawing
fit_view:
        mov ax,[crow]
        cmp ax,[toprow]
        jae .a
        mov [toprow],ax
.a:     mov bx,[toprow]
        add bx,21
        cmp ax,bx
        jbe .b
        sub ax,21
        mov [toprow],ax
.b:     mov ax,[ccol]
        cmp ax,[leftcol]
        jae .lp
        mov [leftcol],ax
.lp:    call layout_cols
        mov bx,[ccol]
        cmp byte [visx+bx],0
        jne .ok
        inc word [leftcol]
        jmp .lp
.ok:    ret

layout_cols:
        push ax
        push bx
        push dx
        xor bx,bx
.z:     mov byte [visx+bx],0
        inc bx
        cmp bx,NCOL
        jb .z
        mov byte [vpart],0FFh
        mov byte [shadex],0
        mov dl,4
        mov bx,[leftcol]
.l:     cmp bx,NCOL
        jae .e
        mov al,dl
        add al,[colw+bx]
        cmp al,52
        ja .pt
        mov [visx+bx],dl
        add dl,[colw+bx]
        inc dl
        inc bx
        jmp .l
.pt:    cmp dl,52
        ja .x
        mov [vpart],bl
        mov [vpx],dl
        jmp .x
.e:     cmp dl,52
        ja .x
        mov [shadex],dl
.x:     pop dx
        pop bx
        pop ax
        ret

draw_sheet:
        pusha
        call cls
        mov dh,0
        mov dl,0
        call barrow
        AT 0,1
        mov ah,A_TB
        mov si,s_title
        call puts
        mov ah,A_TN
        mov si,s_ver
        call puts
        call fit_view
        call draw_table
        call clear_pane
        call draw_pane
        call draw_keys
        popa
        ret

clear_pane:
        mov dh,1
.l:     mov dl,53
        call mkpos
        mov cx,27
        mov ax,0020h
        rep stosw
        inc dh
        cmp dh,24
        jb .l
        ret

vsep:   push ax
        push cx
        push dx
        push di
        mov dh,1
        call mkpos
        mov word [es:di],(A_HS<<8)|01h
        add di,160
        mov ax,(A_GL<<8)|01h
        mov cx,22
.l:     mov [es:di],ax
        add di,160
        loop .l
        pop di
        pop dx
        pop cx
        pop ax
        ret

draw_table:
        pusha
        cmp byte [vpart],0FFh
        je .np
        movzx bx,byte [vpart]
        mov al,[vpx]
        mov [visx+bx],al
.np:    mov di,160
        mov ax,(A_HS<<8)|0D7h
        stosw
        mov al,0DAh
        stosw
        mov al,0D9h
        stosw
        mov al,95h
        stosw
        mov di,(2*80+3)*2
        mov ax,0020h
        mov cx,22
.np2:   mov [es:di],ax
        add di,160
        loop .np2
        xor bx,bx
.h:     cmp bx,NCOL
        jae .hd
        mov al,[visx+bx]
        test al,al
        jz .hn
        cmp bl,[vpart]
        je .nsep
        mov dl,al
        add dl,[colw+bx]
        cmp dl,52
        jae .nsep
        call vsep
.nsep:  mov ah,A_HD
        cmp byte [selmode],0
        jne .h1
        cmp bx,[ccol]
        jne .h1
        mov ah,A_INV
.h1:    cmp byte [selmode],0
        je .h3
        cmp bl,[sel1]
        jne .h2
        mov ah,A_O1B
.h2:    cmp byte [selmode],2
        jne .h3
        cmp bl,[sel2]
        jne .h3
        mov ah,A_O2B
.h3:    mov dl,al
        mov dh,1
        call mkpos
        movzx cx,byte [colw+bx]
        mov al,' '
        push di
        rep stosw
        pop di
        movzx cx,byte [colw+bx]
        dec cx
        shr cx,1
        shl cx,1
        add di,cx
        mov al,'A'
        add al,bl
        stosw
.hn:    inc bx
        jmp .h
.hd:    xor bp,bp
.rw:    mov cx,[toprow]
        add cx,bp
        cmp cx,NROW
        jae .rd
        mov ax,bp
        add al,2
        mov dh,al
        mov dl,0
        call mkpos
        mov ah,A_HD
        cmp byte [selmode],0
        jne .rn
        cmp cx,[crow]
        jne .rn
        mov ah,A_INV
.rn:    push cx
        mov al,' '
        mov cx,3
        rep stosw
        pop cx
        push ax
        mov al,96h
        cmp ah,A_INV
        mov ah,01h
        jne .r3
        mov ah,0Fh
.r3:    stosw
        pop ax
        push ax
        mov ax,cx
        inc ax
        call itoa
        pop ax
        push cx
        call strlen
        mov dl,3
        sub dl,cl
        pop cx
        call mkpos
        call puts
        xor bx,bx
.cl:    cmp bx,NCOL
        jae .cn
        cmp byte [visx+bx],0
        je .cs
        call draw_cell
.cs:    inc bx
        jmp .cl
.cn:    inc bp
        cmp bp,22
        jb .rw
.rd:    cmp byte [shadex],0
        je .ns
        mov dh,1
.sh:    mov dl,[shadex]
        call mkpos
        mov cl,53
        sub cl,[shadex]
        movzx cx,cl
        mov ax,(A_GL<<8)|0B0h
        rep stosw
        inc dh
        cmp dh,24
        jb .sh
.ns:    cmp byte [vpart],0FFh
        je .r
        movzx bx,byte [vpart]
        mov byte [visx+bx],0
.r:     popa
        ret

; CX row, BX col, DH srow
draw_cell:
        pusha
        mov dl,[visx+bx]
        call mkpos
        mov [dc_pos],di
        movzx ax,byte [colw+bx]
        mov [dc_w],ax
        mov byte [dc_attr],A_GN
        test cx,cx
        jnz .a1
        cmp byte [hashdr],0
        je .a1
        mov byte [dc_attr],A_GB
.a1:    mov byte [dc_sel],0
        cmp cx,[crow]
        jne .a2
        cmp bx,[ccol]
        jne .a2
        mov byte [dc_attr],A_CUR
        mov byte [dc_sel],1
.a2:    mov di,[dc_pos]
        mov ah,[dc_attr]
        mov al,' '
        push cx
        mov cx,[dc_w]
        rep stosw
        pop cx
        cmp byte [dc_sel],0
        je .norm
        cmp byte [editing],0
        je .norm
        mov di,[dc_pos]
        movzx cx,byte [elen]
        mov dx,[dc_w]
        dec dx
        mov si,ebuf
        cmp cx,dx
        jbe .e1
        mov ax,cx
        sub ax,dx
        add si,ax
        mov cx,dx
.e1:    mov ah,A_CUR
.e2:    jcxz .e3
        lodsb
        stosw
        dec cx
        jmp .e2
.e3:    mov al,'_'
        stosw
        jmp .done
.norm:  mov dx,bx
        call cellp
        call cellkind
        test al,al
        jz .done
        mov di,[dc_pos]
        cmp al,1
        jne .left
        movzx ax,byte [si]
        mov cx,[dc_w]
        cmp ax,cx
        jae .left
        sub cx,ax
        shl cx,1
        add di,cx
.left:  mov ah,[dc_attr]
        mov cx,[dc_w]
        call putcs
.done:  popa
        ret

pane_div:
        mov dl,53
        call mkpos
        mov ax,(A_GD<<8)|0C7h
        stosw
        mov al,0C4h
        mov cx,26
        rep stosw
        ret

draw_pane:
        pusha
        mov dh,1
        mov dl,53
        call mkpos
        mov cx,23
        mov ax,(A_GD<<8)|0BAh
.b:     mov [es:di],ax
        add di,160
        loop .b
        mov dh,11
        call pane_div
        mov dh,19
        call pane_div
        mov si,[sheetname]
        mov dh,1
        mov dl,54
        mov ah,A_GB
        call lbl
        AT 12,54
        mov si,s_column
        mov ah,A_GN
        call puts
        mov bl,[ccol]
        mov ah,A_W
        mov byte [pc_a2],A_GB
        call put_colname
        mov bx,[ccol]
        mov al,[coltype+bx]
        cmp al,1
        je .num
        cmp al,2
        je .txt
        jmp .rs
.num:   mov dx,[ccol]
        mov bx,vals1
        mov bp,rows1
        call getnums
        mov [pn],cx
        mov si,vals1
        call compute_stats
        cmp byte [coltype],2
        jne .hist
        cmp word [ccol],0
        je .hist
        cmp word [pn],8
        ja .hist
        call pane_numbars
        jmp .st
.hist:  call pane_hist
.st:    call pane_stats
        jmp .rs
.txt:   call pane_kinds
.rs:    call pane_rowsum
        popa
        ret

pane_hist:
        pusha
        xor bx,bx
.z:     mov word [hb+bx],0
        add bx,2
        cmp bx,24
        jb .z
        mov bx,mapA
        mov si,s_min
        mov di,s_max
        mov ax,12
        xor dx,dx
        call map_setup
        mov si,vals1
        mov cx,[pn]
.bn:    fld qword [si]
        call bin_v
        mov di,ax
        shl di,1
        inc word [hb+di]
        add si,8
        loop .bn
        xor ax,ax
        xor bx,bx
.mx:    cmp [hb+bx],ax
        jbe .mx2
        mov ax,[hb+bx]
.mx2:   add bx,2
        cmp bx,24
        jb .mx
        mov [maxc],ax
        xor bx,bx
.dr:    mov ax,[hb+bx]
        imul ax,ax,12
        mov cx,[maxc]
        xor dx,dx
        push cx
        shr cx,1
        add ax,cx
        pop cx
        div cx
        mov si,ax
        mov ah,A_O1
        test bl,2
        jz .c1
        mov ah,A_O2
.c1:    mov [hattr],ah
        mov dl,bl
        add dl,55
        mov dh,8
.full:  cmp si,2
        jb .half
        mov al,0DBh
        mov ah,[hattr]
        call pch
        inc dl
        call pch
        dec dl
        dec dh
        sub si,2
        jmp .full
.half:  test si,si
        jz .nb
        mov al,0DCh
        mov ah,[hattr]
        call pch
        inc dl
        call pch
.nb:    add bx,2
        cmp bx,24
        jb .dr
        mov bx,mapA
        mov si,s_min
        mov di,s_max
        mov ax,23
        mov dx,55
        call map_setup
        fld qword [s_lo]
        call map_v
        mov [c_lo],ax
        fld qword [s_hi]
        call map_v
        mov [c_hi],ax
        fld qword [s_q1]
        call map_v
        mov [c_q1],ax
        fld qword [s_q3]
        call map_v
        mov [c_q3],ax
        fld qword [s_med]
        call map_v
        mov [c_md],ax
        mov dh,9
        mov dl,[c_lo]
.w:     cmp dl,[c_hi]
        ja .w2
        mov ax,(A_O2<<8)|0C4h
        call pch
        inc dl
        jmp .w
.w2:    mov dl,[c_q1]
.bxx:   cmp dl,[c_q3]
        ja .bx2
        mov ax,(A_O1<<8)|0CDh
        call pch
        inc dl
        jmp .bxx
.bx2:   mov dl,[c_lo]
        mov ax,(A_O2<<8)|0C3h
        call pch
        mov dl,[c_hi]
        mov ax,(A_O2<<8)|0B4h
        call pch
        mov dl,[c_q1]
        mov ax,(A_O1<<8)|0C6h
        call pch
        mov dl,[c_q3]
        mov ax,(A_O1<<8)|0B5h
        call pch
        mov dl,[c_md]
        mov ax,(A_O1<<8)|0D8h
        call pch
        mov si,vals1
        mov cx,[pn]
.ol:    fld qword [si]
        fcom qword [s_lf]
        fstsw ax
        sahf
        jb .oy
        fcom qword [s_hf]
        fstsw ax
        sahf
        ja .oy
        fstp st0
        jmp .on
.oy:    call map_v
        mov dl,al
        mov dh,9
        mov ax,(A_O2<<8)|'*'
        call pch
.on:    add si,8
        loop .ol
        fld qword [s_min]
        AT 10,55
        mov ah,A_GT
        call pn_auto
        fld qword [s_max]
        AT 10,79
        mov ah,A_GT
        call pnr_auto
        popa
        ret

; DH row, label1 SI, then values done by caller
pane_stats:
        pusha
        mov ah,A_GN
        mov dh,14
        mov dl,54
        mov si,s_count
        call lbl
        mov ax,[s_n]
        call itoa
        AT 14,61
        mov ah,A_GB
        call puts
        mov ah,A_GN
        mov dl,67
        mov si,s_mean_l
        call lbl
        fld qword [s_mean]
        AT 14,72
        mov ah,A_GB
        mov bl,2
        call pn_dec
        mov ah,A_GN
        mov dh,15
        mov dl,54
        mov si,s_median
        call lbl
        fld qword [s_med]
        AT 15,61
        mov ah,A_GB
        call pn_auto
        mov ah,A_GN
        mov dl,67
        mov si,s_sd_l
        call lbl
        fld qword [s_sd]
        AT 15,72
        mov ah,A_GB
        mov bl,2
        call pn_dec
        mov ah,A_GN
        mov dh,16
        mov dl,54
        mov si,s_min_l
        call lbl
        fld qword [s_min]
        AT 16,61
        mov ah,A_GB
        call pn_auto
        mov ah,A_GN
        mov dl,67
        mov si,s_max_l
        call lbl
        fld qword [s_max]
        AT 16,72
        mov ah,A_GB
        call pn_auto
        mov ah,A_GN
        mov dh,17
        mov dl,54
        mov si,s_q1_l
        call lbl
        fld qword [s_q1]
        AT 17,61
        mov ah,A_GB
        call pn_auto
        mov ah,A_GN
        mov dl,67
        mov si,s_q3_l
        call lbl
        fld qword [s_q3]
        AT 17,72
        mov ah,A_GB
        call pn_auto
        mov ah,A_GN
        mov dh,18
        mov dl,54
        mov si,s_out_l
        call lbl
        mov ax,[s_nout]
        call itoa
        AT 18,61
        mov ah,A_GB
        call puts
        cmp word [s_nout],0
        je .x
        mov bx,[s_outi]
        shl bx,1
        mov cx,[rows1+bx]
        AT 18,64
        mov ah,A_O2
        mov byte [rl_attr],A_O2
        call rowlabel
        mov ax,(A_O2<<8)|'='
        stosw
        mov bx,[s_outi]
        shl bx,3
        fld qword [vals1+bx]
        mov ah,A_O2
        call pn_auto
.x:     popa
        ret

pane_numbars:
        pusha
        fldz
        fstp qword [nb_max]
        mov si,vals1
        mov cx,[pn]
.m:     fld qword [si]
        fcom qword [nb_max]
        fstsw ax
        sahf
        jbe .m2
        fst qword [nb_max]
.m2:    fstp st0
        add si,8
        loop .m
        xor bx,bx
.l:     cmp bx,[pn]
        jae .x
        mov dh,bl
        add dh,3
        mov dl,54
        call mkpos
        push bx
        shl bx,1
        mov cx,[rows1+bx]
        pop bx
        mov ah,A_GN
        mov byte [rl_attr],A_GN
        call rowlabel
        mov si,bx
        shl si,3
        fld qword [vals1+si]
        fld qword [nb_max]
        ftst
        fstsw ax
        sahf
        fstp st0
        je .z0
        fdiv qword [nb_max]
        fimul word [w11]
        frndint
        fistp word [tmpw]
        mov cx,[tmpw]
        jmp .z1
.z0:    fstp st0
        xor cx,cx
.z1:    test cx,cx
        jns .z2
        xor cx,cx
.z2:    mov dl,62
        mov ah,A_O1
        test bl,1
        jz .bl
        mov ah,A_O2
.bl:    jcxz .bd
        mov al,0DBh
        call pch
        inc dl
        dec cx
        jmp .bl
.bd:    mov si,bx
        shl si,3
        fld qword [vals1+si]
        mov dl,80
        call mkpos
        mov ah,A_GB
        call pnr_auto
        inc bx
        jmp .l
.x:     popa
        ret

pane_kinds:
        pusha
        mov dx,[ccol]
        call countkinds
        mov cx,[kn]
.so:    cmp cx,2
        jb .sd
        xor bx,bx
        mov dx,[kn]
        dec dx
.si:    cmp bx,dx
        jae .sn
        push dx
        mov dx,bx
        shl dx,2
        mov si,dx
        mov ax,[kbuf+si+2]
        cmp ax,[kbuf+si+6]
        jae .ns
        mov eax,[kbuf+si]
        xchg eax,[kbuf+si+4]
        mov [kbuf+si],eax
.ns:    pop dx
        inc bx
        jmp .si
.sn:    dec cx
        jmp .so
.sd:    xor ax,ax
        xor bx,bx
.tt:    cmp bx,[kn]
        jae .td
        mov si,bx
        shl si,2
        add ax,[kbuf+si+2]
        inc bx
        jmp .tt
.td:    mov [ktot],ax
        mov word [koth],0
        mov bx,4
.ot:    cmp bx,[kn]
        jae .od
        mov si,bx
        shl si,2
        mov ax,[kbuf+si+2]
        add [koth],ax
        inc bx
        jmp .ot
.od:    mov ax,[kbuf+2]
        cmp ax,[koth]
        jae .mo
        mov ax,[koth]
.mo:    mov [maxc],ax
        xor bx,bx
.ln:    cmp bx,[kn]
        jae .ld
        cmp bx,4
        jae .ld
        mov dh,bl
        add dh,3
        mov dl,54
        call mkpos
        mov si,bx
        shl si,2
        push si
        mov si,[kbuf+si]
        mov ah,A_GN
        mov cx,8
        call putcs
        pop si
        mov ax,[kbuf+si+2]
        call kbar
        inc bx
        jmp .ln
.ld:    cmp word [kn],4
        jbe .k
        mov dh,7
        mov dl,54
        mov si,s_others
        mov ah,A_GN
        call lbl
        mov ax,[koth]
        call kbar
.k:     mov dh,15
        mov dl,54
        mov si,s_kinds
        mov ah,A_GN
        call lbl
        mov ax,[kn]
        call itoa
        AT 15,61
        mov ah,A_GB
        cmp word [kn],4
        jbe .kc
        mov ah,A_W
.kc:    call puts
        mov si,s_of4
        mov ah,A_GT
        call puts
        mov dh,14
        mov dl,54
        mov si,s_count
        mov ah,A_GN
        call lbl
        mov ax,[ktot]
        call itoa
        AT 14,61
        mov ah,A_GB
        call puts
        popa
        ret

; AX count, DH row -> bar at col 63 + count
kbar:   pusha
        mov [kb_c],ax
        mov cx,[maxc]
        test cx,cx
        jz .x
        imul ax,ax,10
        push dx
        xor dx,dx
        div cx
        pop dx
        mov cx,ax
        mov dl,63
.b:     jcxz .bd
        mov ax,(A_O1<<8)|0DBh
        test dh,1
        jnz .bo
        mov ah,A_O2
.bo:    call pch
        inc dl
        dec cx
        jmp .b
.bd:    mov ax,[kb_c]
        call itoa
        mov dl,80
        call mkpos
        mov ah,A_GB
        call pnr_s
.x:     popa
        ret

pane_rowsum:
        pusha
        mov dh,20
        mov dl,54
        mov si,s_row
        mov ah,A_GN
        call lbl
        mov ax,[crow]
        inc ax
        call itoa
        AT 20,58
        mov ah,A_W
        call puts
        cmp byte [coltype],2
        jne .nn
        mov cx,[crow]
        xor dx,dx
        call cellp
        cmp byte [si],0
        je .nn
        AT 20,62
        mov ah,A_GB
        mov cx,17
        call putcs
.nn:    cmp word [crow],0
        jne .cal
        cmp byte [hashdr],0
        je .cal
        mov dh,22
        mov dl,54
        mov si,s_titlerow
        mov ah,A_GT
        call lbl
        jmp .x
.cal:   mov word [rs_n],0
        fldz
        fstp qword [rs_sum]
        xor dx,dx
.c:     mov cx,[crow]
        call cellp
        call cellkind
        cmp al,1
        jne .cn
        call loadnum
        fld st0
        fadd qword [rs_sum]
        fstp qword [rs_sum]
        cmp word [rs_n],0
        jne .cm
        fst qword [rs_min]
        fst qword [rs_max]
.cm:    fcom qword [rs_min]
        fstsw ax
        sahf
        jae .c2
        fst qword [rs_min]
.c2:    fcom qword [rs_max]
        fstsw ax
        sahf
        jbe .c3
        fst qword [rs_max]
.c3:    fstp st0
        inc word [rs_n]
.cn:    inc dx
        cmp dx,NCOL
        jb .c
        cmp word [rs_n],0
        jne .sh
        jmp .x
.sh:    mov dh,22
        mov dl,54
        mov si,s_sum_l
        mov ah,A_GN
        call lbl
        fld qword [rs_sum]
        AT 22,61
        mov ah,A_GB
        call pn_auto
        mov dl,67
        mov si,s_mean_l
        mov ah,A_GN
        call lbl
        fld qword [rs_sum]
        fidiv word [rs_n]
        AT 22,72
        mov ah,A_GB
        mov bl,2
        call pn_dec
        mov dh,23
        mov dl,54
        mov si,s_min_l
        mov ah,A_GN
        call lbl
        fld qword [rs_min]
        AT 23,61
        mov ah,A_GB
        call pn_auto
        mov dl,67
        mov si,s_max_l
        mov ah,A_GN
        call lbl
        fld qword [rs_max]
        AT 23,72
        mov ah,A_GB
        call pn_auto
.x:     popa
        ret

sel_prompt:
        AT 24,1
        movzx bx,byte [atype]
        dec bx
        shl bx,1
        mov si,[sl1names+bx]
        cmp byte [selmode],1
        je .b
        mov si,[sl2names+bx]
.b:     push si
        mov si,s_set
        mov ah,A_TG
        call puts
        pop si
        mov ah,A_TW
        call puts
        mov si,s_colon
        mov ah,A_TG
        call puts
        mov bl,[sel1]
        mov ah,A_TO1
        cmp byte [selmode],1
        je .c
        mov bl,[sel2]
        mov ah,A_TO2
.c:     call put_name
        mov si,s_shint
        mov ah,A_TW
        call puts
        ret

; SI key, BX label, AL ok, [kx] col
keyitem:
        push ax
        mov dh,24
        mov dl,[kx]
        call mkpos
        mov ah,A_TW
        test al,al
        jnz .a
        mov ah,A_TD
.a:     call puts
        mov al,' '
        stosw
        pop ax
        push ax
        mov ah,A_TN
        test al,al
        jnz .b
        mov ah,A_TD
.b:     mov si,bx
        call puts
        mov ax,di
        shr ax,1
        sub ax,24*80
        inc ax
        mov [kx],al
        pop ax
        ret

draw_keys:
        pusha
        mov dh,24
        mov dl,0
        call barrow
        cmp word [msg],0
        je .nm
        AT 24,1
        mov si,[msg]
        mov ah,A_TG
        call puts
        jmp .x
.nm:    cmp byte [selmode],0
        je .nk
        call sel_prompt
        jmp .x
.nk:    mov al,0
        cmp word [nnumc],2
        jb .k1
        mov al,1
.k1:    mov [ok12],al
        mov al,0
        cmp word [nchic],2
        jb .k2
        mov al,1
.k2:    mov [ok3],al
        AT 24,1
        mov si,s_width2
        mov ah,A_TN
        call puts
        mov si,s_kctl2
        mov ah,A_TW
        call puts
        mov byte [kx],18
        mov si,s_kf1
        mov bx,s_correl
        mov al,[ok12]
        call keyitem
        mov si,s_kf2
        mov bx,s_ttest
        mov al,[ok12]
        call keyitem
        mov si,s_kf3
        mov bx,s_chisq
        mov al,[ok3]
        call keyitem
        inc byte [kx]
        mov si,s_kf9
        mov bx,s_save
        mov al,1
        call keyitem
        mov si,s_kf10
        mov bx,s_load
        mov al,1
        call keyitem
        mov si,s_kesc
        mov bx,s_quit
        mov al,1
        call keyitem
.x:     popa
        ret

; ---------------------------------------------------------------- choose
avail:  mov al,[atype]
        cmp al,3
        je .c
        cmp word [nnumc],2
        jmp .r
.c:     cmp word [nchic],2
.r:     mov al,0
        jb .no
        mov al,1
.no:    ret

elig:   push bx
        xor bh,bh
        mov al,[coltype+bx]
        cmp byte [atype],3
        je .c
        cmp al,1
        jne .no
        jmp .yes
.c:     cmp al,2
        jne .no
        mov al,[colkinds+bx]
        cmp al,2
        jb .no
        cmp al,4
        ja .no
.yes:   mov al,1
        pop bx
        ret
.no:    xor al,al
        pop bx
        ret

; BL start, BH exclude, DL dir -> BL
next_elig:
        push cx
        mov cx,7
        mov ah,bl
.l:     add bl,dl
        cmp bl,0FFh
        jne .a
        mov bl,6
.a:     cmp bl,7
        jne .b
        mov bl,0
.b:     cmp bl,bh
        je .n
        call elig
        test al,al
        jnz .f
.n:     loop .l
        mov bl,ah
.f:     pop cx
        ret

set_default_sel:
        mov bl,[ccol]
        call elig
        test al,al
        jnz .s1
        mov bl,6
        mov bh,0FFh
        mov dl,1
        call next_elig
.s1:    mov [sel1],bl
        mov bh,bl
        mov dl,1
        call next_elig
        mov [sel2],bl
        ret

choose: mov [atype],al
        call avail
        test al,al
        jnz .ok
        movzx bx,byte [atype]
        dec bx
        shl bx,1
        mov ax,[atmsgs+bx]
        mov [msg],ax
        ret
.ok:    call set_default_sel
        mov byte [selmode],1
.l:     call draw_sheet
        call getkey
        cmp al,1Bh
        je .esc
        cmp al,0Dh
        je .ent
        call isext
        jne .l
        cmp ah,K_LT
        je .lt
        cmp ah,K_RT
        je .rt
        jmp .l
.lt:    mov dl,-1
        jmp .mv
.rt:    mov dl,1
.mv:    cmp byte [selmode],1
        jne .m2
        mov bl,[sel1]
        mov bh,0FFh
        call next_elig
        mov [sel1],bl
        jmp .l
.m2:    mov bl,[sel2]
        mov bh,[sel1]
        call next_elig
        mov [sel2],bl
        jmp .l
.ent:   cmp byte [selmode],1
        jne .run
        mov byte [selmode],2
        mov al,[sel2]
        cmp al,[sel1]
        jne .l
        mov bl,[sel1]
        mov bh,bl
        mov dl,1
        call next_elig
        mov [sel2],bl
        jmp .l
.run:   mov byte [selmode],0
        jmp run_analysis
.esc:   cmp byte [selmode],2
        jne .q
        mov byte [selmode],1
        jmp .l
.q:     mov byte [selmode],0
        ret

wait_tick:
        pusha
        xor ah,ah
        int 1Ah
        mov [tk],dx
.l:     xor ah,ah
        int 1Ah
        cmp dx,[tk]
        je .l
        popa
        ret

run_analysis:
.redo:  mov byte [anim],1
.a:     call draw_result
        cmp byte [anim],8
        jae .k
        call wait_tick
        inc byte [anim]
        jmp .a
.k:     call getkey
        cmp al,1Bh
        je .ret
        cmp al,09h
        jne .k
        mov al,[sel1]
        xchg al,[sel2]
        mov [sel1],al
        jmp .redo
.ret:   ret

; ---------------------------------------------------------------- results
draw_result:
        pusha
        call cls
        mov dh,0
        mov dl,0
        call barrow
        mov dh,24
        mov dl,0
        call barrow
        movzx bx,byte [atype]
        dec bx
        shl bx,1
        AT 0,1
        mov si,[rtitles+bx]
        mov ah,A_TB
        call puts
        AT 24,1
        mov si,[rkeys+bx]
        mov ah,A_TN
        call puts
        mov al,[atype]
        cmp al,1
        jne .n1
        call res_scatter
        jmp .x
.n1:    cmp al,2
        jne .n2
        call res_ttest
        jmp .x
.n2:    call res_chi
.x:     popa
        ret

; verdict at DI from st0 p (pops)
verdict:
        fcom qword [c_p05]
        fstsw ax
        sahf
        fstp st0
        jae .luck
        mov si,s_real
        mov ah,A_GB
        jmp puts
.luck:  mov si,s_luck
        mov ah,A_GB
        jmp puts

; SI str, DH row, DL col, AH attr : 7-segment LED text
ledputs:
        pusha
        mov [bp_attr],ah
.ch:    lodsb
        test al,al
        jz .done
        cmp al,' '
        jne .f0
        add dl,2
        jmp .ch
.f0:    mov bx,led_chars
        xor cx,cx
.f:     cmp byte [bx],0
        je .ch
        cmp al,[bx]
        je .got
        inc bx
        inc cx
        jmp .f
.got:   mov bx,cx
        mov al,[led_w+bx]
        mov [lw],al
        imul bx,bx,6
        add bx,led_map
        push dx
        xor cx,cx
.r:     mov al,[bx]
        mov ah,[bp_attr]
        cmp al,20h
        je .s1
        call pch
.s1:    cmp byte [lw],2
        jne .s2
        inc dl
        mov al,[bx+1]
        mov ah,[bp_attr]
        cmp al,20h
        je .s3
        call pch
.s3:    dec dl
.s2:    add bx,2
        inc dh
        inc cx
        cmp cx,3
        jb .r
        pop dx
        mov al,[lw]
        inc al
        add dl,al
        jmp .ch
.done:  popa
        ret

; ---- scatter
sc_compute:
        pusha
        xor di,di
        mov cx,[dstart]
.r:     movzx dx,byte [sel1]
        call cellp
        call cellkind
        cmp al,1
        jne .nx
        push si
        movzx dx,byte [sel2]
        call cellp
        call cellkind
        pop bx
        cmp al,1
        jne .nx
        push si
        mov si,bx
        call loadnum
        mov bx,di
        shl bx,3
        fstp qword [vals1+bx]
        pop si
        call loadnum
        fstp qword [vals2+bx]
        inc di
.nx:    inc cx
        cmp cx,NROW
        jb .r
        mov [sc_n],di
        cmp di,3
        jb .x
        mov si,vals1
        mov cx,di
        call compute_stats
        mov eax,[s_mean]
        mov [sc_mx],eax
        mov eax,[s_mean+4]
        mov [sc_mx+4],eax
        call cpminmax
        mov eax,[s_min]
        mov [sc_x0],eax
        mov eax,[s_min+4]
        mov [sc_x0+4],eax
        mov eax,[s_max]
        mov [sc_x1],eax
        mov eax,[s_max+4]
        mov [sc_x1+4],eax
        mov si,vals2
        mov cx,[sc_n]
        call compute_stats
        mov eax,[s_mean]
        mov [sc_my],eax
        mov eax,[s_mean+4]
        mov [sc_my+4],eax
        mov eax,[s_min]
        mov [sc_y0],eax
        mov eax,[s_min+4]
        mov [sc_y0+4],eax
        mov eax,[s_max]
        mov [sc_y1],eax
        mov eax,[s_max+4]
        mov [sc_y1+4],eax
        fldz
        fst qword [sc_sxx]
        fst qword [sc_syy]
        fstp qword [sc_sxy]
        xor bx,bx
        mov cx,[sc_n]
.s:     fld qword [vals1+bx]
        fsub qword [sc_mx]
        fld qword [vals2+bx]
        fsub qword [sc_my]
        fld st1
        fmul st0,st0
        fadd qword [sc_sxx]
        fstp qword [sc_sxx]
        fld st0
        fmul st0,st0
        fadd qword [sc_syy]
        fstp qword [sc_syy]
        fmulp st1,st0
        fadd qword [sc_sxy]
        fstp qword [sc_sxy]
        add bx,8
        loop .s
        mov byte [sc_ok],0
        fld qword [sc_sxx]
        ftst
        fstsw ax
        sahf
        fstp st0
        je .x
        fld qword [sc_syy]
        ftst
        fstsw ax
        sahf
        fstp st0
        je .x
        mov byte [sc_ok],1
        fld qword [sc_sxy]
        fdiv qword [sc_sxx]
        fst qword [sc_b]
        fmul qword [sc_mx]
        fstp qword [tmpq]
        fld qword [sc_my]
        fsub qword [tmpq]
        fstp qword [sc_a]
        fld qword [sc_sxx]
        fmul qword [sc_syy]
        fsqrt
        fstp qword [tmpq]
        fld qword [sc_sxy]
        fdiv qword [tmpq]
        fstp qword [sc_r]
        fld qword [sc_r]
        fmul st0,st0
        fstp qword [tmpq]
        fld1
        fsub qword [tmpq]
        fcom qword [c_tiny]
        fstsw ax
        sahf
        ja .t
        fstp st0
        fldz
        fstp qword [sc_p]
        jmp .x
.t:     fstp qword [tmpq]
        mov ax,[sc_n]
        sub ax,2
        mov [tmpw],ax
        fild word [tmpw]
        fst qword [tp_d]
        fdiv qword [tmpq]
        fsqrt
        fmul qword [sc_r]
        fstp qword [tp_t]
        call tp
        fstp qword [sc_p]
.x:     popa
        ret
cpminmax: ret

res_scatter:
        pusha
        cmp byte [anim],1
        jne .d
        call sc_compute
.d:     cmp word [sc_n],3
        jae .ok
        mov dh,10
        mov dl,20
        mov si,s_fewpairs
        mov ah,A_W
        call lbl
        jmp .x
.ok:    mov dh,2
        mov dl,5
.ya:    mov ax,(A_GD<<8)|0B3h
        call pch
        inc dh
        cmp dh,20
        jb .ya
        mov ax,(A_GD<<8)|0C0h
        call pch
        mov dl,6
.xa:    mov ax,(A_GD<<8)|0C4h
        call pch
        inc dl
        cmp dl,50
        jb .xa
        fld qword [sc_y1]
        AT 2,5
        mov ah,A_GT
        call pnr_auto
        fld qword [sc_y0]
        AT 19,5
        mov ah,A_GT
        call pnr_auto
        fld qword [sc_x0]
        AT 21,6
        mov ah,A_GT
        call pn_auto
        fld qword [sc_x1]
        AT 21,50
        mov ah,A_GT
        call pnr_auto
        AT 22,20
        mov ah,A_O1
        mov bl,[sel1]
        call put_name
        AT 1,0
        mov ah,A_O2
        mov bl,[sel2]
        call put_name
        mov di,grid
        mov cx,44*18
.gz:    mov byte [di],0
        inc di
        loop .gz
        mov bx,mapX
        mov si,sc_x0
        mov di,sc_x1
        mov ax,43
        xor dx,dx
        call map_setup
        mov bx,mapY
        mov si,sc_y0
        mov di,sc_y1
        mov ax,17
        xor dx,dx
        call map_setup
        movzx ax,byte [anim]
        mul word [sc_n]
        add ax,7
        shr ax,3
        mov cx,ax
        xor si,si
.pt:    jcxz .ptd
        fld qword [vals1+si]
        mov bx,mapX
        call map_v
        mov di,ax
        fld qword [vals2+si]
        mov bx,mapY
        call map_v
        mov dx,17
        sub dx,ax
        imul dx,dx,44
        add di,dx
        cmp byte [grid+di],255
        je .pn
        inc byte [grid+di]
.pn:    add si,8
        dec cx
        jmp .pt
.ptd:   cmp byte [sc_ok],0
        je .pts
        movzx ax,byte [anim]
        imul ax,ax,43
        shr ax,3
        mov [lnmax],ax
        xor cx,cx
.ln:    cmp cx,[lnmax]
        ja .pts
        mov [tmpw],cx
        fild word [tmpw]
        fidiv word [w43]
        fmul qword [mapX+8]
        fadd qword [sc_x0]
        fmul qword [sc_b]
        fadd qword [sc_a]
        cmp byte [mapY+16],0
        jne .lz
        fsub qword [sc_y0]
        fdiv qword [mapY+8]
        fimul word [w17]
        frndint
        fistp word [tmpw]
        mov ax,[tmpw]
        jmp .lc
.lz:    fstp st0
        mov ax,8
.lc:    test ax,ax
        js .lnx
        cmp ax,17
        jg .lnx
        mov dx,17
        sub dx,ax
        mov di,dx
        imul di,di,44
        add di,cx
        cmp byte [grid+di],0
        jne .lnx
        push dx
        mov dh,dl
        add dh,2
        mov dl,cl
        add dl,6
        mov ax,(A_W<<8)|0FAh
        call pch
        pop dx
.lnx:   inc cx
        jmp .ln
.pts:   xor di,di
.pg:    mov al,[grid+di]
        test al,al
        jz .pgn
        mov ah,2
        cmp al,1
        je .pgc
        mov ah,3
        cmp al,2
        je .pgc
        mov ah,4
.pgc:   mov al,ah
        mov ah,A_O1
        push ax
        mov ax,di
        mov bl,44
        div bl
        mov dh,al
        add dh,2
        mov dl,ah
        add dl,6
        pop ax
        call pch
.pgn:   inc di
        cmp di,44*18
        jb .pg
        cmp byte [sc_ok],0
        jne .rp
        mov si,s_dash
        mov dh,2
        mov dl,52
        mov ah,A_GT
        call ledputs
        jmp .x
.rp:    fld qword [sc_p]
        mov al,1
        call make_pstr
        mov dh,2
        mov dl,52
        mov ah,A_GB
        call ledputs
        cmp byte [anim],8
        jb .nv
        AT 6,52
        fld qword [sc_p]
        call verdict
.nv:    AT 8,52
        mov si,s_req
        mov ah,A_GN
        call puts
        fld qword [sc_r]
        mov ah,A_GB
        mov bl,3
        call pn_dec
        AT 9,52
        mov si,s_r2eq
        mov ah,A_GN
        call puts
        fld qword [sc_r]
        fmul st0,st0
        mov ah,A_GB
        mov bl,3
        call pn_dec
        AT 10,52
        mov si,s_neq2
        mov ah,A_GT
        call puts
        mov ax,[sc_n]
        call itoa
        mov ah,A_GT
        call puts
        AT 12,52
        mov si,s_regeq
        mov ah,A_GN
        call puts
        fld qword [sc_b]
        mov al,2
        call fmt
        mov di,eqb
        call cpz
        mov byte [di],0
        fld qword [sc_a]
        fabs
        mov al,2
        call fmt
        mov di,eqa
        call cpz
        mov byte [di],0
        mov bl,[sel2]
        call namelen_c
        mov dx,cx
        mov bl,[sel1]
        call namelen_c
        add dx,cx
        mov si,eqb
        call strlen
        add dx,cx
        mov si,eqa
        call strlen
        add dx,cx
        add dx,9
        mov [eq_len],dx
        AT 14,52
        mov ah,A_O2
        mov bl,[sel2]
        call put_name
        mov si,s_eqsp
        mov ah,A_GN
        call puts
        cmp word [eq_len],28
        jbe .one
        AT 15,53
        jmp .rest
.one:   mov ax,(A_GN<<8)|' '
        stosw
.rest:  mov si,eqb
        mov ah,A_GB
        call puts
        mov si,s_mul
        mov ah,A_GN
        call puts
        mov ah,A_O1
        mov bl,[sel1]
        call put_name
        mov si,s_plus
        fld qword [sc_a]
        ftst
        fstsw ax
        fstp st0
        sahf
        jae .ap
        mov si,s_minus
.ap:    mov ah,A_GN
        call puts
        mov si,eqa
        mov ah,A_GB
        call puts
.x:     popa
        ret

; ---- t-test
tt_compute:
        pusha
        movzx dx,byte [sel1]
        mov bx,vals1
        mov bp,rows1
        call getnums
        mov [t_n1],cx
        mov si,vals1
        call compute_stats
        mov si,s_mean
        mov di,t_m1
        call cpq
        mov si,s_sd
        mov di,t_sd1
        call cpq
        mov si,s_min
        mov di,t_lo
        call cpq
        mov si,s_max
        mov di,t_hi
        call cpq
        movzx dx,byte [sel2]
        mov bx,vals2
        mov bp,rows2
        call getnums
        mov [t_n2],cx
        mov si,vals2
        call compute_stats
        mov si,s_mean
        mov di,t_m2
        call cpq
        mov si,s_sd
        mov di,t_sd2
        call cpq
        fld qword [s_min]
        fcom qword [t_lo]
        fstsw ax
        sahf
        jae .a
        fst qword [t_lo]
.a:     fstp st0
        fld qword [s_max]
        fcom qword [t_hi]
        fstsw ax
        sahf
        jbe .b
        fst qword [t_hi]
.b:     fstp st0
        mov bx,mapA
        mov si,t_lo
        mov di,t_hi
        mov ax,12
        xor dx,dx
        call map_setup
        xor bx,bx
.z:     mov word [hb+bx],0
        mov word [hb2+bx],0
        add bx,2
        cmp bx,24
        jb .z
        mov si,vals1
        mov cx,[t_n1]
.h1:    fld qword [si]
        mov bx,mapA
        call bin_v
        mov bx,ax
        shl bx,1
        inc word [hb+bx]
        add si,8
        loop .h1
        mov si,vals2
        mov cx,[t_n2]
.h2:    fld qword [si]
        mov bx,mapA
        call bin_v
        mov bx,ax
        shl bx,1
        inc word [hb2+bx]
        add si,8
        loop .h2
        xor ax,ax
        xor bx,bx
.mx:    cmp [hb+bx],ax
        jbe .m1
        mov ax,[hb+bx]
.m1:    cmp [hb2+bx],ax
        jbe .m2
        mov ax,[hb2+bx]
.m2:    add bx,2
        cmp bx,22
        jb .mx
        mov [maxc],ax
        mov byte [t_uok],0
        cmp word [t_n1],2
        jb .pd
        cmp word [t_n2],2
        jb .pd
        fld qword [t_sd1]
        fmul st0,st0
        fidiv word [t_n1]
        fstp qword [t_va]
        fld qword [t_sd2]
        fmul st0,st0
        fidiv word [t_n2]
        fstp qword [t_vb]
        fld qword [t_va]
        fadd qword [t_vb]
        fst qword [tmpq]
        ftst
        fstsw ax
        sahf
        fstp st0
        je .pd
        mov byte [t_uok],1
        fld qword [tmpq]
        fsqrt
        fstp qword [tmpq2]
        fld qword [t_m2]
        fsub qword [t_m1]
        fdiv qword [tmpq2]
        fst qword [t_t2]
        fstp qword [tp_t]
        fld qword [t_va]
        fmul st0,st0
        mov ax,[t_n1]
        dec ax
        mov [tmpw],ax
        fidiv word [tmpw]
        fld qword [t_vb]
        fmul st0,st0
        mov ax,[t_n2]
        dec ax
        mov [tmpw],ax
        fidiv word [tmpw]
        faddp st1,st0
        fstp qword [tmpq2]
        fld qword [tmpq]
        fmul st0,st0
        fdiv qword [tmpq2]
        fst qword [t_df2]
        fstp qword [tp_d]
        call tp
        fstp qword [t_p2]
.pd:    mov byte [t_pok],0
        mov ax,[t_n1]
        cmp ax,[t_n2]
        jne .x
        cmp ax,2
        jb .x
        mov cx,ax
        xor bx,bx
.rc:    mov ax,[rows1+bx]
        cmp ax,[rows2+bx]
        jne .x
        add bx,2
        loop .rc
        mov cx,[t_n1]
        xor bx,bx
.dd:    fld qword [vals2+bx]
        fsub qword [vals1+bx]
        fstp qword [vals3+bx]
        add bx,8
        loop .dd
        mov si,vals3
        mov cx,[t_n1]
        call compute_stats
        fld qword [s_sd]
        ftst
        fstsw ax
        sahf
        fstp st0
        je .x
        mov byte [t_pok],1
        fild word [t_n1]
        fsqrt
        fmul qword [s_mean]
        fdiv qword [s_sd]
        fst qword [t_t1]
        fstp qword [tp_t]
        mov ax,[t_n1]
        dec ax
        mov [t_df1],ax
        mov [tmpw],ax
        fild word [tmpw]
        fstp qword [tp_d]
        call tp
        fstp qword [t_p1]
.x:     popa
        ret

cpq:    mov eax,[si]
        mov [di],eax
        mov eax,[si+4]
        mov [di+4],eax
        ret

; BX=hist ptr, AL dir(0 up,1 down)
tt_bars:
        pusha
        mov [tb_dir],al
        mov [tb_h],bx
        mov byte [tb_at],A_O1
        test al,al
        jz .s
        mov byte [tb_at],A_O2
.s:     xor bx,bx
.l:     mov si,[tb_h]
        mov ax,[si+bx]
        imul ax,ax,6
        movzx cx,byte [anim]
        mul cx
        mov cx,[maxc]
        shl cx,3
        test cx,cx
        jz .n
        push bx
        mov bx,cx
        shr bx,1
        add ax,bx
        xor dx,dx
        div cx
        pop bx
        mov cx,ax
        mov dl,bl
        shl dl,1
        add dl,2
        mov dh,8
        cmp byte [tb_dir],0
        je .r
        mov dh,10
.r:     jcxz .n
        mov al,0DBh
        mov ah,[tb_at]
        call pch
        inc dl
        call pch
        inc dl
        call pch
        sub dl,2
        cmp byte [tb_dir],0
        jne .dn
        dec dh
        jmp .c
.dn:    inc dh
.c:     dec cx
        jmp .r
.n:     add bx,2
        cmp bx,24
        jb .l
        popa
        ret

; st0 mean -> col
tt_mcol:
        mov bx,mapM
        call map_v
        ret

res_ttest:
        pusha
        cmp byte [anim],1
        jne .d
        call tt_compute
.d:     mov bx,hb
        mov al,0
        call tt_bars
        mov bx,hb2
        mov al,1
        call tt_bars
        fld qword [t_lo]
        AT 9,2
        mov ah,A_GT
        call pn_auto
        fld qword [t_hi]
        AT 9,50
        mov ah,A_GT
        call pnr_auto
        mov bx,mapM
        mov si,t_lo
        mov di,t_hi
        mov ax,46
        mov dx,2
        call map_setup
        cmp byte [anim],8
        jb .nm
        fld qword [t_m1]
        call tt_mcol
        mov dl,al
        mov dh,2
        mov ax,(A_W<<8)|1Fh
        call pch
        fld qword [t_m2]
        call tt_mcol
        mov dl,al
        mov dh,16
        mov ax,(A_W<<8)|1Eh
        call pch
.nm:    AT 3,52
        mov ah,A_O1
        mov bl,[sel1]
        call put_name
        AT 11,52
        mov ah,A_O2
        mov bl,[sel2]
        call put_name
        mov dh,4
        mov si,t_m1
        mov di,t_sd1
        mov bx,[t_n1]
        call tt_side
        mov dh,12
        mov si,t_m2
        mov di,t_sd2
        mov bx,[t_n2]
        call tt_side
        mov dh,17
        mov dl,0
        call mkpos
        mov cx,80
        mov ax,(A_GD<<8)|0C4h
        rep stosw
        mov dh,18
        mov dl,2
        mov si,s_paired
        mov ah,A_W
        call lbl
        mov si,s_same
        mov ah,A_GT
        add di,2
        call puts
        mov dh,18
        mov dl,42
        mov si,s_unpaired
        mov ah,A_W
        call lbl
        mov si,s_diff
        mov ah,A_GT
        add di,2
        call puts
        cmp byte [t_pok],0
        je .p0
        fld qword [t_p1]
        mov al,1
        call make_pstr
        mov dh,19
        mov dl,2
        mov ah,A_GB
        call ledputs
        AT 22,2
        mov si,s_teq
        mov ah,A_GN
        call puts
        fld qword [t_t1]
        mov bl,2
        call pn_dec
        mov si,s_dfeq
        call puts
        mov ax,[t_df1]
        call itoa
        mov ah,A_GN
        call puts
        cmp byte [anim],8
        jb .u
        AT 23,2
        fld qword [t_p1]
        call verdict
        jmp .u
.p0:    mov si,s_dash
        mov dh,19
        mov dl,2
        mov ah,A_GT
        call ledputs
        mov dh,22
        mov dl,2
        mov si,s_needsame
        mov ah,A_GT
        call lbl
.u:     cmp byte [t_uok],0
        je .u0
        fld qword [t_p2]
        mov al,1
        call make_pstr
        mov dh,19
        mov dl,42
        mov ah,A_GB
        call ledputs
        AT 22,42
        mov si,s_teq
        mov ah,A_GN
        call puts
        fld qword [t_t2]
        mov bl,2
        call pn_dec
        mov si,s_dfeq
        call puts
        fld qword [t_df2]
        mov bl,1
        call pn_dec
        cmp byte [anim],8
        jb .x
        AT 23,42
        fld qword [t_p2]
        call verdict
        jmp .x
.u0:    mov si,s_dash
        mov dh,19
        mov dl,42
        mov ah,A_GT
        call ledputs
.x:     popa
        ret

; DH row, SI mean ptr, DI sd ptr, BX n
tt_side:
        pusha
        mov [ts_n],bx
        mov [ts_sd],di
        mov dl,52
        push si
        mov si,s_mean_l
        mov ah,A_GN
        call lbl
        pop si
        fld qword [si]
        mov dl,58
        call mkpos
        mov ah,A_GB
        mov bl,2
        call pn_dec
        inc dh
        mov dl,52
        mov si,s_sd_l
        mov ah,A_GN
        call lbl
        mov si,[ts_sd]
        fld qword [si]
        mov dl,58
        call mkpos
        mov ah,A_GB
        mov bl,2
        call pn_dec
        inc dh
        mov dl,52
        mov si,s_n_l
        mov ah,A_GN
        call lbl
        mov ax,[ts_n]
        call itoa
        mov dl,58
        call mkpos
        mov ah,A_GB
        call puts
        popa
        ret

; ---- chi-square
; find index of cell SI in list at BX (count CX) -> AX
kfind:  push bx
        push cx
        push di
        xor ax,ax
.l:     cmp ax,cx
        jae .nf
        mov di,[bx]
        call cellcmp
        je .f
        add bx,4
        inc ax
        jmp .l
.nf:    mov ax,0FFFFh
.f:     pop di
        pop cx
        pop bx
        ret

chi_compute:
        pusha
        movzx dx,byte [sel1]
        call countkinds
        mov cx,[kn]
        mov [c_na],cx
        mov si,kbuf
        mov di,kA
        shl cx,2
.c1:    mov al,[si]
        mov [di],al
        inc si
        inc di
        loop .c1
        movzx dx,byte [sel2]
        call countkinds
        mov cx,[kn]
        mov [c_nb],cx
        mov si,kbuf
        mov di,kB
        shl cx,2
.c2:    mov al,[si]
        mov [di],al
        inc si
        inc di
        loop .c2
        mov di,obs
        mov cx,16
.z:     mov word [di],0
        add di,2
        loop .z
        mov word [c_N],0
        mov cx,[dstart]
.r:     movzx dx,byte [sel1]
        call cellp
        cmp byte [si],0
        je .nx
        push cx
        mov bx,kA
        mov cx,[c_na]
        call kfind
        pop cx
        mov [tmpw],ax
        movzx dx,byte [sel2]
        call cellp
        cmp byte [si],0
        je .nx
        push cx
        mov bx,kB
        mov cx,[c_nb]
        call kfind
        pop cx
        mov bx,[tmpw]
        shl bx,2
        add bx,ax
        shl bx,1
        inc word [obs+bx]
        inc word [c_N]
.nx:    inc cx
        cmp cx,NROW
        jb .r
        xor bx,bx
.rt:    mov word [rtot+bx],0
        mov word [ctot+bx],0
        add bx,2
        cmp bx,8
        jb .rt
        xor si,si
.ri:    xor di,di
.rj:    mov bx,si
        shl bx,2
        add bx,di
        shl bx,1
        mov ax,[obs+bx]
        mov bx,si
        shl bx,1
        add [rtot+bx],ax
        mov bx,di
        shl bx,1
        add [ctot+bx],ax
        inc di
        cmp di,4
        jb .rj
        inc si
        cmp si,4
        jb .ri
        fldz
        fstp qword [c_x2]
        xor si,si
.ei:    cmp si,[c_na]
        jae .ed
        xor di,di
.ej:    cmp di,[c_nb]
        jae .en
        mov bx,si
        shl bx,1
        fild word [rtot+bx]
        mov bx,di
        shl bx,1
        fimul word [ctot+bx]
        fidiv word [c_N]
        mov bx,si
        shl bx,2
        add bx,di
        push bx
        shl bx,3
        fst qword [expv+bx]
        pop bx
        shl bx,1
        ftst
        fstsw ax
        sahf
        je .e0
        fild word [obs+bx]
        fsub st0,st1
        fmul st0,st0
        fdiv st0,st1
        fadd qword [c_x2]
        fstp qword [c_x2]
.e0:    fstp st0
        inc di
        jmp .ej
.en:    inc si
        jmp .ei
.ed:    mov ax,[c_na]
        dec ax
        mov bx,[c_nb]
        dec bx
        imul ax,bx
        mov [cq_k],ax
        mov [c_df],ax
        fld qword [c_x2]
        fstp qword [cq_x]
        call chiq
        fstp qword [c_p]
        popa
        ret

; DH row: horizontal line of the cross table
ch_hline:
        pusha
        mov dl,[cx0]
        mov cl,dl
        add cl,[ch_tw]
.l:     cmp dl,cl
        jae .d
        mov ax,(A_GD<<8)|0C4h
        call pch
        inc dl
        jmp .l
.d:     mov dl,[cx0]
        add dl,9
        mov ax,(A_GD<<8)|0C5h
        call pch
        xor bx,bx
.j:     cmp bx,[c_nb]
        jae .x
        mov ax,bx
        imul ax,ax,14
        add al,[cx0]
        add al,23
        mov dl,al
        mov ax,(A_GD<<8)|0C5h
        call pch
        inc bx
        jmp .j
.x:     popa
        ret

; DH row: vertical separators
ch_vsep:
        pusha
        mov dl,[cx0]
        add dl,9
        mov ax,(A_GD<<8)|0B3h
        call pch
        xor bx,bx
.j:     cmp bx,[c_nb]
        jae .x
        mov ax,bx
        imul ax,ax,14
        add al,[cx0]
        add al,23
        mov dl,al
        mov ax,(A_GD<<8)|0B3h
        call pch
        inc bx
        jmp .j
.x:     popa
        ret

; AX number -> right aligned, end column DL (exclusive), row DH, attr [ch_a]
ch_num: pusha
        call itoa
        call mkpos
        mov ah,[ch_a]
        call pnr_s
        popa
        ret

res_chi:
        pusha
        cmp byte [anim],1
        jne .d
        call chi_compute
.d:     mov ax,[c_nb]
        imul ax,ax,14
        add ax,16
        mov [ch_tw],ax
        mov bx,80
        sub bx,ax
        shr bx,1
        mov [cx0],bl
        xor bx,bx
.lg:    cmp bx,[c_nb]
        jae .lgd
        mov ax,bx
        imul ax,ax,14
        add al,[cx0]
        add al,10
        mov dl,al
        mov dh,2
        mov al,[chi_ch+bx]
        mov ah,[chi_at+bx]
        call pch
        inc dl
        call pch
        add dl,2
        call mkpos
        push bx
        shl bx,2
        mov si,[kB+bx]
        pop bx
        mov ah,A_GN
        mov cx,9
        call putcs
        inc bx
        jmp .lg
.lgd:   mov dh,3
        mov dl,[cx0]
        add dl,[ch_tw]
        call mkpos
        mov si,s_expnote
        mov ah,A_GT
        call pnr_s
        mov ax,[ch_tw]
        sub ax,10
        mov [ch_bw],ax
        movzx cx,byte [anim]
        mul cx
        shr ax,3
        mov [ch_lim],ax
        mov word [ch_i],0
.bi:    mov si,[ch_i]
        cmp si,[c_na]
        jae .bd
        mov ax,si
        shl al,1
        add al,4
        mov [ch_row],al
        mov dh,al
        mov dl,[cx0]
        call mkpos
        shl si,2
        mov si,[kA+si]
        mov ah,A_GB
        mov cx,9
        call putcs
        mov bx,[ch_i]
        shl bx,1
        mov ax,[rtot+bx]
        mov [ch_rt],ax
        mov word [ch_cum],0
        mov word [ch_prev],0
        mov word [ch_j],0
.bj:    mov di,[ch_j]
        cmp di,[c_nb]
        jae .bje
        mov bx,[ch_i]
        shl bx,2
        add bx,di
        shl bx,1
        mov ax,[obs+bx]
        add [ch_cum],ax
        mov ax,[ch_cum]
        mul word [ch_bw]
        mov cx,[ch_rt]
        test cx,cx
        jz .bje
        push cx
        shr cx,1
        add ax,cx
        pop cx
        xor dx,dx
        div cx
        mov cx,[ch_prev]
        mov [ch_prev],ax
.fill:  cmp cx,[ch_prev]
        jae .fd
        cmp cx,[ch_lim]
        jae .fd
        mov dl,cl
        add dl,[cx0]
        add dl,10
        mov dh,[ch_row]
        mov bx,[ch_j]
        mov al,[chi_ch+bx]
        mov ah,[chi_at+bx]
        call pch
        inc cx
        jmp .fill
.fd:    inc word [ch_j]
        jmp .bj
.bje:   inc word [ch_i]
        jmp .bi
.bd:    mov ax,[c_na]
        shl ax,1
        add ax,4
        mov [ch_hr],ax
        add ax,[c_na]
        add ax,3
        mov [ch_last],ax
        xor bx,bx
.hn:    cmp bx,[c_nb]
        jae .hnd
        mov ax,bx
        imul ax,ax,14
        add al,[cx0]
        add al,12
        mov dl,al
        mov dh,[ch_hr]
        call mkpos
        push bx
        shl bx,2
        mov si,[kB+bx]
        pop bx
        mov ah,A_GB
        mov cx,9
        call putcs
        inc bx
        jmp .hn
.hnd:   mov ax,[c_nb]
        imul ax,ax,14
        add al,[cx0]
        add al,11
        mov [ch_tx],al
        mov dh,[ch_hr]
        mov dl,al
        mov si,s_total
        mov ah,A_GT
        call lbl
        mov dh,[ch_hr]
        call ch_vsep
        inc dh
        call ch_hline
        mov dh,[ch_last]
        dec dh
        call ch_hline
        mov dh,[ch_last]
        call ch_vsep
        mov word [ch_i],0
.ri:    mov si,[ch_i]
        cmp si,[c_na]
        jae .rid
        mov ax,si
        add al,[ch_hr]
        add al,2
        mov [ch_row],al
        mov dh,al
        call ch_vsep
        mov dl,[cx0]
        call mkpos
        shl si,2
        mov si,[kA+si]
        mov ah,A_GB
        mov cx,9
        call putcs
        mov word [ch_j],0
.rj:    mov bx,[ch_j]
        cmp bx,[c_nb]
        jae .rjd
        mov bx,[ch_i]
        shl bx,2
        add bx,[ch_j]
        mov [ch_k],bx
        shl bx,1
        mov ax,[obs+bx]
        mov cx,[ch_j]
        imul cx,cx,14
        add cl,[cx0]
        add cl,15
        mov dl,cl
        mov dh,[ch_row]
        mov byte [ch_a],A_GB
        call ch_num
        mov dl,cl
        call mkpos
        mov ax,(A_GT<<8)|' '
        stosw
        mov al,'('
        stosw
        mov bx,[ch_k]
        shl bx,3
        fld qword [expv+bx]
        mov al,1
        call fmt
        call strlen
        mov ax,4
        sub ax,cx
        jbe .ep
        mov cx,ax
        mov ax,(A_GT<<8)|' '
        rep stosw
.ep:    mov ah,A_GT
        call puts
        mov al,')'
        stosw
        inc word [ch_j]
        jmp .rj
.rjd:   mov bx,[ch_i]
        shl bx,1
        mov ax,[rtot+bx]
        mov dl,[ch_tx]
        add dl,5
        mov dh,[ch_row]
        mov byte [ch_a],A_GB
        call ch_num
        inc word [ch_i]
        jmp .ri
.rid:   mov dh,[ch_last]
        mov dl,[cx0]
        mov si,s_total
        mov ah,A_GT
        call lbl
        xor bx,bx
.tj:    cmp bx,[c_nb]
        jae .tjd
        push bx
        shl bx,1
        mov ax,[ctot+bx]
        pop bx
        mov cx,bx
        imul cx,cx,14
        add cl,[cx0]
        add cl,15
        mov dl,cl
        mov dh,[ch_last]
        mov byte [ch_a],A_GB
        call ch_num
        inc bx
        jmp .tj
.tjd:   mov ax,[c_N]
        mov dl,[ch_tx]
        add dl,5
        mov dh,[ch_last]
        mov byte [ch_a],A_GB
        call ch_num
        cmp word [ch_last],17
        ja .nodiv
        mov dh,19
        mov dl,0
        call mkpos
        mov cx,80
        mov ax,(A_GD<<8)|0C4h
        rep stosw
.nodiv: fld qword [c_p]
        mov al,1
        call make_pstr
        mov dh,20
        mov dl,19
        mov ah,A_GB
        call ledputs
        AT 20,44
        mov si,s_chieq
        mov ah,A_GN
        call puts
        fld qword [c_x2]
        mov ah,A_GB
        mov bl,1
        call pn_dec
        AT 21,44
        mov si,s_dfeq2
        mov ah,A_GN
        call puts
        mov ax,[c_df]
        call itoa
        mov ah,A_GB
        call puts
        mov si,s_nN
        mov ah,A_GN
        call puts
        mov ax,[c_N]
        call itoa
        mov ah,A_GB
        call puts
        cmp byte [anim],8
        jb .x
        AT 23,19
        fld qword [c_p]
        call verdict
.x:     popa
        ret

; ---------------------------------------------------------------- load menu
NSMP equ 5
SAVEMAX equ 9216

load_menu:
        mov byte [wmode],0
        cmp byte [nohdd],0
        jne .ns
        call drw_read_cab
.ns:    call lw_first
.l:     call draw_sheet
        call draw_loadwin
        call getkey
        cmp al,1Bh
        je .r
        cmp al,0Dh
        je .go
        call isext
        jne .l
        cmp ah,K_UP
        jne .k1
        mov dl,-1
        call lw_move
        jmp .l
.k1:    cmp ah,K_DN
        jne .k2
        mov dl,1
        call lw_move
        jmp .l
.k2:    cmp byte [nohdd],0
        jne .l
        cmp ah,K_LT
        jne .k3
        cmp byte [cab_no],0
        je .l
        dec byte [cab_no]
        jmp .cab
.k3:    cmp ah,K_RT
        jne .l
        cmp byte [cab_no],9
        jae .l
        inc byte [cab_no]
.cab:   call drw_read_cab
        mov byte [wsel],CABSEL
        jmp .l
.go:    cmp byte [wsel],CABSEL
        jne .g1
        mov dl,1
        call lw_move
        jmp .l
.g1:    movzx bx,byte [wsel]
        cmp bx,10
        jae .smp
        cmp byte [cab_ss+bx],0
        je .l
        mov al,[cab_no]
        mov ah,10
        mul ah
        add al,bl
        jmp load_drawer
.smp:   mov ax,bx
        sub ax,10
        jmp load_sample
.r:     ret

lw_first:
        mov byte [wsel],10
        cmp byte [nohdd],0
        jne .r
        mov byte [wsel],CABSEL
.r:     ret

; BX drawer -> ZF=0 if selectable in this window
dr_ok:  cmp byte [wmode],0
        jne .s
        cmp byte [cab_ss+bx],0
        ret
.s:     cmp byte [cab_kind+bx],0
        je .y
        cmp al,al
        ret
.y:     or bx,bx
        jnz .r
        cmp bl,1
.r:     ret

; DL = -1 / 1
lw_move:
        mov al,[wsel]
        mov ah,10+NSMP
        cmp byte [wmode],0
        je .m
        mov ah,10
.m:     cmp al,CABSEL
        jne .l
        cmp dl,1
        jne .x
        mov al,0FFh
.l:     add al,dl
        cmp al,0FFh
        je .cab
        cmp al,ah
        jae .x
        cmp al,10
        jae .ok
        cmp byte [nohdd],0
        jne .l
        movzx bx,al
        call dr_ok
        jz .l
.ok:    mov [wsel],al
.x:     ret
.cab:   cmp byte [nohdd],0
        jne .x
        mov al,CABSEL
        jmp .ok

; DH top, DL left, CH height, CL width, SI title
win_box:
        pusha
        mov [wb_t],dh
        mov [wb_l],dl
        mov [wb_h],ch
        mov [wb_w],cl
        xor bx,bx
.r:     push dx
        add dh,bl
        call mkpos
        pop dx
        movzx cx,byte [wb_w]
        mov ax,0020h
        rep stosw
        inc bl
        cmp bl,[wb_h]
        jb .r
        mov dl,[wb_l]
        inc dl
.hz:    mov al,[wb_l]
        add al,[wb_w]
        dec al
        cmp dl,al
        jae .hd
        mov dh,[wb_t]
        mov ax,(A_GB<<8)|0CDh
        call pch
        mov dh,[wb_t]
        add dh,[wb_h]
        dec dh
        call pch
        inc dl
        jmp .hz
.hd:    mov dh,[wb_t]
        inc dh
.vt:    mov al,[wb_t]
        add al,[wb_h]
        dec al
        cmp dh,al
        jae .vd
        mov dl,[wb_l]
        mov ax,(A_GB<<8)|0BAh
        call pch
        mov dl,[wb_l]
        add dl,[wb_w]
        dec dl
        call pch
        inc dh
        jmp .vt
.vd:    mov dh,[wb_t]
        mov dl,[wb_l]
        mov ax,(A_GB<<8)|0C9h
        call pch
        add dl,[wb_w]
        dec dl
        mov al,0BBh
        call pch
        add dh,[wb_h]
        dec dh
        mov al,0BCh
        call pch
        mov dl,[wb_l]
        mov al,0C8h
        call pch
        mov dh,[wb_t]
        mov dl,[wb_l]
        add dl,3
        mov ah,A_GB
        call lbl
        popa
        ret

; read the labels of cabinet [cab_no]
drw_read_cab:
        pusha
        push es
        push ds
        pop es
        mov byte [ci],0
.l:     mov al,[cab_no]
        mov ah,10
        mul ah
        add al,[ci]
        mov [drwi],al
        call hd_dlba
        add ax,255
        call hd_read
        mov cl,0FFh
        jc .k
        mov cl,[secbuf+12]
        cmp cl,1
        jb .em
        cmp cl,4
        jbe .k
.em:    xor cl,cl
.k:     movzx bx,byte [ci]
        mov [cab_kind+bx],cl
        mov byte [cab_ss+bx],0
        mov ax,bx
        imul ax,ax,12
        add ax,cab_name
        mov di,ax
        mov si,secbuf
        mov cx,12
        cld
        rep movsb
        cmp byte [cab_kind+bx],2
        jne .n
        cmp word [secbuf+15],0
        jne .n
        mov al,[drwi]
        call hd_dlba
        call hd_read
        jc .n
        mov si,secbuf
        mov di,s_ssmark
        mov cx,10
        repe cmpsb
        jne .n
        mov byte [cab_ss+bx],1
.n:     inc byte [ci]
        cmp byte [ci],10
        jb .l
        pop es
        popa
        ret

; DH first row; [wx] left col, [wwid] bar width, [wsel], [wmode]
draw_drawers:
        pusha
        mov [dd_row],dh
        xor bx,bx
.l:     mov dh,[dd_row]
        add dh,bl
        xor al,al
        cmp byte [wmode],0
        jne .sv
        mov al,[cab_ss+bx]
        jmp .s1
.sv:    cmp byte [cab_kind+bx],0
        jne .s1
        mov al,1
.s1:    mov ah,A_GT
        test al,al
        jz .a1
        mov ah,A_GB
.a1:    cmp bl,[wsel]
        jne .a2
        push ax
        mov dl,[wx]
        call mkpos
        mov cx,[wwid]
        mov ax,(A_CUR<<8)|' '
        rep stosw
        pop ax
        mov ah,A_CUR
.a2:    mov [dd_a],ah
        mov al,[cab_no]
        mov cl,10
        mul cl
        add al,bl
        xor ah,ah
        div cl
        add ax,3030h
        mov [dd_num],ax
        mov dl,[wx]
        inc dl
        call mkpos
        mov ah,A_W
        cmp bl,[wsel]
        jne .nb
        mov ah,A_CUR
.nb:    mov al,[dd_num]
        stosw
        mov al,[dd_num+1]
        stosw
        cmp byte [cab_kind+bx],0
        je .nx
        add di,4
        push bx
        imul bx,bx,12
        lea si,[cab_name+bx]
        pop bx
        mov cx,12
        mov ah,[dd_a]
.nm:    lodsb
        stosw
        loop .nm
        add di,4
        movzx si,byte [cab_kind+bx]
        mov al,'?'
        cmp si,4
        ja .kk
        mov al,[s_kletters+si-1]
.kk:    mov ah,[dd_a]
        stosw
        cmp byte [cab_ss+bx],0
        je .nx
        add di,4
        mov si,s_ssdata
        call puts
.nx:    inc bx
        cmp bx,10
        jb .l
        popa
        ret

; DH row : "Cabinet N <>" line, inverse if focused
cab_row:
        pusha
        mov ah,A_GB
        mov [cr_a],ah
        mov byte [cr_a2],A_W
        mov byte [cr_a3],A_GT
        cmp byte [wsel],CABSEL
        jne .n
        mov dl,[wx]
        call mkpos
        mov cx,[wwid]
        mov ax,(A_CUR<<8)|' '
        rep stosw
        mov byte [cr_a],A_CUR
        mov byte [cr_a2],A_CUR
        mov byte [cr_a3],A_CUR
.n:     mov dl,[wx]
        inc dl
        mov si,s_cabinet
        mov ah,[cr_a]
        call lbl
        mov al,[cab_no]
        add al,'0'
        mov ah,[cr_a2]
        stosw
        mov si,s_cabarr
        mov ah,[cr_a3]
        call puts
        popa
        ret

draw_loadwin:
        pusha
        mov dh,2
        mov dl,10
        mov ch,21
        mov cl,60
        mov si,s_lwtitle
        call win_box
        cmp byte [nohdd],0
        je .hd
        mov dh,5
        mov dl,15
        mov si,s_nohdd2
        mov ah,A_GT
        call lbl
        jmp .smp
.hd:    mov byte [wx],13
        mov word [wwid],54
        mov dh,4
        call cab_row
        mov dh,5
        call draw_drawers
.smp:   mov dh,16
        mov dl,13
        mov si,s_smpdata
        mov ah,A_GB
        call lbl
        xor bx,bx
.it:    cmp bx,NSMP
        jae .d
        mov dh,bl
        add dh,17
        mov byte [lw_a],A_GN
        mov al,bl
        add al,10
        cmp al,[wsel]
        jne .ia
        mov dl,13
        call mkpos
        mov ax,(A_CUR<<8)|' '
        mov cx,54
        rep stosw
        mov byte [lw_a],A_CUR
.ia:    push bx
        imul bx,bx,8
        mov dl,15
        call mkpos
        mov si,[samples+bx]
        mov ah,[lw_a]
        call puts
        mov dl,30
        call mkpos
        mov si,[samples+bx+2]
        mov ah,[lw_a]
        cmp ah,A_CUR
        je .ib
        mov ah,A_GB
.ib:    call puts
        mov dl,53
        call mkpos
        mov si,[samples+bx+4]
        mov ah,[lw_a]
        cmp ah,A_CUR
        je .ic
        mov ah,A_GT
.ic:    call puts
        pop bx
        inc bx
        jmp .it
.d:     popa
        ret

; ---------------------------------------------------------------- save
do_save:
        cmp byte [nohdd],0
        je .h
        mov word [msg],m_nohdd
        ret
.h:     cmp byte [curdrw],0FFh
        je .new
        mov di,msgbuf
        mov si,s_ov1
        call cpz
        mov al,[curdrw]
        call put2d
        mov si,s_ov2
        call cpz
        mov si,sheetnamebuf
        call cpz
        mov si,s_ov3
        call cpz
        mov byte [di],0
        mov word [msg],msgbuf
        mov byte [quitask],2
        ret
.new:   call save_window
        jc .r
        mov [dsel],al
        call write_sheet
        jc save_err
        mov al,[dsel]
        mov [curdrw],al
        mov si,namebuf
        mov di,curname
        mov cx,12
.c:     mov al,[si]
        mov [di],al
        inc si
        inc di
        loop .c
        call name_from_cur
        jmp saved_msg
.r:     ret

save_err:
        mov word [msg],m_wrerr
        ret

save_over:
        mov al,[curdrw]
        mov [dsel],al
        mov si,curname
        mov di,namebuf
        mov cx,12
.c:     mov al,[si]
        mov [di],al
        inc si
        inc di
        loop .c
        call write_sheet
        jc save_err
saved_msg:
        mov di,msgbuf
        mov si,s_sv1
        call cpz
        mov al,[dsel]
        call put2d
        mov byte [di],0
        mov word [msg],msgbuf
        ret

; SI asciiz -> DI (DS), DI advances
cpz:    lodsb
        test al,al
        jz .r
        mov [di],al
        inc di
        jmp cpz
.r:     ret
; AL 0-99 -> 2 digits at DI
put2d:  xor ah,ah
        mov bl,10
        div bl
        add ax,3030h
        mov [di],ax
        add di,2
        ret

save_window:
        mov byte [wmode],1
        mov byte [wstage],0
        call drw_read_cab
        call lw_first
.l:     call draw_sheet
        call draw_savewin
        call getkey
        cmp byte [wstage],0
        jne .name
        cmp al,1Bh
        je .cancel
        cmp al,0Dh
        je .ent
        call isext
        jne .l
        cmp ah,K_UP
        jne .k1
        mov dl,-1
        call lw_move
        jmp .l
.k1:    cmp ah,K_DN
        jne .k2
        mov dl,1
        call lw_move
        jmp .l
.k2:    cmp ah,K_LT
        jne .k3
        cmp byte [cab_no],0
        je .l
        dec byte [cab_no]
        jmp .cab
.k3:    cmp ah,K_RT
        jne .l
        cmp byte [cab_no],9
        jae .l
        inc byte [cab_no]
.cab:   call drw_read_cab
        mov byte [wsel],CABSEL
        jmp .l
.ent:   cmp byte [wsel],CABSEL
        jne .e1
        mov dl,1
        call lw_move
        jmp .l
.e1:    movzx bx,byte [wsel]
        cmp bx,10
        jae .l
        cmp byte [cab_kind+bx],0
        jne .l
        mov byte [wstage],1
        mov byte [namelen],0
        jmp .l
.name:  cmp al,1Bh
        jne .n1
        mov byte [wstage],0
        jmp .l
.n1:    cmp al,0Dh
        jne .n2
        cmp byte [namelen],0
        je .l
        movzx bx,byte [namelen]
.pad:   cmp bx,12
        jae .done
        mov byte [namebuf+bx],' '
        inc bx
        jmp .pad
.n2:    cmp al,08h
        jne .n3
        cmp byte [namelen],0
        je .l
        dec byte [namelen]
        jmp .l
.n3:    cmp byte [namelen],12
        jae .l
        cmp al,'0'
        jb .l
        cmp al,'9'
        jbe .ch
        cmp al,'A'
        jb .l
        cmp al,'Z'
        jbe .ch
        cmp al,'a'
        jb .l
        cmp al,'z'
        ja .l
.ch:    movzx bx,byte [namelen]
        mov [namebuf+bx],al
        inc byte [namelen]
        jmp .l
.done:  mov al,[cab_no]
        mov ah,10
        mul ah
        add al,[wsel]
        clc
        ret
.cancel: stc
        ret

draw_savewin:
        pusha
        mov dh,3
        mov dl,12
        mov ch,17
        mov cl,56
        mov si,s_swtitle
        call win_box
        mov byte [wx],15
        mov word [wwid],50
        mov dh,5
        call cab_row
        mov dh,7
        call draw_drawers
        cmp byte [wstage],0
        jne .nm
        mov si,s_noempty
        xor bx,bx
.e:     cmp byte [cab_kind+bx],0
        je .ey
        inc bx
        cmp bx,10
        jb .e
        jmp .g
.ey:    mov si,s_choose
.g:     mov dh,18
        mov dl,15
        mov ah,A_GN
        call lbl
        jmp .x
.nm:    mov dh,18
        mov dl,15
        mov si,s_name
        mov ah,A_GN
        call lbl
        movzx cx,byte [namelen]
        mov si,namebuf
        mov ah,A_W
.c:     jcxz .cd
        lodsb
        stosw
        dec cx
        jmp .c
.cd:    mov ax,(A_W<<8)|'_'
        stosw
        mov dh,18
        mov dl,40
        mov si,s_namehint
        mov ah,A_GT
        call lbl
.x:     popa
        ret

; serialize the sheet -> savebuf, [fsize]
row_lastcol:
        push dx
        push si
        mov dx,NCOL-1
.l:     call cellp
        cmp byte [si],0
        jne .f
        dec dx
        jns .l
        mov ax,0FFFFh
        jmp .x
.f:     mov ax,dx
.x:     pop si
        pop dx
        ret

crlf_d: mov word [di],0A0Dh
        add di,2
        ret

ser_sheet:
        pusha
        mov di,savebuf
        mov si,s_ssmark
        call cpz
        call crlf_d
        mov byte [di],'W'
        inc di
        xor bx,bx
.w:     mov byte [di],' '
        inc di
        movzx ax,byte [colw+bx]
        call itoa
        call cpz
        inc bx
        cmp bx,NCOL
        jb .w
        call crlf_d
        mov cx,NROW-1
.lr:    call row_lastcol
        cmp ax,0FFFFh
        jne .gl
        dec cx
        jns .lr
        jmp .end
.gl:    mov [lastr],cx
        xor cx,cx
.rw:    call row_lastcol
        mov [lastc],ax
        cmp ax,0FFFFh
        je .eol
        xor dx,dx
.cl:    call cellp
        movzx bx,byte [si]
        inc si
.cc:    test bx,bx
        jz .ce
        mov al,[si]
        mov [di],al
        inc si
        inc di
        dec bx
        jmp .cc
.ce:    cmp dx,[lastc]
        je .eol
        mov byte [di],'|'
        inc di
        inc dx
        jmp .cl
.eol:   call crlf_d
        inc cx
        cmp cx,[lastr]
        jbe .rw
.end:   mov ax,di
        sub ax,savebuf
        mov [fsize],ax
        popa
        ret

write_sheet:
        call ser_sheet
        mov al,[dsel]
        call hd_dlba
        mov si,savebuf
        mov cx,[fsize]
.l:     push cx
        push si
        mov di,secbuf
        mov cx,512
.c:     mov bl,[si]
        mov [di],bl
        inc si
        inc di
        loop .c
        pop si
        pop cx
        call hd_write
        jc .e
        inc ax
        add si,512
        sub cx,512
        ja .l
        mov di,secbuf
        mov cx,512
.z:     mov byte [di],0
        inc di
        loop .z
        mov si,namebuf
        mov di,secbuf
        mov cx,12
.nm:    mov al,[si]
        mov [di],al
        inc si
        inc di
        loop .nm
        mov byte [secbuf+12],2
        mov ax,[fsize]
        mov [secbuf+13],ax
        mov word [secbuf+15],0
        mov di,secbuf+17
        mov cx,120
.sp:    mov byte [di],' '
        inc di
        loop .sp
        mov di,secbuf+17
        mov si,s_note1
        call cpz
        mov di,secbuf+17+30
        mov si,s_note2
        call cpz
        mov al,[dsel]
        call hd_dlba
        add ax,255
        call hd_write
.e:     ret

; ---------------------------------------------------------------- load from a drawer
load_drawer:
        mov [dsel],al
        call hd_dlba
        add ax,255
        call hd_read
        jc .err
        mov ax,[secbuf+13]
        cmp ax,SAVEMAX
        jbe .s
        mov ax,SAVEMAX
.s:     mov [fsize],ax
        mov si,secbuf
        mov di,curname
        mov cx,12
.n:     mov al,[si]
        mov [di],al
        inc si
        inc di
        loop .n
        mov al,[dsel]
        call hd_dlba
        mov di,savebuf
        mov cx,[fsize]
.l:     call hd_read
        jc .err
        push cx
        mov si,secbuf
        mov cx,512
.c:     mov bl,[si]
        mov [di],bl
        inc si
        inc di
        loop .c
        pop cx
        inc ax
        sub cx,512
        ja .l
        mov bx,[fsize]
        mov byte [savebuf+bx],0
        call clear_sheet
        mov si,savebuf
        call skip_line
        cmp byte [si],'W'
        jne .p
        call parse_widths
.p:     call parse_sample
        mov al,[dsel]
        mov [curdrw],al
        call name_from_cur
        ret
.err:   mov word [msg],m_rderr
        ret

skip_line:
.l:     lodsb
        test al,al
        jz .e
        cmp al,10
        jne .l
        ret
.e:     dec si
        ret

parse_widths:
        inc si
        xor bx,bx
.c:     cmp bx,NCOL
        jae .done
.sp:    cmp byte [si],' '
        jne .num
        inc si
        jmp .sp
.num:   xor ax,ax
.d:     mov dl,[si]
        cmp dl,'0'
        jb .st
        cmp dl,'9'
        ja .st
        imul ax,ax,10
        sub dl,'0'
        xor dh,dh
        add ax,dx
        inc si
        jmp .d
.st:    cmp ax,3
        jae .a
        mov ax,3
.a:     cmp ax,10
        jbe .b
        mov ax,10
.b:     mov [colw+bx],al
        inc bx
        jmp .c
.done:  jmp skip_line

; copy curname (trimmed) -> sheetnamebuf, sheetname
name_from_cur:
        push si
        push di
        push cx
        mov si,curname
        mov di,sheetnamebuf
        mov cx,12
.c:     mov al,[si]
        mov [di],al
        inc si
        inc di
        loop .c
        mov byte [di],0
.t:     cmp di,sheetnamebuf
        je .x
        cmp byte [di-1],' '
        jne .x
        dec di
        mov byte [di],0
        jmp .t
.x:     mov word [sheetname],sheetnamebuf
        pop cx
        pop di
        pop si
        ret

clear_sheet:
        pusha
        mov di,cells
        mov cx,NROW*NCOL*CSZ
.z:     mov byte [di],0
        inc di
        loop .z
        xor bx,bx
.w:     mov byte [colw+bx],6
        inc bx
        cmp bx,NCOL
        jb .w
        mov byte [curdrw],0FFh
        mov word [crow],0
        mov word [ccol],0
        mov word [toprow],0
        mov word [leftcol],0
        mov byte [editing],0
        popa
        ret

new_sheet:
        call clear_sheet
        mov word [sheetname],s_newsheet
        ret

; AX = sample index 0..4
load_sample:
        pusha
        push ax
        call clear_sheet
        pop bx
        imul bx,bx,8
        mov ax,[samples+bx]
        mov [sheetname],ax
        mov si,[smpdata+bx]
        cmp si,1
        jne .parse
        call make_random
        mov si,rndbuf
.parse: call parse_sample
        call autofit
        movzx ax,byte [samples+bx+6]
        mov [ccol],ax
        popa
        ret

parse_sample:
        pusha
        xor cx,cx
        xor dx,dx
.l:     lodsb
        test al,al
        jz .d
        cmp al,'|'
        je .nc
        cmp al,10
        je .nr
        cmp al,13
        je .l
        push si
        call cellp
        movzx bx,byte [si]
        cmp bx,10
        jae .sk
        mov [si+bx+1],al
        inc byte [si]
.sk:    pop si
        jmp .l
.nc:    inc dx
        jmp .l
.nr:    inc cx
        xor dx,dx
        cmp cx,NROW
        jb .l
.d:     popa
        ret

autofit:
        pusha
        xor dx,dx
.c:     mov al,6
        xor cx,cx
.r:     call cellp
        cmp [si],al
        jbe .n
        mov al,[si]
.n:     inc cx
        cmp cx,NROW
        jb .r
        cmp al,10
        jbe .s
        mov al,10
.s:     mov bx,dx
        mov [colw+bx],al
        inc dx
        cmp dx,NCOL
        jb .c
        popa
        ret

make_random:
        pusha
        xor ah,ah
        int 1Ah
        mov [rseed],dx
        mov di,rndbuf
        mov si,s_rndhdr
.h:     lodsb
        test al,al
        jz .hd
        mov [di],al
        inc di
        jmp .h
.hd:    mov bp,20
.row:   call .num
        mov byte [di],'|'
        inc di
        call .num
        mov byte [di],10
        inc di
        dec bp
        jnz .row
        mov byte [di],0
        popa
        ret
.num:   mov ax,[rseed]
        imul ax,ax,25173
        add ax,13849
        mov [rseed],ax
        mov al,ah
        xor ah,ah
        mov bl,60
        div bl
        mov al,ah
        xor ah,ah
        add ax,40
        call itoa
.cp:    lodsb
        test al,al
        jz .cpd
        mov [di],al
        inc di
        jmp .cp
.cpd:   ret

; ================================================================ data
section .data
paltab: db 2,  12,46,18
        db 1,  11,11,12
        db 5,  18,18,19
        db 58, 36,63,42
        db 56, 6,26,10
        db 20, 2,14,5
        db 4,  10,30,14
        db 62, 63,38,6
        db 60, 48,27,5
        db 3,  14,40,20
        db 0FFh
; top-left corner of the sheet: bottom line, Excel-like triangle, right line
cornerg:
        db 0D7h, 000h,000h,000h,000h,000h,000h,000h,000h,000h,000h,000h,000h,000h,000h,0FFh,000h
        db 0DAh, 000h,000h,000h,000h,000h,000h,000h,000h,000h,000h,000h,001h,000h,000h,0FFh,000h
        db 0D9h, 000h,000h,001h,003h,007h,00Fh,01Fh,03Fh,07Fh,0FFh,0FFh,0FFh,000h,000h,0FFh,000h
        db 095h, 080h,098h,098h,098h,098h,098h,098h,098h,098h,098h,098h,098h,018h,018h,0F8h,000h
        db 096h, 0E0h,0E0h,0E0h,0E0h,0E0h,0E0h,0E0h,0E0h,0E0h,0E0h,0E0h,0E0h,0E0h,0E0h,0E0h,0E0h
glyphs:
        db 0,18h,18h,18h,18h,18h,18h,18h,18h,18h,18h,18h,18h,18h,18h,0
        db 0,0,0,0,0,0,18h,3Ch,3Ch,18h,0,0,0,0,0,0
        db 0,0,0,0,0,3Ch,7Eh,7Eh,7Eh,7Eh,3Ch,0,0,0,0,0
        db 0,0,0,0,3Ch,7Eh,0FFh,0FFh,0FFh,0FFh,7Eh,3Ch,0,0,0,0
bigchars: db "0123456789.-=<*p",0
bigfont:
        db 7,5,5,5,7
        db 2,6,2,2,7
        db 7,1,7,4,7
        db 7,1,7,1,7
        db 5,5,7,1,1
        db 7,4,7,1,7
        db 7,4,7,5,7
        db 7,1,1,1,1
        db 7,5,7,5,7
        db 7,5,7,1,7
        db 0,0,0,0,2
        db 0,0,7,0,0
        db 0,7,0,7,0
        db 1,2,4,2,1
        db 0,5,2,5,0
        db 0,7,5,7,4
        db 0,0,0,0,0
patt:   db 0DBh,0B2h,0B1h,0B0h
chi_ch: db 0DBh,0DBh,0B1h,0B1h
chi_at: db A_O1,A_O2,A_O1,A_O2

w4      dw 4
w10     dw 10
w11     dw 11
w17     dw 17
w43     dw 43
w512    dw 512
c_one   dq 1.0
c_half  dq 0.5
c_1p5   dq 1.5
c_eps   dq 0.000001
c_tiny  dq 1.0e-12
c_pi2   dq 1.5707963267948966
c_p05   dq 0.05
c_p001  dq 0.001
c_erfp  dq 0.3275911
c_ea1   dq 0.254829592
c_ea2   dq -0.284496736
c_ea3   dq 1.421413741
c_ea4   dq -1.453152027
c_ea5   dq 1.061405429
c_s2pi  dq 0.7978845608028654
c_rs2   dq 0.7071067811865476

s_title     db "StatSheet",0
s_ver       db " ver.1",0
s_newsheet  db "New sheet",0
s_empty     db "Empty column",0
s_count     db "Count",0
s_mean_l    db "Mean",0
s_median    db "Median",0
s_sd_l      db "SD",0
s_min_l     db "Min",0
s_max_l     db "Max",0
s_q1_l      db "Q1",0
s_q3_l      db "Q3",0
s_out_l     db "Out",0
s_sum_l     db "Sum",0
s_n_l       db "n",0
s_row       db "Row",0
s_titlerow  db "Title row",0
s_nonum     db "No numbers",0
s_others    db "others",0
s_kinds     db "Kinds",0
s_of4       db " / 4",0
s_hint      db `Type: enter   Bksp: edit   Enter: OK   Del: clear   Ctrl+\x1B\x1A: width`,0
s_hint_ed   db "Enter: OK   Esc: cancel   Bksp: delete",0
s_selhint   db `\x1B\x1A change  Enter OK  Esc cancel`,0
m_quit      db "Quit StatSheet? (Y/N)",0
m_save      db "Save works in the TKx86 version.",0
m_na12      db "Needs 2 number columns.",0
m_na3       db "Chi-Sq: needs 2 text columns, 2-4 kinds each.",0
s_kf1       db "F1",0
s_kf2       db "F2",0
s_kf3       db "F3",0
s_kf5       db "F5",0
s_kf9       db "F9",0
s_kf10      db "F10",0
s_kesc      db "Esc",0
s_scatter   db "Scatter",0
s_correl    db "Correl",0
s_ttl       db "Title",0
s_kctl      db `^\x1B\x1A`,0
s_width     db "Width",0
s_shint     db `   \x1B\x1A  Enter`,0
s_req       db "r   = ",0
s_r2eq      db "R2  = ",0
s_neq2      db "n   = ",0
s_regeq     db "Regression equation",0
s_eqsp      db " =",0
s_mul       db " * ",0
s_plus      db " + ",0
s_minus     db " - ",0
s_total     db "Total",0
s_expnote   db "( ) = expected",0
s_chieq     db "Chi-square = ",0
s_ttest     db "T-Test",0
s_chisq     db "Chi-Sq",0
s_r1data    db "Row1:Data",0
s_r1title   db "Row1:Title",0
s_save      db "Save",0
s_load      db "Load",0
s_quit      db "Quit",0
s_set       db "Set ",0
s_colon     db ": ",0
s_l_x       db "X axis",0
s_l_y       db "Y axis",0
s_l_1       db "1st column",0
s_l_2       db "2nd column",0
s_l_g       db "groups",0
s_l_s       db "split",0
atnames     dw s_correl,s_ttest,s_chisq
sl1names    dw s_l_x,s_l_1,s_l_g
sl2names    dw s_l_y,s_l_2,s_l_s
atmsgs      dw m_na12,m_na12,m_na3
s_rt1       db "CORRELATION",0
s_rt2       db "T-TEST",0
s_rt3       db "CHI-SQUARE",0
s_tg1       db "  Draw the line, guess the next",0
s_tg2       db "  Real gap or just luck?",0
s_tg3       db "  Do the groups differ?",0
rtitles     dw s_rt1,s_rt2,s_rt3
rtags       dw s_tg1,s_tg2,s_tg3
s_rk1       db "Tab: Swap X,Y axis   Esc: Back",0
s_rk2       db "Tab: Swap columns   Esc: Back",0
s_rk3       db "Tab: Swap groups   Esc: Back",0
rkeys       dw s_rk1,s_rk2,s_rk3
s_arrow     db ` \x1A `,0
s_vs        db " vs ",0
s_x         db " x ",0
s_real      db "> Looks real",0
s_luck      db "> Could be luck",0
s_lt        db " < ",0
s_ltc       db "<",0
s_eq        db " = ",0
s_eqc       db "=",0
s_0001      db "0.001",0
s_dash      db "---",0
s_r         db "r",0
s_r2        db "R2 = ",0
s_yeq       db "y = ",0
s_xplus     db "x + ",0
s_xminus    db "x - ",0
s_neq       db "n = ",0
s_neqs      db "n=",0
s_fewpairs  db "Not enough pairs (need 3 or more)",0
s_paired    db "PAIRED",0
s_unpaired  db "UNPAIRED",0
s_same      db "same people",0
s_diff      db "different people",0
s_teq       db "t = ",0
s_dfeq      db "   df = ",0
s_dfeq2     db "df = ",0
s_nN        db "   n = ",0
s_needsame  db "needs the same rows",0
s_chiname   db "Chi-square",0
s_lwtitle   db " Load ",0
s_swtitle   db " Save ",0
s_smpdata   db "Sample data",0
s_cabinet   db "Cabinet ",0
s_cabarr    db `  \x1B\x1A`,0
s_nohdd2    db "No TKx86 disk",0
s_ssdata    db "StatSheet",0
s_kletters  db "PTIB"
s_choose    db "Choose an empty drawer",0
s_noempty   db "No empty drawer here",0
s_name      db "Name: ",0
s_namehint  db "(A-Z, 0-9)",0
s_ssmark    db "STATSHEET1",0
s_note1     db "StatSheet Data",0
s_note2     db "Run StatSheet, F10 Load",0
s_ov1       db "Overwrite drawer ",0
s_ov2       db " (",0
s_ov3       db ")? (Y/N)",0
s_sv1       db "Saved to Drawer ",0
m_nohdd     db "No TKx86 disk.",0
m_wrerr     db "Could not write the drawer.",0
m_rderr     db "Could not read the drawer.",0
s_column    db "Column ",0
s_width2    db "Width: ",0
s_kctl2     db `Ctrl+\x1B\x1A`,0
s_lwdrw     db "Drawers: in the TKx86 version",0
s_lwhint    db `\x18\x19 select   Enter load   Esc cancel`,0
s_rndhdr    db "Team A|Team B",10,0

sn1 db "Class Scores",0
sd1 db "A vs B",0
sk1 db "Correl T-Test",0
sn2 db "Anscombe",0
sd2 db "Same numbers, but...",0
sk2 db "Correl",0
sn3 db "Sleep Drugs",0
sd3 db "Which works better?",0
sk3 db "T-Test",0
sn4 db "Titanic",0
sd4 db "Who survived?",0
sk4 db "Chi-Sq",0
sn5 db "Random",0
sd5 db "New numbers each time",0
sk5 db "T-Test",0
; name, desc, tests, start col, pad
samples:
        dw sn1,sd1,sk1
        db 1,0
        dw sn2,sd2,sk2
        db 0,0
        dw sn3,sd3,sk3
        db 1,0
        dw sn4,sd4,sk4
        db 0,0
        dw sn5,sd5,sk5
        db 0,0
smpdata:
        dw smp_class,0,0,0
        dw smp_ansc,0,0,0
        dw smp_sleep,0,0,0
        dw smp_titanic,0,0,0
        dw 1,0,0,0

smp_class:
        db "Name|ClassA|ClassB|Mid|Final|Hours|Score",10
        db "Aoi|72|68|62|68|1|48",10
        db "Ben|65|74|71|74|2|55",10
        db "Chika|80|61|55|63|3|56",10
        db "Dan|58|79|80|82|3|61",10
        db "Emi|91|70|68|75|4|58",10
        db "Fumi|69|85|74|73|4|66",10
        db "Gen|74|72|59|66|4|63",10
        db "Hana|62|66|85|90|5|70",10
        db "Ito|77|90|66|70|5|66",10
        db "Jun|70|77|73|79|6|72",10
        db "Ken|66|81|||7|79",10
        db "Rin|12|75|||8|85",10
        db 0
smp_ansc:
        db "x|y1|y2|y3|x4|y4",10
        db "10|8.04|9.14|7.46|8|6.58",10
        db "8|6.95|8.14|6.77|8|5.76",10
        db "13|7.58|8.74|12.74|8|7.71",10
        db "9|8.81|8.77|7.11|8|8.84",10
        db "11|8.33|9.26|7.81|8|8.47",10
        db "14|9.96|8.10|8.84|8|7.04",10
        db "6|7.24|6.13|6.08|8|5.25",10
        db "4|4.26|3.10|5.39|19|12.50",10
        db "12|10.84|9.13|8.15|8|5.56",10
        db "7|4.82|7.26|6.42|8|7.91",10
        db "5|5.68|4.74|5.73|8|6.89",10
        db 0
smp_sleep:
        db "Patient|Drug1|Drug2",10
        db "1|0.7|1.9",10
        db "2|-1.6|0.8",10
        db "3|-0.2|1.1",10
        db "4|-1.2|0.1",10
        db "5|-0.1|-0.1",10
        db "6|3.4|4.4",10
        db "7|3.7|5.5",10
        db "8|0.8|1.6",10
        db "9|0.0|4.6",10
        db "10|2.0|3.4",10
        db 0
%include "titanic.inc"
%include "led.inc"

section .text
%include "hdd.inc"
section .data

; ================================================================ bss
section .bss
bss_start:
cells       resb NROW*NCOL*CSZ
colw        resb NCOL
visx        resb NCOL
coltype     resb NCOL
colkinds    resb NCOL
crow        resw 1
ccol        resw 1
toprow      resw 1
leftcol     resw 1
editing     resb 1
elen        resb 1
ebuf        resb 12
quitask     resb 1
msg         resw 1
sheetname   resw 1
hdr_auto    resb 1
hdr_manual  resb 1
hashdr      resb 1
anynum      resb 1
anytxt      resb 1
f5avail     resb 1
kfirst      resb 1
dstart      resw 1
cnum        resw 1
ctxt        resw 1
nnumc       resw 1
nchic       resw 1
kn          resw 1
kbuf        resb 99*4
kA          resb 99*4
kB          resb 99*4
ok12        resb 1
ok3         resb 1
selmode     resb 1
sel1        resb 1
sel2        resb 1
atype       resb 1
anim        resb 1
tk          resw 1
lm_sel      resb 1
lw_a        resb 1
rseed       resw 1
rndbuf      resb 400
tmpw        resw 1
tmpd        resd 1
tmpq        resq 1
tmpq2       resq 1
fdec        resb 1
itp         resw 1
numbuf      resb 24
dgtbuf      resb 16
pbuf        resb 24
mp_c        resb 1
mp_sig      resb 1
cw_old      resw 1
cw_new      resw 1
p2z         resq 1
p2i         resq 1
dc_pos      resw 1
dc_w        resw 1
dc_attr     resb 1
dc_sel      resb 1
pc_a2       resb 1
eq_len      resw 1
cr_a        resb 1
cr_a2       resb 1
cr_a3       resb 1
eqb         resb 16
eqa         resb 16
rl_attr     resb 1
bp_attr     resb 1
bg_t        resb 1
bg_b        resb 1
bg_m        resb 1
vpart       resb 1
vpx         resb 1
shadex      resb 1
hattr       resb 1
kx          resb 1
lw          resb 1
tb_at       resb 1
ch_tx       resw 1
ch_last     resw 1
ch_a        resb 1
cx0         resb 1
ch_tw       resw 1
ch_bw       resw 1
ch_hr       resw 1
nohdd       resb 1
cab_no      resb 1
ci          resb 1
drwi        resb 1
cab_kind    resb 10
cab_ss      resb 10
cab_name    resb 120
wsel        resb 1
wmode       resb 1
wstage      resb 1
wx          resb 1
wwid        resw 1
dd_row      resb 1
dd_a        resb 1
dd_num      resw 1
wb_t        resb 1
wb_l        resb 1
wb_h        resb 1
wb_w        resb 1
dsel        resb 1
curdrw      resb 1
curname     resb 12
sheetnamebuf resb 14
namebuf     resb 12
namelen     resb 1
fsize       resw 1
lastr       resw 1
lastc       resw 1
msgbuf      resb 80
savebuf     resb SAVEMAX+512
ts_n        resw 1
ts_sd       resw 1
ch_i        resw 1
ch_j        resw 1
ch_k        resw 1
pn          resw 1
vals1       resq 99
vals2       resq 99
vals3       resq 99
rows1       resw 99
rows2       resw 99
sortbuf     resq 99
skey        resq 1
st_src      resw 1
s_n         resw 1
s_mean      resq 1
s_sd        resq 1
s_min       resq 1
s_max       resq 1
s_q1        resq 1
s_med       resq 1
s_q3        resq 1
s_lf        resq 1
s_hf        resq 1
s_lo        resq 1
s_hi        resq 1
s_nout      resw 1
s_outi      resw 1
s_outd      resq 1
mapA        resb 22
mapX        resb 22
mapY        resb 22
mapM        resb 22
hb          resw 12
hb2         resw 12
maxc        resw 1
c_lo        resw 1
c_hi        resw 1
c_q1        resw 1
c_q3        resw 1
c_md        resw 1
nb_max      resq 1
ktot        resw 1
koth        resw 1
kb_c        resw 1
rs_n        resw 1
rs_sum      resq 1
rs_min      resq 1
rs_max      resq 1
tp_t        resq 1
tp_d        resq 1
tp_e        resq 1
tp_ae       resq 1
tp_ah       resq 1
ig_pw       resq 1
ig_h        resq 1
ig_s        resq 1
ef_u        resq 1
ef_t        resq 1
ef_y        resq 1
cq_x        resq 1
cq_k        resw 1
cq_t        resq 1
cq_s        resq 1
cq_z        resq 1
sc_n        resw 1
sc_ok       resb 1
sc_mx       resq 1
sc_my       resq 1
sc_x0       resq 1
sc_x1       resq 1
sc_y0       resq 1
sc_y1       resq 1
sc_sxx      resq 1
sc_syy      resq 1
sc_sxy      resq 1
sc_a        resq 1
sc_b        resq 1
sc_r        resq 1
sc_p        resq 1
lnmax       resw 1
grid        resb 44*18
t_n1        resw 1
t_n2        resw 1
t_m1        resq 1
t_m2        resq 1
t_sd1       resq 1
t_sd2       resq 1
t_lo        resq 1
t_hi        resq 1
t_va        resq 1
t_vb        resq 1
t_t1        resq 1
t_t2        resq 1
t_df1       resw 1
t_df2       resq 1
t_p1        resq 1
t_p2        resq 1
t_uok       resb 1
t_pok       resb 1
tb_dir      resb 1
tb_ch       resb 1
tb_h        resw 1
c_na        resw 1
c_nb        resw 1
c_N         resw 1
c_df        resw 1
c_x2        resq 1
c_p         resq 1
obs         resw 16
expv        resq 16
rtot        resw 4
ctot        resw 4
ch_row      resb 1
ch_rt       resw 1
ch_lim      resw 1
ch_cum      resw 1
ch_prev     resw 1
bss_end:
