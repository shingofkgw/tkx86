; play.inc - the main loop: sound, speaker, clock, keys, mixer
koff:   push cx
        push di
        mov di,kon
        mov cx,512
        xor eax,eax
        rep stosd
        pop di
        pop cx
        ret
relall: xor bx,bx               ; all keys up
.k:     mov al,0FFh
        call qput
        inc bx
        cmp bx,16
        jb .k
        jmp quiet

play:   mov word [speed],10000
        mov word [keyofs],0
        call setvol
        xor al,al
        mov [scr],al
        mov [foc],al
        mov [item],al
        mov [rev],al
        mov [solo],al
        mov [playing],al
        mov [stop_],al
        mov [edit],al
        mov [egrab],al
        mov [emod],al
        mov word [ucount],0
        mov word [rcount],0
        mov word [upos],0
        mov [ctl_],al
        mov byte [mods],0FFh
        mov word [late],0
        mov word [wclk],0
        mov word [qr],0
        mov word [qw],0
        mov word [ready],0
        mov byte [dirty],1
        mov word [dpage],NONE
        mov word [dpage+2],NONE
        call pinval
        call setsel
        call sndon
        xor eax,eax
        call seek
.loop:  call pump
        call frame
        cmp byte [win],9        ; "Saved" is seen for a second
        jne .l1
        mov ax,[lastt]
        sub ax,[wtick]
        cmp ax,18
        jb .l1
        call wdone
        cmp byte [leave_],0
        jne .k2
.l1:
        call modkeys
        mov ah,1
        int 16h
        jz .loop
        xor ah,ah
        int 16h
        mov byte [force],1
        call repeat
        cmp byte [win],0
        je .k
        call wkeys
        jmp short .k1
.k:     call keys
.k1:    cmp byte [lreq],0
        je .k2
        call request
        jc play
.k2:
        cmp byte [leave_],0
        je .loop
        mov byte [leave_],0
        cmp byte [scr],2
        jne .lv
        cmp byte [wide8],0
        je .lv
        call dots9
.lv:    call relall
        ret

pump:   cmp byte [spk],0
        jne .pc
        call lpib
        mov dx,[wpos]
        sub dx,ax               ; ready bytes
        mov [ready],dx
        cmp dx,LEAD+4096
        jbe .ok
        inc word [late]         ; too late: jump ahead
        add ax,LEAD/2
        and ax,0FF00h
        mov [wpos],ax
        xor dx,dx
.ok:    cmp dx,LEAD-4096        ; room for 4 KB (21 ms) ?
        ja .ui
        mov cx,4096/(BLK*4)
.b:     push cx
        call block
        call render
        pop cx
        loop .b
        wbinvd
        add word [ready],4096
        cmp word [ready],LEAD/2
        jb pump
        ret
.pc:    call pitblk             ; CX = blocks since the last time
        jcxz .ui
.pb:    push cx
        call block
        pop cx
        dec cx
        jnz .pb
        call speaker
.ui:    ret

sndon:  mov di,vox              ; start the sound that is chosen: [spk]
        mov cx,NVOX*VX_size
        xor al,al
        rep stosb
        mov word [ready],0
        cmp byte [spk],0
        jne pit0
        call bdl
        call zring
        wbinvd
        mov word [fn],sdrun
        call each
        call mainc
        call lpib
        add ax,LEAD/2
        and ax,0FF00h
        mov [wpos],ax
        ret
sndsw:  cmp byte [ncodec],0     ; F8: the other sound, at the same place of the song
        je .r
        call now
        push eax
        call relall
        call sndoff
        xor byte [spk],1
        call sndon
        pop eax
        jmp seek
.r:     ret

block:  inc word [wclk]
        cmp byte [playing],0
        je .p
        call seq
        jnc .p
        mov byte [playing],0
        call relall
        mov byte [force],1
