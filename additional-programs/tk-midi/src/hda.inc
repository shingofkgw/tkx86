; hda.inc - HD Audio (from Sound On): init, apply, sdrun, sdstop
; ---------- 386 or later ? ----------
cpu386: pushf
        pop ax
        and ax,0FFFh
        push ax
        popf
        pushf
        pop ax
        and ax,0F000h
        cmp ax,0F000h
        je .no
        mov ax,7000h
        push ax
        popf
        pushf
        pop ax
        and ax,7000h
        jz .no
        smsw ax                 ; already in protected / V86 mode: no
        test al,1
        jnz .no
        clc
        ret
.no:    stc
        ret

; ---------- find controllers and codecs ----------
init:   xor eax,eax
        mov ax,cs
        shl eax,4
        add eax,gdt
        mov [gdtr+2],eax
        mov byte [ncodec],0
%ifdef SIM
        mov dword [bar],0
        mov dword [pciid],437B1002h
        jmp probe
%endif
        call a20
        xor ebx,ebx             ; EBX = bus/dev/fn << 8
.dev:   mov edi,ebx
        call pcird
        cmp ax,0FFFFh
        je .nofn
        or ax,ax
        jz .nofn
        mov [pciid],eax
        lea edi,[ebx+8]
        call pcird
        shr eax,16
        cmp ax,0403h
        jne .hdr
        push ebx
        call ctrl
        pop ebx
.hdr:   test bh,7               ; function 0: more functions ?
        jnz .next
        lea edi,[ebx+0Ch]
        call pcird
        test eax,800000h
        jnz .next
.nofn:  test bh,7
        jnz .next
        add ebx,700h
.next:  add ebx,100h
        cmp ebx,1000000h
        jb .dev
        ret
pcird:  mov eax,edi             ; EDI = address -> EAX
        or eax,80000000h
        and al,0FCh
        mov dx,0CF8h
        out dx,eax
        mov dx,0CFCh
        in eax,dx
        ret
pciwr:  push eax                ; EDI, EAX
        mov eax,edi
        or eax,80000000h
        and al,0FCh
        mov dx,0CF8h
        out dx,eax
        pop eax
        mov dx,0CFCh
        out dx,eax
        ret

ctrl:   lea edi,[ebx+10h]       ; EBX = the controller
        call pcird
        test al,1
        jnz .r
        mov ecx,eax
        and al,6
        cmp al,4
        jne .lo
        lea edi,[ebx+14h]       ; 64-bit BAR above 4 GB: cannot reach
        call pcird
        or eax,eax
        jnz .r
.lo:    and ecx,0FFFFFFF0h
        jz .r
        mov [bar],ecx
        lea edi,[ebx+4]         ; power: D0 first (capability 01)
        call pcird
        test eax,100000h
        jz .cmd
        lea edi,[ebx+34h]
        call pcird
        mov cx,16
.cap:   and eax,0FCh
        jz .cmd
        lea edi,[ebx+eax]
        call pcird
        cmp al,1
        je .pm
        shr eax,8
        loop .cap
        jmp short .cmd
.pm:    add edi,4
        call pcird
        test al,3
        jz .cmd
        and eax,00007FFCh       ; D0, do not clear PME status
        call pciwr
        mov cx,20000
        call usleep
        lea edi,[ebx+10h]       ; the BAR may be lost by D3 -> D0
        mov eax,[bar]
        call pciwr
.cmd:   lea edi,[ebx+4]
        call pcird
        and eax,0FFFFh
        or al,6                 ; memory + bus master
        call pciwr
        mov edi,8               ; GCTL.CRST
        call rd32
        inc eax
        jz .r                   ; FFFFFFFF: nothing there
        dec eax
        test al,1
        jz .reset
        mov edi,0Eh
        call rd16
        and ax,7FFFh
        jnz .up
.reset: mov edi,8
        xor eax,eax
        call wr32
        mov cx,1000
        call usleep
        mov edi,8
        mov eax,1
        call wr32
        mov cx,1000
.wr:    mov edi,8
        call rd32
        test al,1
        jnz .rst
        push cx
        mov cx,100
        call usleep
        pop cx
        loop .wr
        ret
.rst:   mov cx,5000
        call usleep
        mov edi,0Eh
        call rd16
        and ax,7FFFh
.up:    mov [smask],ax
        mov edi,20h             ; no interrupts from here
        xor eax,eax
        call wr32
        mov byte [mode],0
        jmp probe
.r:     ret

; ---------- codecs of this controller ----------
probe:  mov byte [cad],0
.c:     
%ifdef SIM
        cmp byte [cad],0
        jne .nx
