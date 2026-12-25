; sound.inc - the window of the edit mode where the sound of the track is chosen; undo knows it, too
;   c_ovr = the sound chosen for a channel (0FFh: as in the file)
PROG_   equ 0FFFFFFFEh          ; undo: not a note but a sound: channel*256 + c_ovr
SNL     equ 3                   ; the window
SNR     equ 75
snlist  db 'Keyboard',0,0,5
        db 0,'Piano',0, 4,'El. piano',0, 6,'Harpsichord',0, 16,'Organ',0, 11,'Vibraphone',0
        db 'String',0,0,0,0,5
        db 24,'Guitar',0, 30,'Dist. guitar',0, 33,'Bass',0, 107,'Koto',0, 45,'Pizzicato',0
        db 'Ensemble',0,0,2
        db 48,'Strings',0, 52,'Choir',0
        db 'Wind',0,0,0,0,0,0,3
        db 56,'Trumpet',0, 65,'Sax',0, 73,'Flute',0
        db 'Synth',0,0,0,0,0,4
        db 81,'Lead',0, 89,'Pad',0, 38,'Bass',0, 98,'Crystal',0
SNROWS  equ 5
; for each family of 8: row*16 + column of what is most like it
snfam   db 00h,04h,03h,10h,12h,20h,20h,21h, 30h,31h,32h,40h,41h,43h,13h,43h

snitem: mov si,snlist           ; [snr] [snc] -> AL = sound, SI = name; AH = how many in the row
        mov cl,[snr]
.r:     mov ah,[si+10]
        or cl,cl
        jz .c
        add si,11
        mov ch,ah
.s:     inc si
.s1:    lodsb
        or al,al
        jnz .s1
        dec ch
        jnz .s
        dec cl
        jmp .r
.c:     add si,11
        mov cl,[snc]
.c1:    or cl,cl
        jz .f
        inc si
.c2:    lodsb
        or al,al
        jnz .c2
        dec cl
        jmp .c1
.f:     lodsb
        ret
cansnd: mov al,[playing]        ; ZF = 1: the sound can be changed now
        or al,[egrab]
        jnz .r
        movzx bx,byte [ech]
        cmp byte [c_isdr+bx],0
.r:     ret
sndwin: call cansnd             ; [Alt]
        jne .r
        movzx bx,byte [ech]     ; the one that is most like it now
        movzx ax,byte [c_prog+bx]
        mov [snold],al
        mov byte [snr],0
.l:     mov byte [snc],0
.k:     push ax
        call snitem
        movzx bx,al
        mov cl,ah
        pop ax
        push ax
        shl ax,4
        shl bx,4
        mov si,ax
        mov eax,[patch+si]
        cmp eax,[patch+bx]
        jne .no
        mov eax,[patch+si+4]
        cmp eax,[patch+bx+4]
        jne .no
        mov eax,[patch+si+8]
        cmp eax,[patch+bx+8]
        jne .no
        pop ax
        jmp short .open
.no:    pop ax
        inc byte [snc]
        cmp [snc],cl
        jb .k
        inc byte [snr]
        cmp byte [snr],SNROWS
        jb .l
        mov bx,ax
        shr bx,3
        mov al,[snfam+bx]
        aam 16
        mov [snr],ah
        mov [snc],al
.open:  mov byte [win],10
        mov byte [force],1
.r:     ret
; keys of the window
sndkey: cmp al,27
        je .esc
        cmp al,13
        je .ok
        cmp al,' '
        je .ok
        cmp ah,48h
        je .up
        cmp ah,50h
        je .dn
        cmp ah,4Bh
        je .lf
        cmp ah,4Dh
        jne .r
        call snitem
        mov al,[snc]
        inc al
        cmp al,ah
        jae .r
        mov [snc],al
        jmp short .try
.lf:    cmp byte [snc],0
        je .r
        dec byte [snc]
        jmp short .try
.up:    cmp byte [snr],0
        je .r
        dec byte [snr]
        jmp short .row
.dn:    cmp byte [snr],SNROWS-1
        jae .r
        inc byte [snr]
.row:   mov byte [snc],0
.try:   call snitem             ; it is heard at once
        movzx bx,byte [ech]
        mov [c_prog+bx],al
        call songkey
        jnc .t1
        mov al,60
.t1:    mov ah,100
        mov [g1+2],ax
        jmp preview
.r:     ret
.esc:   mov byte [win],0
        mov eax,[curt]
        jmp seek
.ok:    mov byte [win],0
        call snitem
        cmp al,[snold]
        je .same
        movzx bx,byte [ech]
        mov ah,bl
        movzx ecx,ax
        mov [g1],ecx
        mov al,[c_ovr+bx]
        movzx edx,ax
        mov [go1],edx
        mov dword [go0],PROG_
        mov dword [g0],PROG_
        mov [c_ovr+bx],cl
        call upush
        call echg
        mov byte [g1+2],0
        movzx bx,byte [ech]
        call songkey
        jnc .t2
        mov al,60
.t2:    mov ah,100
        mov [g1+2],ax
        jmp preview
.same:  mov eax,[curt]
        jmp seek
; undo, redo of a sound: EBP = channel*256 + c_ovr
sndset: mov ax,bp
        movzx bx,ah
        and bx,15
        mov [c_ovr+bx],al
        mov byte [emod],1
        mov al,bl
        cmp al,[ech]
        je .s
        call totrack
.s:     mov eax,[curt]
        jmp seek
totrack: xor bx,bx              ; AL = channel: its track is the chosen one
.f:     cmp [list+bx],al
        je .f1
        inc bx
        cmp bl,[nlist]
        jb .f
        ret
.f1:    mov [sel],bl
        call setsel
        call facall
        jmp vrange
effprog: mov al,[c_ovr+bx]      ; BX = channel -> AL = its first sound
        cmp al,0FFh
        jne .r
        mov al,[c_first+bx]
.r:     ret

sndraw: mov dx,0600h+SNL
        mov cx,0E00h+SNR
        call box
        PUT 6,SNL_2,0Fh,w_sound
        mov si,snlist
        mov byte [wi],0
.row:   mov dh,[wi]
        add dh,8
        mov dl,SNL+4
        mov bl,8                ; BL colour of the row
        mov al,[wi]
        cmp al,[snr]
        jne .1
        mov bl,0Fh
        push si
        mov ax,093Eh
        call one
        pop si
.1:     add dl,2
        mov ah,3                ; the kind: cyan, so that it is no instrument
        cmp bl,8
        je .3
        mov ah,0Bh
.3:     push si
        call txt
        pop si
        mov bh,[si+10]
        add si,11
        add dl,11
        mov cl,0                ; CL = number in the row
.it:    inc si
        mov ah,bl
        cmp bl,8
        je .2
        cmp cl,[snc]
        jne .2
        mov ah,0Eh
.2:     push si
        call txt
        pop ax
        neg ax
        add ax,si               ; length + 1
        add dl,al
        add dl,2
        inc cl
        cmp cl,bh
        jb .it
        inc byte [wi]
        cmp byte [wi],SNROWS
        jb .row
        ret
SNL_2   equ 5
w_sound db '[ Instrument ]',0