.p:     mov bx,[wclk]
        and bx,255
        shl bx,2
        mov eax,[curt]
        mov [tlog+bx],eax
        cmp byte [pvcnt],0      ; the note that is shown sounds a little
        je .r
        dec byte [pvcnt]
        jnz .r
        call pvoff
.r:     ret
pvoff:  mov bl,[pvch]
        xor bh,bh
        mov cl,[pvkey]
        cmp byte [c_isdr+bx],0
        jne .q
        call noteoff.now
.q:     mov al,0
        call qput
        ret
; ---- PC speaker: one note at a time
pit0:   mov al,0E2h             ; which way does timer 0 count (2 in mode 3)
        out 43h,al
        in al,40h
        and al,0Eh
        cmp al,6
        sete [pit3]
        cmp al,0Eh
        jne .1
        mov byte [pit3],1
.1:     call pitrd
        mov [pitl],ax
        mov dword [pita],0
        ret
pitrd:  pushf
        cli
        xor al,al
        out 43h,al
        in al,40h
        mov ah,al
        in al,40h
        xchg al,ah
        popf
        ret
pitblk: call pitrd
        mov dx,[pitl]
        mov [pitl],ax
        sub dx,ax
        movzx edx,dx
        cmp byte [pit3],0
        jne .1
        add edx,edx
.1:     add [pita],edx
        xor cx,cx
.l:     cmp dword [pita],3182   ; 2 x 64/48000 s x 1193182
        jb .r
        sub dword [pita],3182
        inc cx
        cmp cx,48
        jb .l
.r:     ret
spkoff: in al,61h
        and al,0FCh
        out 61h,al
        mov word [spkdiv],0
        ret
speaker: xor cl,cl              ; the highest key of the track -> CL
        mov bl,[spkch]
        xor bh,bh
        cmp byte [gvol],0
        je .off
        cmp byte [pvcnt],0
        je .t
        cmp byte [c_isdr+bx],0
        jne .off
        mov cl,[pvkey]
        jmp short .on
.t:     add bx,bx
        cmp word [m_fac+bx],0
        je .off
        shr bx,1
        cmp byte [c_isdr+bx],0
        jne .off
        cmp byte [spkgap],0
        je .g
        dec byte [spkgap]
        jmp .off
.g:     mov cx,0
        mov dx,[nact]
        mov si,act
.l:     or dx,dx
        jz .f
        cmp [si+6],bl
        jne .n
        cmp [si+4],cl
        jbe .n
        mov cl,[si+4]
.n:     add si,8
        dec dx
        jmp .l
.f:     or cl,cl
        jz .off
.on:    mov ah,cl
        xor al,al
        add bx,bx
        cmp byte [pvcnt],0
        jne .nb
        add ax,[c_bend+bx]
.nb:    add ax,[keyofs]
        jns .p1
        xor ax,ax
.p1:    cmp ax,7F00h
        jb .p2
        mov ax,7F00h
.p2:    movzx ebx,ah
        movzx ecx,al
        mov esi,[pitch+ebx*4+4]
        sub esi,[pitch+ebx*4]
        shr esi,8
        imul esi,ecx
        add esi,[pitch+ebx*4]
        mov edx,24              ; 1193182 / 48000 * 2^32
        mov eax,3684908955
        div esi
        cmp eax,0FFFFh
        jbe .p3
        mov ax,0FFFFh
.p3:    cmp ax,[spkdiv]
        je .r
        mov bx,ax
        cmp word [spkdiv],0
        jne .p4
        mov al,0B6h
        out 43h,al
.p4:    mov [spkdiv],bx
        mov al,bl
        out 42h,al
        mov al,bh
        out 42h,al
        in al,61h
        or al,3
        out 61h,al
.r:     ret
.off:   cmp word [spkdiv],0
        jne spkoff
        ret