%else
        mov cl,[cad]
        mov ax,1
        shl ax,cl
        test [smask],ax
        jz .nx
%endif
        xor bl,bl
        mov eax,0F0000h         ; vendor id
        call cmd
        jnc .ok
        cmp byte [mode],0       ; no immediate commands: use the rings
        jne .nx
        mov byte [mode],1
        call rings
        xor bl,bl
        mov eax,0F0000h
        call cmd
        jc .nx
.ok:    mov [vend],eax
        xor bl,bl
        mov eax,0F0004h
        call cmd
        jc .nx
        movzx cx,al             ; function groups
        shr eax,16
        mov bl,al
        jcxz .nx
.fg:    push cx
        push bx
        mov eax,0F0005h
        call cmd
        pop bx
        pop cx
        cmp al,1                ; audio ?
        je .afg
        inc bl
        loop .fg
        jmp .nx
.afg:   call addc
.nx:    inc byte [cad]
        cmp byte [cad],15
        jb .c
        ret

addc:   movzx si,byte [ncodec]  ; BL = AFG node
        cmp si,MAXC
        jae .r
        mov [afg],bl
        mov [c_afg+si],bl
        mov [c_beep+si],bl
        mov al,[cad]
        mov [c_cad+si],al
        mov al,[mode]
        mov [c_mode+si],al
        shl si,2
        mov eax,[bar]
        mov [c_bar+si],eax
        mov eax,[vend]
        mov [c_vend+si],eax
        mov eax,[pciid]
        mov [c_pci+si],eax
        shr si,2
        call .state             ; what it was before we change anything
        mov byte [c_gpio+si],1
        cmp word [vend+2],10ECh ; Realtek: the BIOS tells in pin 1D (SKU) how the amplifier is switched
        jne .done
        mov bl,1Dh
        mov eax,0F1C00h
        call cmd
        mov edx,eax
        shr eax,30
        cmp al,1
        jne .done
        test dl,1
        jz .done
        mov ax,dx               ; check sum: bits 1-15
        shr ax,1
        xor cx,cx
.cs:    shr ax,1
        adc cl,0
        or ax,ax
        jnz .cs
        mov eax,edx
        shr eax,16
        and al,15
        cmp al,cl
        jne .done
        mov al,dl
        shr al,3
        and al,7
        mov byte [c_sku+si],al
        cmp al,3
        jne .n3
        mov byte [c_gpio+si],2
.n3:    cmp al,7
        jne .done
        mov byte [c_gpio+si],3
.done:  inc byte [ncodec]
.r:     ret
.state: mov bl,[afg]
        mov eax,0F1500h
        call cmd
        mov [c_gs+si],al        ; GPIO data / enable / direction / power
        mov bl,[afg]
        mov eax,0F1600h
        call cmd
        mov [c_ge+si],al
        mov bl,[afg]
        mov eax,0F1700h
        call cmd
        mov [c_gd+si],al
        mov bl,[afg]
        mov eax,0F0500h
        call cmd
        mov [c_pw+si],al
        call isrt
        jne .q
        call getc7
        add si,si
        mov [c_c7+si],ax
        shr si,1
.q:     ret
isrt:   push si                 ; ZF = Realtek ALC880/882/883/885/889 family (coefficient 7 = EAPD)
        shl si,2
        mov eax,[c_vend+si]
        pop si
        push di
        mov di,rtl
.l:     cmp eax,[di]
        je .y
        add di,4
        cmp di,rtl_e
        jb .l
.y:     pop di
        ret
rtl     dd 10EC0880h,10EC0882h,10EC0883h,10EC0885h,10EC0889h
rtl_e   dd 0
getc7:  mov bl,20h
        mov eax,50007h
        call cmd
        mov bl,20h
        mov eax,0C0000h
        jmp cmd

each:   xor si,si               ; call [fn] for every codec (SI = index)
.l:     movzx ax,byte [ncodec]
        cmp si,ax
        jae .r
        mov al,[c_cad+si]
        mov [cad],al
        mov al,[c_afg+si]
        mov [afg],al
        mov al,[c_mode+si]
        mov [mode],al
        shl si,2
        mov eax,[c_bar+si]
        mov [bar],eax
        shr si,2
        cmp byte [mode],0
        je .c
%ifndef SIM
        call rings
%endif
.c:     push si
        call [fn]
        pop si
        inc si
        jmp .l
.r:     ret

; ---------- put every codec into the state of [step] (2-6) ----------
apply:  mov word [fn],ap1
        jmp each
