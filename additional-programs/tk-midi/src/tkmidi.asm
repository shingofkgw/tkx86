; TK-MIDI ver.1 for TKx86 : a MIDI player and editor in text mode (keyboards, piano roll, score)
; nasm -w-all -f bin -i src/ src/tkmidi.asm -o bin/tkx86p.bin   (P, 5000:0000)
;  20000-45FFF what is needed of the notes (table above 1 MB: 8 bytes each, max 30000; 32 blocks of 4 KB)
;  40000-45FFF maps of the piano roll
;    (while loading: of the .mid)   46000-47FFF 4E000-4FFFF score, 48000-4DFFF the same for the controls (max 8000)
;  60000 CORB/RIRB  61000 BDL  62000-69FFF two noise tables  6A000 picture being made
;  6B000 picture on the screen  6C000 events for the screen  6E000 loading: how often each key; later: list of files
;  6F000 score: notes   70000-7FFFF sound ring (0.34 s), a drawer   90000-95FFF the 12 waves
; note: dword start | channel<<24, word length, byte key, byte velocity   (sorted by start)
; ctl : dword tick | (kind<<4 | channel)<<24, word value, word value before (for going backwards)
%ifdef MAP
[map symbols ../tk.map]
%endif
        cpu 486
        org 0
        section .text
        section .bss align=4
        section .text
FILESEG equ 2000h
FILEMAX equ 262144
NSEG    equ 2000h
MAXN    equ 30000
CSEG    equ 4800h
MAXCTL  equ 8000
EXTN    equ 110000h
EXTC    equ 150000h
EXTF    equ 160000h             ; the .mid (256 KB); lists while a drawer is read
NOISE   equ 6200h
EVS     equ 6F00h               ; score: notes on the two pages (12 bytes each)
MAXEV   equ 170
SCN     equ 4600h               ; score: the staff being drawn, 640 x 96 dots, + which cells hold ink
INKO    equ 7680
SCT     equ 4E00h               ; score: the cells of the two pages, + the patterns
PAGEB   equ 18*80*2
RINGSEG equ 7000h
WAVES   equ 9000h
BLK     equ 64                  ; frames of one step (1.33 ms)
LEAD    equ 20480               ; bytes kept ready ahead (107 ms)
WORK    equ 6A00h
QU      equ 2000h
HIST    equ 4000h
SHOWN   equ 6                   ; tracks on the screen
NVOX    equ 48
MAXC    equ 6
DMASEG  equ 6000h
MAXTRK  equ 100
MAXACT  equ 128
VW      equ 73                  ; note view: columns, rows (2 keys each), column of "now"
VR      equ 16
VNOW    equ 24
NONE    equ 0FFFFh
MAPS    equ 4000h               ; piano roll: colour, sign of each place
VG      equ 2*VR*VW
%include "vx.inc"

start:  cld
        mov ax,cs
        mov ds,ax
        mov es,ax
        mov di,bss0             ; clear the variables
        mov cx,bss1-bss0
        xor al,al
        rep stosb
        mov byte [wide8],1
        call cls
        mov dx,0103h
        mov bl,0Eh
        mov si,t_title
        call print
        call cpu386
        mov si,e_cpu
        jc fail
        int 12h                 ; the waves are at 90000-95FFF
        mov si,e_mem
        cmp ax,600
        jb fail
        call find_hdd
        setnc [hdok]
        mov si,t_snd
        call say
        call init               ; HD Audio: find, open every way to the speaker, amplifier on
        call a20                ; (init does it too)
        mov edi,EXTF+50000h     ; 2 MB ?
        mov eax,5AA51234h
        call extw
        mov edi,EXTN
        xor eax,eax
        call extw
        wbinvd
        mov edi,EXTF+50000h
        call extr
        cmp eax,5AA51234h
        mov si,e_xms
        jne fail
        cmp byte [ncodec],0
        je .nohda
        mov byte [step],1
        call apply
        jmp short .hda
.nohda: mov byte [spk],1
.hda:   call noise
        call mkwaves
        mov byte [gvol],16
        call blank
        mov byte [win],1        ; the empty player, with the Load window open
        call font
        call play
        call sndoff
quit:   mov ax,3
        int 10h
        int 20h
sndoff: call spkoff
        cmp byte [ncodec],0
        je .r
        mov word [fn],sdstop
        call each
.r:     ret
fail:   push si
        call clrmsg
        pop si
        mov dx,0503h
        mov bl,0Ch
        call print
        mov dx,0903h
        mov bl,0Fh
        mov si,t_esc
        call print
.w:     xor ah,ah
        int 16h
        cmp al,27
        jne .w
        jmp quit
say:    push si
        call clrmsg
        pop si
        mov dx,0503h
        mov bl,7
        jmp print
clrmsg: mov dx,0503h
        mov bl,7
        mov si,t_blank
        jmp print
cls:    push si
        mov ax,3
        int 10h
        mov ax,1003h
        xor bx,bx
        int 10h
        mov ah,1
        mov cx,2607h
        int 10h
        pop si
        ret

%include "first.inc"
%include "import.inc"
%include "pack.inc"
%include "seq.inc"
%include "synth.inc"
%include "play.inc"
%include "view.inc"
%include "chord.inc"
%include "draw.inc"
%include "score.inc"
%include "win.inc"
%include "edit.inc"
%include "sound.inc"
%include "names.inc"
%include "text.inc"
        align 4
%include "usbmid.inc"
%include "hdd.inc"
%include "hda.inc"
        align 4
%include "tables.inc"
%include "font.inc"
%include "shapes.inc"
%include "vars.inc"