; ---- keys
modkeys: push es                ; Shift = to the start, Alt = backwards, Ctrl = the volume is meant
        mov ax,40h
        mov es,ax
        mov al,[es:17h]
        pop es
        mov ah,[mods]
        mov [mods],al
        cmp byte [win],0        ; (not while a window is open)
        jne .w
        cmp byte [song_],0
        je .w
        not ah
        and ah,al               ; AH = newly pressed
        cmp byte [edit],0
        jne edmods
        push ax
        shr al,2
        and al,1
        cmp al,[ctl_]
        je .1
        mov [ctl_],al
        mov byte [force],1
.1:     pop ax
        test ah,3
        jnz stop
.2:     test ah,8
        jz .r
        mov byte [force],1
        xor byte [rev],1
        call now
        push eax
        call relall
        pop eax
        jmp seek
.w:     cmp byte [ctl_],0
        je .r
        mov byte [ctl_],0
        mov byte [force],1
.r:     ret
stop:   xor eax,eax             ; to the start; when it is there already: to the end, and backwards
        cmp [playing],al
        jne .s
        cmp [curt],eax
        jne .s
        mov byte [rev],1
        mov eax,[tend]
        jmp seek
.s:     mov [playing],al
        mov [rev],al
        call relall
        xor eax,eax
        jmp seek
toggle: xor byte [playing],1    ; play / pause
        jz .p
        mov eax,[curt]
        cmp byte [rev],0
        jne .b
        inc eax
        cmp eax,[tend]          ; at the end: from the start
        jb .go
        xor eax,eax
        jmp seek
.b:     or eax,eax
        jnz .go
        mov eax,[tend]
        jmp seek
.go:    mov eax,[curt]
        jmp seek
.p:     jmp relall

repeat: push es                 ; AX = key -> [rpt] = how many times it came without a break
        push ax
        mov cx,40h
        mov es,cx
        mov dx,[es:6Ch]
        mov cx,dx
        sub cx,[rptt]
        mov [rptt],dx
        cmp ax,[rptk]
        jne .n
        cmp cx,3
        ja .n
        inc word [rpt]
        jmp short .r
.n:     mov word [rpt],0
        mov [rptk],ax
.r:     pop ax
        pop es
        ret

gate:   push ax                 ; CF = 1: a held key comes too fast (at most one step in 2 ticks)
        mov ax,[rptt]
        sub ax,[rptm]
        cmp ax,2
        jae .ok
        cmp word [rpt],0
        je .ok
        pop ax
        stc
        ret
.ok:    mov ax,[rptt]
        mov [rptm],ax
        pop ax
        clc
        ret
; one bar to the left (DL = -1) or to the right (DL = 1); held down: about 8 in a second
barmove: call gate
        jc .r
        mov [bdir],dl
        call now
        call barof
        cmp byte [bdir],0
        js .l
        lea eax,[edx+ecx]
        cmp eax,[tend]
        jae .r
        jmp seek
.l:     push eax
        call now
        sub eax,edx
        movzx ecx,word [divi]
        cmp eax,ecx
        pop eax
        jae .same
        or eax,eax
        jz .same
        dec ax
        call bartick
        jmp seek
.same:  mov eax,edx
        jmp seek
.r:     ret

keys:   cmp byte [edit],0
        jne edkeys
        cmp al,27
        jne .1
        xor ah,ah               ; Esc: one step back: keyboards, then the songs
        cmp byte [scr],0
        jne setview
        cmp byte [emod],0
        jne .ask
        mov byte [leave_],1
.r:     ret
.ask:   mov al,1
        jmp asksave
.1:     cmp ah,42h              ; F8: HD Audio / PC speaker
        je sndsw
        cmp ah,43h              ; F9 F10: windows
        je openld
        cmp ah,44h
        je opensv
        cmp byte [song_],0
        je .r
        cmp al,13
        je toggle
        cmp al,' '              ; Space: the track on / off
        jne .sp
        cmp byte [foc],0
        jne .r
        movzx bx,byte [ech]
        xor byte [m_on+bx],1
        jmp fac
.sp:
        cmp al,9
        jne .2
        xor byte [foc],1
        ret