ap1:    mov bl,[afg]
        mov eax,70500h          ; power D0
        call cmd
        mov cx,20000
        call usleep
        mov bl,[afg]
        mov eax,0F0012h
        call cmd
        mov [afgout],eax
        mov bl,[afg]
        mov eax,0F000Dh
        call cmd
        mov [afgin],eax
        movzx bx,byte [step]
        mov al,[g_tab+bx-1]
        push ax
        mov bl,[afg]
        mov eax,71603h
        call cmd
        mov bl,[afg]
        mov eax,71703h
        call cmd
        pop ax
        movzx eax,al
        or eax,71500h
        mov bl,[afg]
        call cmd
        call isrt
        jne .w
        movzx bx,byte [step]
        add bx,bx
        mov dx,[c_tab+bx-2]
.c:     push dx
        mov bl,20h
        mov eax,50007h
        call cmd
        pop dx
        movzx eax,dx
        or eax,40000h
        mov bl,20h
        call cmd
.w:     mov bl,[afg]            ; all widgets
        mov eax,0F0004h
        call cmd
        mov [wcnt],al
        shr eax,16
        mov [nid],al
.l:     cmp byte [wcnt],0
        je .r
        push si
        call widget
        pop si
        inc byte [nid]
        dec byte [wcnt]
        jmp .l
.r:     ret

widget: mov bl,[nid]
        mov eax,0F0009h
        call cmd
        jc .r
        mov [wcap],eax
        test ah,2               ; digital
        jnz .r
        test ah,4               ; power control
        jz .np
        push eax
        mov eax,70500h
        mov bl,[nid]
        call cmd
        pop eax
.np:    shr eax,20
        and al,15
        jz dac                  ; 0 DAC
        cmp al,2
        je .mix                 ; 2 mixer
        cmp al,3
        je .mix                 ; 3 selector
        cmp al,4
        je pin
        cmp al,7                ; 7 beep generator
        jne .r
        mov al,[nid]
        mov [c_beep+si],al
        jmp ampout
.r:     ret
.mix:   call ampout
        jmp ampin

dac:    mov bl,[nid]
        mov eax,20011h          ; 48 kHz 16-bit stereo
        call cmd
        mov bl,[nid]
        mov eax,70610h          ; stream 1, channel 0
        call cmd
ampout: test byte [wcap],4
        jz .r
        mov ecx,[afgout]
        test byte [wcap],8
        jz .u
        mov bl,[nid]
        mov eax,0F0012h
        call cmd
        mov ecx,eax
.u:     and ecx,7Fh             ; 0 dB
        mov eax,3B000h
        or al,cl
        mov bl,[nid]
        jmp cmd
.r:     ret

ampin:  test byte [wcap],2
        jz .r
        mov ecx,[afgin]
        test byte [wcap],8
        jz .u
        mov bl,[nid]
        mov eax,0F000Dh
        call cmd
        mov ecx,eax
.u:     and cl,7Fh
        mov [ingain],cl
        call conns
        xor di,di
.l:     cmp di,[nconn]
        jae .r
        mov bl,[conn+di]
        call srcok
        jc .n
        mov eax,37000h
        mov cx,di
        or ah,cl
        or al,[ingain]
        mov bl,[nid]
        call cmd
.n:     inc di
        cmp di,16
        jb .l
.r:     ret
; source BL may go to the speaker ? (CF = no: microphones, line in, outputs)
srcok:  push bx
        mov eax,0F0009h
        call cmd
        pop bx
        jc .no
        test ah,2
        jnz .no
        shr eax,20
        and al,15
        cmp al,4
        jne .yes
        mov eax,0F000Ch
        call cmd
        and al,30h
        cmp al,20h              ; input only = PC beep (and CD)
        jne .no
.yes:   clc
        ret
.no:    stc
        ret
conns:  mov word [nconn],0
        mov bl,[nid]
        mov eax,0F000Eh
        call cmd
        jc .r
        mov [clen],al
        and al,7Fh
        mov [cleft],al
        xor di,di               ; entry index
.q:     cmp byte [cleft],0
        je .r
        push di
        mov bl,[nid]
        mov eax,0F0200h
        mov cx,di
        mov al,cl
        call cmd
        pop di
        mov cx,4
        test byte [clen],80h
        jz .e
        mov cx,2
.e:     push eax
        mov dl,al
        and dl,7Fh
        mov dh,al
        test byte [clen],80h
        jz .s
        mov dl,al               ; long form: 15 bits + range
        mov dh,ah
.s:     mov bx,[nconn]
        cmp bx,32
        jae .e2
        test dh,80h             ; range: previous+1 .. this
        jz .one
        or bx,bx
        jz .one
        mov al,[conn+bx-1]
.rg:    cmp al,dl
        jae .e2
        inc al
        mov [conn+bx],al
        inc bx
        mov [nconn],bx
        cmp bx,32
        jb .rg
        jmp short .e2
.one:   mov [conn+bx],dl
        inc word [nconn]
.e2:    pop eax
        test byte [clen],80h
        jz .s8
        shr eax,8
.s8:    shr eax,8
        inc di
        dec byte [cleft]
        jz .r
        loop .e
        jmp .q
.r:     ret

g_tab   db 1,0,1,0,1,0,3,2
c_tab   dw 3070h,3070h,3050h,3050h,3030h,3030h,3070h,3070h
pin:    mov bl,[nid]
        mov eax,0F000Ch
        call cmd
        mov [pcap],eax
        test al,10h
        jnz .o
        test al,20h
        jz .r
        mov bl,[nid]            ; input only: PC beep in
        mov eax,70720h
        jmp cmd
.o:     mov bl,[nid]
        mov eax,0F1C00h
        call cmd
        mov edx,eax
        shr edx,30
        cmp dl,1                ; not connected (so says the BIOS)
        je .na
        shr eax,20
        and al,15
        cmp al,2                ; 0 line out, 1 speaker, 2 headphones
        ja .r                   ; microphone etc.: hands off
        jmp short .on
.na:    cmp byte [step],0
        jae .on
        mov bl,[nid]
        mov eax,70700h
        jmp cmd
.on:    mov eax,70740h          ; OUT
        test byte [pcap],8
        jz .h
        mov al,0C0h             ; OUT + HP
.h:     mov bl,[nid]
        call cmd
        call ampout
        test byte [pcap+2],1    ; EAPD
        jz .r
        mov bl,[nid]
        mov eax,70C02h
        jmp cmd
.r:     ret

; ---------- one command: BL = node, EAX = 20-bit verb -> EAX, CF = no answer ----------
cmd:    push ebx
        push ecx
        push edx
        push edi
        and eax,0FFFFFh
        movzx ebx,bl
        shl ebx,20
        or eax,ebx
        movzx ebx,byte [cad]
        shl ebx,28
        or eax,ebx
%ifdef SIM
        call simcmd
        clc
%else
        cmp byte [mode],0
        jne .ring
        call icmd
        jmp short .x
.ring:  call rcmd
%endif
.x:     pop edi
        pop edx
        pop ecx
        pop ebx
        ret
icmd:   mov edx,eax
%ifdef FORCERING
        stc
        ret
%endif
        mov cx,2000
.b:     mov edi,68h
        call rd16
        test al,1
        jz .f
        call us5
        loop .b
        stc
        ret
.f:     mov edi,68h
        mov ax,2
        call wr16
        mov edi,60h
        mov eax,edx
        call wr32
        mov edi,68h
        mov ax,1
        call wr16
        mov cx,2000
.w:     mov edi,68h
        call rd16
        and al,3
        cmp al,2
        je .g
        call us5
        loop .w
        stc
        ret
.g:     mov edi,64h
        call rd32
        clc
        ret
rcmd:   mov edx,eax
        push es
        mov ax,DMASEG
        mov es,ax
        movzx bx,byte [rwp]
        inc bl
        mov [rwp],bl
        shl bx,2
        mov [es:bx],edx
        wbinvd
        mov edi,48h
        movzx ax,byte [rwp]
        call wr16
        mov cx,2000
.w:     mov edi,58h
        call rd16
        cmp al,[rwp]
        je .g
        call us5
        loop .w
        pop es
        stc
        ret
.g:     wbinvd
        movzx bx,byte [rwp]
        shl bx,3
        mov edx,[es:bx+800h]
        mov edi,5Dh
        mov al,5
        call wr8
        mov eax,edx
        pop es
        clc
        ret
rings:  push eax
        push cx
        push edi
        mov edi,4Ch
        xor al,al
        call wr8
        mov edi,5Ch
        call wr8
        mov cx,1000
        call usleep
        mov edi,40h
        mov eax,DMASEG*16
        call wr32
        mov edi,44h
        xor eax,eax
        call wr32
        mov edi,50h
        mov eax,DMASEG*16+800h
        call wr32
        mov edi,54h
        xor eax,eax
        call wr32
        mov al,2
        mov edi,4Eh
        call wr8
        mov edi,5Eh
        call wr8
        mov edi,48h
        xor ax,ax
        call wr16
        mov edi,4Ah
        mov ax,8000h
        call wr16
        mov cx,1000
        call usleep
        mov edi,4Ah
        xor ax,ax
        call wr16
        mov cx,1000
        call usleep
        mov edi,58h
        mov ax,8000h
        call wr16
        mov edi,5Ah
        mov ax,1
        call wr16
        mov byte [rwp],0
        mov al,2
        mov edi,4Ch
        call wr8
        mov al,3                ; + response flag (INTCTL is 0: no real interrupt)
        mov edi,5Ch
        call wr8
        pop edi
        pop cx
        pop eax
        ret