.2:     cmp ah,3Bh              ; F1 F2 F3: the three pictures
        jb .3
        cmp ah,3Ch              ; F2 in the roll: the edit mode
        jne .f
        cmp byte [scr],1
        je editon
.f:     cmp ah,3Dh
        ja .3
        sub ah,3Bh
        jmp setview
.3:     mov dl,1
        cmp byte [foc],0
        jne .val
        cmp ah,48h
        je .up
        cmp ah,50h
        je .dn
        cmp ah,4Dh
        je barmove
        cmp ah,74h              ; Ctrl + right, left
        je .vol
        neg dl
        cmp ah,4Bh
        je barmove
        cmp ah,73h
        jne .r
.vol:   movzx bx,byte [ech]
        add dl,[m_vol+bx]
        js .r
        cmp dl,12
        ja .r
        mov [m_vol+bx],dl
        jmp fac
.up:    mov al,12
        cmp byte [scr],1        ; the roll: an octave up, down
        je vscroll
        cmp byte [sel],0
        je .r
        dec byte [sel]
        jmp setsel
.dn:    mov al,-12
        cmp byte [scr],1
        je vscroll
        mov al,[nlist]
        cmp byte [scr],2        ; (no drums in the score)
        jne .d1
        mov al,[nmel]
.d1:    dec al
        cmp [sel],al
        jge .r
        inc byte [sel]
        jmp setsel
        ; ---- the panel: volume, tempo, key
.val:   cmp ah,48h
        je .iu
        cmp ah,50h
        je .id
        cmp ah,4Dh
        je .ch
        neg dl
        cmp ah,4Bh
        jne .r
.ch:    cmp byte [item],1
        je .tempo
        ja .key
        add dl,[gvol]
        js .r
        cmp dl,24
        ja .r
        mov [gvol],dl
        jmp setvol
.iu:    cmp byte [item],0
        je .r
        dec byte [item]
        ret
.id:    cmp byte [item],2
        jae .r
        inc byte [item]
        ret
.key:   mov ah,dl
        xor al,al
        add ax,[keyofs]
        cmp ax,-12*256
        jl .r2
        cmp ax,12*256
        jg .r2
        mov [keyofs],ax
        call mkscore            ; the score in the new key
        call pinval
        call stvsee
.r2:    ret
.tempo: movsx ecx,dl            ; one more or less in a minute
        call bpm
        add eax,ecx
        imul eax,eax,10000      ; -> 1/10000 of the tempo of the song
        mul dword [usq]
        mov ecx,60000000
        add eax,30000000
        adc edx,0
        div ecx
        cmp eax,5000
        jb .r2
        cmp eax,20000
        ja .r2
        mov [speed],ax
        jmp eff
bpm:    push ecx                ; -> EAX = quarters in a minute, as it is heard
        push edx
        movzx eax,word [speed]
        imul eax,eax,6000       ; 60000000 / 10000
        mov ecx,[usq]
        mov edx,ecx
        shr edx,1
        add eax,edx
        xor edx,edx
        div ecx
        pop edx
        pop ecx
        ret

; the chosen track -> [ech] [spkch], and into sight in all three pictures
setsel: movzx bx,byte [sel]
        mov al,[list+bx]
        mov [ech],al
        mov [spkch],al
        mov al,[nscr]
        cmp bl,al
        jae .s1                 ; the drums have their own place
        mov al,bl
        cmp al,[top]
        jae .s0
        mov [top],al
.s0:    mov ah,[top]
        add ah,[nslot]
        cmp al,ah
        jb .s1
        sub al,[nslot]
        inc al
        mov [top],al
.s1:    call vfit
        jmp stvsee
setview: push ax
        cmp byte [edit],0
        je .e
        call editoff
.e:     pop ax
        cmp ah,[scr]
        je .r
        mov al,[scr]
        mov [scr],ah
        mov byte [force],1
        cmp ah,1
        jne .v
        push ax                 ; the roll: where the notes are
        mov byte [vman],0
        call vfit
        call vrange
        pop ax
.v:     cmp al,2
        je scoreoff
        cmp ah,2
        je scoreon
.r:     ret

setvol: movzx eax,byte [gvol]
        imul eax,eax,140
        shr eax,4
        mov [master],eax
        ret

; ---------- mixer ----------
mixer0: mov word [keyofs],0
        mov byte [nlist],0
        mov byte [solo],0
        mov byte [top],0
        mov cx,16
        xor bx,bx
.l:     mov byte [m_vol+bx],10
        mov byte [m_on+bx],1
        call fac
        inc bx
        loop .l
        movzx eax,word [nn]     ; order: busy tracks, then those with few notes
        shr eax,7
        mov [rare],ax
        mov byte [pass],0
.p:     xor bx,bx
.q:     cmp byte [c_isdr+bx],0
        jne .n
        push bx
        add bx,bx
        mov ax,[c_cnt+bx]
        pop bx
        or ax,ax
        jz .n
        cmp ax,[rare]
        setb al
        cmp al,[pass]
        jne .n
        movzx di,byte [nlist]
        mov [list+di],bl
        inc byte [nlist]
        call range
.n:     inc bx
        cmp bx,16
        jb .q
        inc byte [pass]
        cmp byte [pass],2
        jb .p
        mov al,[nlist]
        mov [nmel],al
        xor bx,bx               ; drums at the end, channel 10 as the very last
.d:     cmp byte [c_isdr+bx],0
        je .dn
        cmp bl,9
        je .dn
        call .drum
.dn:    inc bx
        cmp bx,16
        jb .d
        mov bx,9
        cmp byte [c_isdr+bx],0
        je .d9
        call .drum
.d9:    mov al,[nlist]          ; lines that scroll, and how many of them are seen
        mov [nscr],al
        mov byte [nslot],SHOWN
        cmp al,[nmel]
        je .nd
        dec byte [nscr]
        dec byte [nslot]
.nd:    mov byte [sel],0
        ret
.drum:  push bx
        add bx,bx
        cmp word [c_cnt+bx],0
        pop bx
        je .dr
        movzx di,byte [nlist]
        mov [list+di],bl
        inc byte [nlist]
.dr:    ret
facall: xor bx,bx
.l:     call fac
        inc bx
        cmp bx,16
        jb .l
        ret
fac:    push eax                ; BX = channel: volume 0-12, 10 = as in the song
        push dx
        xor ax,ax
        cmp byte [solo],0
        je .1
        cmp bl,[ech]
        jne .s
        mov al,[m_vol+bx]       ; (solo is heard even when the track is off or its volume is down)
        cmp al,10
        jae .3
        mov al,10
.3:     xor ah,ah
        jmp short .4
.1:     cmp byte [m_on+bx],0
        je .s
.2:     movzx ax,byte [m_vol+bx]
.4:     mul al
        imul ax,ax,256/4
        xor dx,dx
        push bx
        mov bx,25
        div bx
        pop bx
.s:     push bx
        add bx,bx
        mov [m_fac+bx],ax
        pop bx
        pop dx
        pop eax
        ret
range:  pusha                   ; the five octaves that show most of its notes
        push es
        mov ax,WORK
        mov es,ax
        mov word [rbest],0FFFFh
        mov si,rtry
.t:     lodsb
        cmp al,0FFh
        je .e
        mov [rnow],al
        mov di,bx
        shl di,8
        xor cx,cx               ; CX = key, DX = notes outside
        xor dx,dx
.k:     mov ah,cl
        sub ah,[rnow]
        jc .o
        cmp ah,60
        jb .i
.o:     add dx,[es:di+HIST]
.i:     add di,2
        inc cl
        cmp cl,128
        jb .k
        cmp dx,[rbest]
        jae .t
        mov [rbest],dx
        mov al,[rnow]
        mov [c_base+bx],al
        jmp .t
.e:     pop es
        popa
        ret
rtry    db 36,24,48,12,60,0FFh