; ---------- memory above 1 MB: [bar]+EDI through FS (4 GB limit, set again each time) ----------
%macro MM 1
        pushf
        cli
        call unreal
        push edi
        add edi,[bar]
        a32 %1
        pop edi
        popf
        ret
%endmacro
rd32:   MM {mov eax,[fs:edi]}
rd16:   MM {mov ax,[fs:edi]}
wr32:   MM {mov [fs:edi],eax}
wr16:   MM {mov [fs:edi],ax}
wr8:    MM {mov [fs:edi],al}
unreal: push eax
        push bx
        lgdt [gdtr]
        mov eax,cr0
        or al,1
        mov cr0,eax
        jmp short $+2
        mov bx,8
        mov fs,bx
        and al,0FEh
        mov cr0,eax
        jmp short $+2
        xor bx,bx
        mov fs,bx
        pop bx
        pop eax
        ret
        align 8
gdt     dq 0
        dw 0FFFFh,0
        db 0,92h,0CFh,0
gdtr    dw 15
        dd 0
us5:    push ax
        in al,80h
        in al,80h
        in al,80h
        in al,80h
        in al,80h
        pop ax
        ret
usleep: push ax                 ; CX microseconds (about)
.l:     in al,80h
        loop .l
        pop ax
        ret
a20:    call a20t
        jnz .r
        mov ax,2401h
        int 15h
        call a20t
        jnz .r
        in al,92h
        or al,2
        and al,0FEh
        out 92h,al
        mov cx,5000
        call usleep
.r:     ret
a20t:   push ds                 ; ZF = A20 is off
        push es
        pushf
        pop dx
        cli
        xor ax,ax
        mov ds,ax
        dec ax
        mov es,ax
        mov ax,[500h]
        mov bx,ax
        not ax
        mov [es:510h],ax
        wbinvd
        cmp [500h],ax
        mov ax,bx
        lahf
        jne .on
        mov [500h],bx
        jmp short .x
.on:    not bx                  ; (what was at 100500h is a scratch place)
        not bx
.x:     push dx
        popf
        sahf
        pop es
        pop ds
        ret

sdbase: xor edi,edi             ; EDI = the first output stream
        call rd16
        shr ax,8
        and eax,15
        shl eax,5
        lea edi,[eax+80h]
        ret
sdstop: 
%ifdef SIM
        ret
%endif
        call sdbase
        mov al,0
        call wr8
        mov cx,2000
        jmp usleep
sdrun:
%ifdef SIM
        ret
%endif
        call sdstop
        call sdbase
        mov al,1                ; stream reset
        call wr8
        mov cx,2000
        call usleep
        mov al,0
        call wr8
        mov cx,2000
        call usleep
        push edi
        add edi,8
        mov eax,65536
        call wr32
        add edi,4
        mov ax,1
        call wr16
        add edi,6
        mov ax,11h
        call wr16
        add edi,6
        mov eax,61000h
        call wr32
        add edi,4
        xor eax,eax
        call wr32
        pop edi
        add edi,2
        mov al,10h              ; stream 1
        call wr8
        sub edi,2
        mov al,2
        jmp wr8

step    db 0
ncodec  db 0
mode    db 0                    ; 0 immediate commands, 1 CORB / RIRB
cad     db 0
afg     db 0
nid     db 0
wcnt    db 0
rwp     db 0
bval    db 0
vol     db 0
ingain  db 0
clen    db 0
cleft   db 0
nconn   dw 0
fn      dw 0
smask   dw 0
bar     dd 0
pciid   dd 0
vend    dd 0
wcap    dd 0
pcap    dd 0
afgout  dd 0
afgin   dd 0
conn    times 34 db 0
c_cad   times MAXC db 0
c_afg   times MAXC db 0
c_beep  times MAXC db 0
c_mode  times MAXC db 0
c_gpio  times MAXC db 0
c_sku   times MAXC db 0
c_gs    times MAXC db 0
c_ge    times MAXC db 0
c_gd    times MAXC db 0
c_pw    times MAXC db 0
c_c7    times MAXC dw 0
c_bar   times MAXC dd 0
c_vend  times MAXC dd 0
c_pci   times MAXC dd 0
