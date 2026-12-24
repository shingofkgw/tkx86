; =====================================================================
;  SPACWR for TKx86  ver.1
;  A teletype-style space war game, written from scratch for TKx86.
;  Rules follow SPACWR (101 BASIC Computer Games, DEC 1973),
;  originally by Mike Mayfield (1971).
;
;  8086 only, real mode, BIOS only.  nasm -f bin -o tkx86p.bin spacwr.asm
;  Loaded at 5000:0000, CS=DS=ES=SS=5000, SP=0000.  Ends with INT 20h.
; =====================================================================
        cpu     8086
        bits    16
        org     0
        [map symbols spacwr.map]

ATTR    equ     01h             ; bg 0 (DAC0 = cream), fg 1 (DAC1 = ink)
MARGIN  equ     4               ; left margin: 72-col paper centred on 80
PAPERW  equ     72
LINEMAX equ     40
DELAYDIV equ    14              ; char pause = 1 timer tick (55 ms) / 14 = ~4 ms

%macro JF 2                     ; long conditional jump
        j%-1    %%skip
        jmp     %2
%%skip:
%endmacro

%macro PR 1+                    ; print inline string
        call    pinl
        db      %1, 0
%endmacro

%macro PRN 1+                   ; print inline string + newline
        call    pinl
        db      %1, 10, 0
%endmacro

%macro NL 0
        call    newline
%endmacro

; ---------------------------------------------------------------------
start:
        cld
        mov     di, bss_start
        mov     cx, bss_end - bss_start
        xor     al, al
        rep     stosb
        mov     ax, 0003h
        int     10h
        call    save_dac
        mov     si, ink_dac
        call    load_dac
        call    cls
        xor     ah, ah
        int     1Ah
        mov     [seed], dx
        mov     [seed+2], cx
        sti
        call    calibrate
        NL
        PRN     "                  * * *  SPACWR FOR TKX86  * * *"
        NL
        PR      "DO YOU WANT INSTRUCTIONS (THEY'RE LONG!)"
        call    ask_yn
        cmp     al, 1
        jne     newgame
        call    instructions

; ------------------------------------------------- new game (BASIC 230)
newgame:
        mov     sp, 0
        mov     bx, 20
        call    rnd_n
        add     ax, 20
        mov     bx, 100
        mul     bx
        mov     [t0], ax
        mov     [tnow], ax
        mov     word [energy], 3000
        mov     word [ptorp], 10
        mov     word [shields], 0
        mov     byte [cond], 0
        call    rnd_1_8
        mov     [q1], ax
        call    rnd_1_8
        mov     [q2], ax
        call    rnd_1_8
        mov     [s1], ax
        call    rnd_1_8
        mov     [s2], ax
        xor     ah, ah
        int     1Ah
        mov     [t7], dx
        mov     [t7+2], cx
        mov     di, dmg
        mov     cx, 8
        xor     ax, ax
        rep     stosw
        call    gen_galaxy
        NL
        NL
        PR      "YOU MUST DESTROY"
        mov     ax, [k9]
        call    pnum
        PR      " GREYS IN"
        mov     ax, 30
        call    pnum
        PR      " STARDATES WITH "
        mov     ax, [b9]
        call    pnum
        PRN     " STARBASES"

; ------------------------------------------- enter quadrant (BASIC 810)
enter_quad:
        call    qidx
        mov     ax, [gal+bx]
        xor     dx, dx
        mov     cx, 100
        div     cx
        mov     [kn3], ax
        mov     ax, dx
        mov     cl, 10
        div     cl
        mov     dl, ah
        xor     ah, ah
        mov     [b3], ax
        mov     al, dl
        mov     [s3], ax
        cmp     word [kn3], 0
        jle     .nored
        cmp     word [shields], 200
        jg      .nored
        PRN     "COMBAT AREA      CONDITION RED"
        PRN     "   SHIELDS DANGEROUSLY LOW"
.nored:
        mov     di, kr
        mov     cx, 9
        xor     ax, ax
        rep     stosw
        mov     di, sect
        mov     cx, 64
        rep     stosb
        mov     ax, [s1]
        mov     bx, [s2]
        call    cell_idx
        mov     byte [sect+bx], 1
        xor     si, si
        mov     cx, [kn3]
        jcxz    .nok
.kl:    call    find_empty
        mov     byte [sect+di], 2
        mov     [kr+si], ax
        mov     [kc+si], bx
        mov     word [ke+si], 200
        add     si, 2
        loop    .kl
.nok:   mov     cx, [b3]
        jcxz    .nob
.bl:    call    find_empty
        mov     byte [sect+di], 3
        loop    .bl
.nob:   mov     cx, [s3]
        jcxz    srs_cmd
.sl:    call    find_empty
        mov     byte [sect+di], 4
        loop    .sl

srs_cmd:
        call    srs

; ---------------------------------------------------- command (1270)
cmd:
        PR      "COMMAND:"              ; not a number (HELP, ?, Enter...)
        call    qmark                   ; -> show the command list
        call    input_line
        call    parse_num
        jc      .menu
        push    ax
        call    skip_sp
        cmp     byte [si], 0
        pop     ax
        jne     .menu
        call    to_h16
        test    ax, ax
        js      .menu
        cmp     ax, 800
        jg      .menu
        xor     dx, dx
        mov     bx, 100
        div     bx
        test    dx, dx
        jnz     .menu
        shl     ax, 1
        mov     bx, ax
        jmp     [cmdtab+bx]
.menu:
        NL
        PRN     "   0 = SET COURSE"
        PRN     "   1 = SHORT RANGE SENSOR SCAN"
        PRN     "   2 = LONG RANGE SENSOR SCAN"
        PRN     "   3 = FIRE PHASERS"
        PRN     "   4 = FIRE PHOTON TORPEDOES"
        PRN     "   5 = SHIELD CONTROL"
        PRN     "   6 = DAMAGE CONTROL REPORT"
        PRN     "   7 = CALL ON LIBRARY COMPUTER"
        PRN     "   8 = END THE CONTEST"
        NL
        jmp     cmd

cmdtab: dw      c_course, srs_cmd, c_lrs, c_phaser, c_torp
        dw      c_shield, c_dmg, c_comp, quit

; ---------------------------------------------- 0: set course (1410)
c_course:
        call    ask_inl
        db      "COURSE (1-9):", 0
        call    to_h16
        test    ax, ax
        JF      z, cmd
        cmp     ax, 100
        jl      c_course
        cmp     ax, 900
        jg      c_course
        mov     [c1], ax
        call    ask_inl
        db      "WARP FACTOR (0-8):", 0
        call    to_h16
        test    ax, ax
        jl      c_course
        cmp     ax, 800
        jg      c_course
        mov     [w1], ax
        cmp     word [dmg], 0
        jge     .wok
        cmp     ax, 20
        jle     .wok
        PRN     "WARP ENGINES ARE DAMAGED, MAXIMUM SPEED = WARP .2"
        jmp     c_course
.wok:
        cmp     word [kn3], 0
        jle     .nok
        call    kfire
        jmp     .move
.nok:
        cmp     word [energy], 0
        jg      .move
        cmp     word [shields], 1
        JF      l, dead_space
        PR      "YOU HAVE"
        mov     ax, [energy]
        call    pnum
        PRN     " UNITS OF ENERGY"
        PR      "SUGGEST YOU GET SOME FROM YOUR SHIELDS WHICH HAVE"
        mov     ax, [shields]
        call    pnum
        PRN     " UNITS LEFT"
        jmp     cmd
.move:
        mov     si, dmg                 ; repair damaged devices
        mov     cx, 8
.rp:    cmp     word [si], 0
        jge     .rn
        add     word [si], 10
.rn:    add     si, 2
        loop    .rp
        call    rnd16                   ; 20%: damage / repair event
        cmp     ax, 13107
        JF      a, .nod
        call    rnd_1_8
        dec     ax
        mov     di, ax
        shl     di, 1
        mov     bx, 50
        call    rnd_n
        add     ax, 10
        mov     bx, ax                  ; amount, tenths
        NL
        PR      "DAMAGE CONTROL REPORT:"
        mov     ax, di
        shr     ax, 1
        call    print_dev
        call    rnd16
        test    ax, 8000h
        jnz     .imp
        sub     [dmg+di], bx
        PRN     " DAMAGED"
        NL
        jmp     .nod
.imp:   add     [dmg+di], bx
        PRN     " STATE OF REPAIR IMPROVED"
        NL
.nod:
        mov     ax, [w1]                ; N = INT(W1*8)
        mov     bx, 8
        mul     bx
        xor     dx, dx
        mov     bx, 100
        div     bx
        mov     [nsteps], ax
        mov     ax, [s1]
        mov     bx, [s2]
        call    cell_idx
        mov     byte [sect+bx], 0
        mov     ax, [c1]
        call    course_vec
        mov     ax, [s1]
        mov     bx, 100
        mul     bx
        mov     si, ax
        mov     ax, [s2]
        mul     bx
        mov     di, ax
        mov     cx, [nsteps]
.st:    test    cx, cx
        JF      z, .done
        add     si, [vdr]
        add     di, [vdc]
        cmp     si, 100
        JF      l, .leave
        cmp     si, 900
        JF      ge, .leave
        cmp     di, 100
        JF      l, .leave
        cmp     di, 900
        JF      ge, .leave
        call    pos_cell
        cmp     byte [sect+bx], 0
        je      .nx
        PR      "WARP ENGINES SHUTDOWN AT SECTOR "
        call    pnum
        PR      ","
        mov     ax, dx
        call    pnum
        PRN     " DUE TO BAD NAVAGATION"
        sub     si, [vdr]
        sub     di, [vdc]
        jmp     .done
.nx:    dec     cx
        jmp     .st
.done:
        call    pos_cell
        mov     [s1], ax
        mov     [s2], dx
        mov     byte [sect+bx], 1
        mov     ax, [nsteps]            ; fixed: was E=E-N+5
        sub     [energy], ax
        cmp     word [w1], 100
        jl      .nt
        inc     word [tnow]
.nt:    call    check_time
        jmp     srs_cmd
.leave:
        mov     byte [edge], 0
        mov     ax, [q1]
        mov     bx, [s1]
        mov     dx, [vdr]
        call    abs_coord
        mov     [nq1], ax
        mov     [ns1], bx
        mov     ax, [q2]
        mov     bx, [s2]
        mov     dx, [vdc]
        call    abs_coord
        mov     [q2], ax
        mov     [s2], bx
        mov     ax, [nq1]
        mov     [q1], ax
        mov     ax, [ns1]
        mov     [s1], ax
        cmp     byte [edge], 0
        je      .ne
        PRN     "THE ENTERPRISE IS STOPPED AT THE EDGE OF THE GALAXY"
.ne:    inc     word [tnow]
        mov     ax, [nsteps]
        sub     [energy], ax
        call    check_time
        jmp     enter_quad

; AX=quadrant, BX=sector, DX=step (1/100) -> AX=new quadrant, BX=new sector
; clamped inside the galaxy (fixed: original could leave it)
abs_coord:
        push    cx
        push    dx
        mov     cl, 3
        shl     ax, cl
        add     ax, bx
        mov     cx, 100
        mul     cx
        mov     cx, ax
        pop     ax
        imul    word [nsteps]
        add     ax, cx
        cmp     ax, 900
        jge     .a
        mov     ax, 900
        mov     byte [edge], 1
.a:     cmp     ax, 7299
        jle     .b
        mov     ax, 7299
        mov     byte [edge], 1
.b:     xor     dx, dx
        mov     cx, 800
        div     cx
        push    ax
        mov     ax, dx
        xor     dx, dx
        mov     cx, 100
        div     cx
        mov     bx, ax
        pop     ax
        test    bx, bx
        jnz     .c
        dec     ax
        mov     bx, 8
.c:     pop     cx
        ret

check_time:
        mov     ax, [t0]
        add     ax, 30
        cmp     [tnow], ax
        JF      g, time_up
        ret

; AX = course*100 (100..900) -> [vdr],[vdc] step in 1/100 sector
course_vec:
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        xor     dx, dx
        mov     bx, 100
        div     bx
        mov     cx, dx
        dec     ax
        shl     ax, 1
        shl     ax, 1
        mov     si, ax
        add     si, ctab
        mov     ax, [si+4]
        sub     ax, [si]
        imul    cx
        mov     bx, ax
        mov     ax, [si]
        mov     dx, 100
        imul    dx
        add     ax, bx
        mov     [vdr], ax
        mov     ax, [si+6]
        sub     ax, [si+2]
        imul    cx
        mov     bx, ax
        mov     ax, [si+2]
        mov     dx, 100
        imul    dx
        add     ax, bx
        mov     [vdc], ax
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

ctab:   dw       0, 1,  -1, 1,  -1, 0,  -1,-1,   0,-1
        dw       1,-1,   1, 0,   1, 1,   0, 1,  -1, 1

; SI,DI = row,col *100 -> AX=row, DX=col, BX=cell index
pos_cell:
        push    cx
        mov     cx, 100
        mov     ax, di
        xor     dx, dx
        div     cx
        push    ax
        mov     ax, si
        xor     dx, dx
        div     cx
        pop     dx
        mov     bx, dx
        call    cell_idx
        pop     cx
        ret

; ------------------------------------------- short range scan (4120)
srs:
        mov     si, [s1]
        dec     si
        mov     cx, 3
.li:    push    cx
        mov     di, [s2]
        dec     di
        mov     cx, 3
.lj:    cmp     si, 1
        jl      .nj
        cmp     si, 8
        jg      .nj
        cmp     di, 1
        jl      .nj
        cmp     di, 8
        jg      .nj
        mov     ax, si
        mov     bx, di
        call    cell_idx
        cmp     byte [sect+bx], 3
        je      .dock
.nj:    inc     di
        loop    .lj
        pop     cx
        inc     si
        loop    .li
        mov     byte [cond], 0
        cmp     word [kn3], 0
        jle     .nr
        mov     byte [cond], 2
        jmp     .disp
.nr:    cmp     word [energy], 300
        jge     .disp
        mov     byte [cond], 1
        jmp     .disp
.dock:  pop     cx
        mov     byte [cond], 3
        mov     word [energy], 3000
        mov     word [ptorp], 10
        PRN     "SHIELDS DROPPED FOR DOCKING PURPOSES"
        mov     word [shields], 0
.disp:
        cmp     word [dmg+2], 0
        jge     .ok
        NL
        PRN     "*** SHORT RANGE SENSORS ARE OUT ***"
        NL
        ret
.ok:    call    dashes33
        mov     si, 1
.row:   mov     al, ' '
        call    putc
        mov     di, 1
.col:   mov     ax, si
        mov     bx, di
        call    cell_idx
        mov     bl, [sect+bx]
        xor     bh, bh
        shl     bx, 1
        shl     bx, 1
        add     bx, cellstr
        push    si
        mov     si, bx
        call    puts
        pop     si
        cmp     di, 8
        je      .ce
        mov     al, ' '
        call    putc
.ce:    inc     di
        cmp     di, 8
        jle     .col
        mov     bx, si
        dec     bx
        shl     bx, 1
        call    [srs_right+bx]
        NL
        inc     si
        cmp     si, 8
        JF      le, .row
dashes33:
        PRN     "---------------------------------"
        ret

srs_right:
        dw      sr_none, sr_date, sr_cond, sr_quad
        dw      sr_sect, sr_en, sr_tor, sr_sh
sr_none:
        ret
sr_date:
        PR      "        STARDATE        "
        mov     ax, [tnow]
        mov     cx, 5
        jmp     pfield
sr_cond:
        PR      "        CONDITION        "
        push    si
        mov     bl, [cond]
        xor     bh, bh
        shl     bx, 1
        shl     bx, 1
        shl     bx, 1
        lea     si, [condstr+bx]
        call    puts
        pop     si
        ret
sr_quad:
        PR      "        QUADRANT         "
        mov     ax, [q1]
        mov     cx, 1
        call    pfield
        PR      ","
        mov     ax, [q2]
        jmp     pnum
sr_sect:
        PR      "        SECTOR           "
        mov     ax, [s1]
        mov     cx, 1
        call    pfield
        PR      ","
        mov     ax, [s2]
        jmp     pnum
sr_en:
        PR      "        TOTAL ENERGY   "
        mov     ax, [energy]
        mov     cx, 6
        jmp     pfield
sr_tor:
        PR      "        PHOTON TORPEDOES  "
        mov     ax, [ptorp]
        mov     cx, 3
        jmp     pfield
sr_sh:
        PR      "        SHIELDS        "
        mov     ax, [shields]
        mov     cx, 6
        jmp     pfield

cellstr: db     "   ",0, "<*>",0, "+++",0, ">!<",0, " * ",0
condstr: db     "GREEN  ",0, "YELLOW ",0, "RED    ",0, "DOCKED ",0

; -------------------------------------------- long range scan (2330)
c_lrs:
        cmp     word [dmg+4], 0
        jge     .ok
        PRN     "LONG RANGE SENSORS ARE INOPERABLE"
        jmp     cmd
.ok:    PR      "LONG RANGE SENSOR SCAN FOR QUADRANT "
        mov     ax, [q1]
        call    pnum
        PR      ","
        mov     ax, [q2]
        call    pnum
        NL
        PRN     "-------------------"
        mov     si, [q1]
        dec     si
.ri:    PR      ":"
        mov     di, [q2]
        dec     di
.rj:    xor     ax, ax
        cmp     si, 1
        jl      .pv
        cmp     si, 8
        jg      .pv
        cmp     di, 1
        jl      .pv
        cmp     di, 8
        jg      .pv
        mov     ax, si
        mov     bx, di
        call    cell_idx
        shl     bx, 1
        mov     ax, [gal+bx]
        cmp     word [dmg+12], 0
        jl      .pv
        mov     [rec+bx], ax
.pv:    PR      " "
        mov     cx, 3
        call    pfield
        PR      " :"
        inc     di
        mov     ax, [q2]
        inc     ax
        cmp     di, ax
        jle     .rj
        NL
        PRN     "-------------------"
        inc     si
        mov     ax, [q1]
        inc     ax
        cmp     si, ax
        JF      le, .ri
        jmp     cmd

; ------------------------------------------------ phasers (2530)
c_phaser:
        cmp     word [kn3], 0
        jg      .h
        PRN     "SHORT RANGE SENSORS REPORT NO GREYS IN THIS QUADRANT"
        jmp     cmd
.h:     cmp     word [dmg+6], 0
        JF      l, cmd
.ag:    cmp     word [dmg+12], 0
        jge     .c
        PRN     " COMPUTER FAILURE HAMPERS ACCURACY"
.c:     PR      "PHASERS LOCKED ON TARGET.  ENERGY AVAILABLE="
        mov     ax, [energy]
        call    pnum
        NL
        call    ask_inl
        db      "NUMBER OF UNITS TO FIRE:", 0
        call    to_int
        test    ax, ax
        JF      le, cmd
        mov     bx, [energy]
        sub     bx, ax
        jl      .ag
        mov     [energy], bx
        mov     [px], ax
        call    kfire
        cmp     word [dmg+12], 0
        jge     .acc
        call    rnd16
        mul     word [px]
        mov     [px], dx
.acc:   xor     si, si
.kl:    cmp     word [ke+si], 0
        JF      le, .kn
        call    kdist
        mul     word [kn3]
        mov     [pdiv], ax
        mov     ax, [px]
        mov     bx, 200
        mul     bx
        mov     [tmp32], ax
        mov     [tmp32+2], dx
        call    rnd16
        mov     bl, ah
        xor     bh, bh
        mov     ax, [tmp32]
        mov     dx, [tmp32+2]
        call    mul32_16
        mov     al, ah
        mov     ah, dl
        mov     dl, dh
        xor     dh, dh
        mov     cx, [pdiv]
        call    div32_16
        test    dx, dx
        jnz     .sat
        cmp     ax, 7FFFh
        jbe     .hok
.sat:   mov     ax, 7FFFh
.hok:   sub     [ke+si], ax
        call    pnum
        PR      " UNIT HIT ON GREY AT SECTOR "
        mov     ax, [kr+si]
        call    pnum
        PR      ","
        mov     ax, [kc+si]
        call    pnum
        PR      "    ("
        mov     ax, [ke+si]
        call    pnum
        PRN     " LEFT)"
        cmp     word [ke+si], 0
        jg      .kn
        call    kill_grey
        cmp     word [k9], 0
        JF      le, win
.kn:    add     si, 2
        cmp     si, 6
        JF      b, .kl
        cmp     word [energy], 0
        JF      l, destroyed
        jmp     cmd

; SI = grey (word index) -> AX = distance *100
kdist:
        push    bx
        push    cx
        push    dx
        mov     ax, [kr+si]
        sub     ax, [s1]
        imul    ax
        mov     bx, ax
        mov     ax, [kc+si]
        sub     ax, [s2]
        imul    ax
        add     ax, bx
        mov     cx, 10000
        mul     cx
        call    isqrt32
        pop     dx
        pop     cx
        pop     bx
        ret

kill_grey:                              ; (3690)
        push    ax
        push    bx
        PR      "GREY AT SECTOR "
        mov     ax, [kr+si]
        call    pnum
        PR      ","
        mov     ax, [kc+si]
        call    pnum
        PRN     "DESTROYED ***"
        dec     word [kn3]
        dec     word [k9]
        mov     ax, [kr+si]
        mov     bx, [kc+si]
        call    cell_idx
        mov     byte [sect+bx], 0
        call    update_gal
        pop     bx
        pop     ax
        ret

; ------------------------------------------- greys fire back (3790)
kfire:
        cmp     byte [cond], 3
        jne     .nd
        PRN     "STAR BASE SHIELDS PROTECT THE ENTERPRISE"
        ret
.nd:    cmp     word [kn3], 0
        jg      .go
        ret
.go:    push    si
        xor     si, si
.l:     cmp     word [ke+si], 0
        JF      le, .n
        call    kdist
        mov     cx, ax
        call    rnd16
        mov     bl, ah
        xor     bh, bh
        add     bx, 512
        mov     ax, [ke+si]
        mov     dx, 100
        mul     dx
        mul     bx
        mov     al, ah
        mov     ah, dl
        xor     dx, dx
        div     cx
        sub     [shields], ax
        call    pnum
        PR      " UNIT HIT ON ENTERPRISE AT SECTOR "
        mov     ax, [kr+si]
        call    pnum
        PR      ","
        mov     ax, [kc+si]
        call    pnum
        PR      "     ("
        mov     ax, [shields]
        call    pnum
        PRN     " LEFT)"
        cmp     word [shields], 0
        JF      l, destroyed
.n:     add     si, 2
        cmp     si, 6
        JF      b, .l
        pop     si
        ret

; ----------------------------------------------- torpedoes (2800)
c_torp:
        cmp     word [dmg+8], 0
        jge     .a
        PRN     "PHOTON TUBES ARE NOT OPERATIONAL"
        jmp     cmd
.a:     cmp     word [ptorp], 0
        jg      .b
        PRN     "ALL PHOTON TORPEDOES EXPENDED"
        jmp     cmd
.b:     call    ask_inl
        db      "TORPEDO COURSE (1-9):", 0
        call    to_h16
        test    ax, ax
        JF      z, cmd
        cmp     ax, 100
        jl      .b
        cmp     ax, 900
        jge     .b
        call    course_vec
        mov     ax, [s1]
        mov     bx, 100
        mul     bx
        add     ax, 50                  ; fixed: round to the nearest sector, so a
        mov     si, ax                  ; direction from the computer always hits
        mov     ax, [s2]
        mul     bx
        add     ax, 50
        mov     di, ax
        dec     word [ptorp]
        PRN     "TORPEDO TRACK:"
.tl:    add     si, [vdr]
        add     di, [vdc]
        cmp     si, 100
        JF      l, .miss
        cmp     si, 900
        JF      ge, .miss
        cmp     di, 100
        JF      l, .miss
        cmp     di, 900
        JF      ge, .miss
        call    pos_cell
        PR      "               "
        call    pnum
        PR      ","
        push    ax
        mov     ax, dx
        call    pnum
        pop     ax
        NL
        mov     cl, [sect+bx]
        cmp     cl, 2
        je      .hitk
        cmp     cl, 4
        je      .star
        cmp     cl, 3
        je      .base
        jmp     .tl
.hitk:  PRN     "*** GREY DESTROYED ***"
        dec     word [kn3]
        dec     word [k9]
        cmp     word [k9], 0
        JF      le, win
        xor     di, di
.f:     cmp     [kr+di], ax
        jne     .fn
        cmp     [kc+di], dx
        je      .ff
.fn:    add     di, 2
        cmp     di, 6
        jb      .f
        jmp     .blank
.ff:    mov     word [ke+di], 0
        jmp     .blank
.star:  PRN     "YOU CAN'T DESTROY STARS, SILLY"
        jmp     .miss
.base:  PRN     "*** STAR BASE DESTROYED *** .......CONGRATULATIONS"
        dec     word [b3]
.blank: mov     byte [sect+bx], 0
        call    update_gal
        jmp     .after
.miss:  PRN     "TORPEDO MISSED"
.after: call    kfire
        cmp     word [energy], 0
        JF      l, destroyed
        jmp     cmd

; ---------------------------------------------- shields (3460)
c_shield:
        cmp     word [dmg+12], 0
        jge     .a
        PRN     "SHIELD CONTROL IS NON-OPERATIONAL"
        jmp     cmd
.a:     PR      "ENERGY AVAILABLE ="
        mov     ax, [energy]
        add     ax, [shields]
        call    pnum
        call    ask_inl
        db      "   NUMBER OF UNITS TO SHIELDS:", 0
        call    to_int
        test    ax, ax
        JF      le, cmd
        mov     bx, [energy]
        add     bx, [shields]
        sub     bx, ax
        jl      .a
        mov     [energy], bx
        mov     [shields], ax
        jmp     cmd

; ------------------------------------------- damage report (3560)
c_dmg:
        cmp     word [dmg+10], 0
        jge     .a
        PRN     "DAMAGE CONTROL REPORT IS NOT AVAILABLE"
        jmp     cmd
.a:     NL
        PRN     "DEVICE        STATE OF REPAIR"
        xor     si, si
.l:     mov     ax, si
        call    print_dev
        mov     bx, si
        shl     bx, 1
        mov     ax, [dmg+bx]
        cwd
        mov     bx, 10
        call    pnumd
        NL
        inc     si
        cmp     si, 8
        jb      .l
        NL
        jmp     cmd

; AX = device 0..7: print name (11 chars, as SPACWR) then tab to zone
print_dev:
        push    ax
        push    dx
        push    si
        mov     dx, 12
        mul     dx
        add     ax, devnames
        mov     si, ax
        call    puts
        call    next_zone
        pop     si
        pop     dx
        pop     ax
        ret

devnames:
        db      "WARP ENGINE",0, "S.R. SENSOR",0, "L.R. SENSOR",0
        db      "PHASER CNTR",0, "PHOTON TUBE",0, "DAMAGE CNTR",0
        db      "SHIELD CNTR",0, "COMPUTER",0,0,0,0

; ----------------------------------------------- computer (4630)
c_comp:
        cmp     word [dmg+14], 0
        jge     .a
        PRN     "COMPUTER DISABLED"
        jmp     cmd
.a:     call    ask_inl
        db      "COMPUTER ACTIVE AND AWAITING COMMAND:", 0
        call    to_h16
        cmp     ax, 0
        JF      e, galrec
        cmp     ax, 100
        JF      e, status
        cmp     ax, 200
        JF      e, torpdata
        PRN     "FUNCTIONS AVAILABLE FROM COMPUTER"
        PRN     "   0 = CUMULATIVE GALACTIC RECORD"
        PRN     "   1 = STATUS REPORT"
        PRN     "   2 = PHOTON TORPEDO DATA"
        jmp     .a

galrec:
        PR      "COMPUTER RECORD OF GALAXY FOR QUADRANT "
        mov     ax, [q1]
        call    pnum
        PR      ","
        mov     ax, [q2]
        call    pnum
        NL
        PRN     "     1     2     3     4     5     6     7     8"
        call    gdash
        mov     si, 1
.r:     mov     ax, si
        mov     cx, 1
        call    pfield
        mov     di, 1
.c:     PR      "   "
        mov     ax, si
        mov     bx, di
        call    cell_idx
        shl     bx, 1
        mov     ax, [rec+bx]
        mov     cx, 3
        call    pfield
        inc     di
        cmp     di, 8
        jle     .c
        NL
        call    gdash
        inc     si
        cmp     si, 8
        jle     .r
        jmp     cmd
gdash:  PRN     "   ----- ----- ----- ----- ----- ----- ----- -----"
        ret

status:
        PRN     "   STATUS REPORT"
        PR      "NUMBER OF GREYS LEFT ="
        mov     ax, [k9]
        call    pnum
        NL
        PR      "NUMBER OF STARDATES LEFT ="
        mov     ax, [t0]
        add     ax, 30
        sub     ax, [tnow]
        call    pnum
        NL
        PR      "NUMBER OF STARBASES LEFT ="
        mov     ax, [b9]
        call    pnum
        NL
        jmp     c_dmg

torpdata:
        NL
        xor     si, si
.l:     cmp     word [ke+si], 0
        jle     .n
        mov     ax, [kc+si]
        sub     ax, [s2]
        mov     dx, 100
        imul    dx
        mov     [ddx], ax
        mov     ax, [s1]
        sub     ax, [kr+si]
        mov     dx, 100
        imul    dx
        mov     [dda], ax
        call    dirdist
.n:     add     si, 2
        cmp     si, 6
        jb      .l
.ask:   PR      "DO YOU WANT TO USE THE CALCULATOR"
        call    ask_yn
        cmp     al, 1
        je      .calc
        cmp     al, 2
        JF      e, cmd
        jmp     .ask
.calc:  PR      "YOU ARE AT QUADRANT ( "
        mov     ax, [q1]
        call    pnum
        PR      ","
        mov     ax, [q2]
        call    pnum
        PR      " )  SECTOR ( "
        mov     ax, [s1]
        call    pnum
        PR      ","
        mov     ax, [s2]
        call    pnum
        PRN     " )"
        call    ask4_inl
        db      "SHIP AND TARGET COORDINATES ARE:", 0
        mov     ax, [nums+6]
        sub     ax, [nums+2]
        mov     [ddx], ax
        mov     ax, [nums]
        sub     ax, [nums+4]
        mov     [dda], ax
        call    dirdist
        jmp     .ask

; [ddx]=X (col diff), [dda]=A (row diff, up = +), both *100
dirdist:
        push    si
        mov     ax, [ddx]
        call    absw
        mov     [absX], ax
        mov     ax, [dda]
        call    absw
        mov     [absA], ax
        mov     ax, [ddx]
        test    ax, ax
        jns     .xp
        cmp     word [dda], 0
        jle     .x5
        mov     bx, 300
        jmp     .modeB
.x5:    mov     bx, 500
        jmp     .modeA
.xp:    cmp     word [dda], 0
        jge     .x1
        mov     bx, 700
        jmp     .modeB
.x1:    mov     bx, 100
        test    ax, ax
        jnz     .modeA
        cmp     word [dda], 0
        jne     .modeA
        mov     bx, 500
.modeA: mov     ax, [absA]
        cmp     ax, [absX]
        ja      .ma2
        mov     cx, [absX]
        jmp     .ratio
.ma2:   shl     ax, 1
        sub     ax, [absX]
        mov     cx, [absA]
        jmp     .ratio
.modeB: mov     ax, [absX]
        cmp     [absA], ax
        jb      .mb2
        mov     cx, [absA]
        jmp     .ratio
.mb2:   shl     ax, 1
        sub     ax, [absA]
        mov     cx, [absX]
.ratio: jcxz    .rz
        mov     dx, 100
        mul     dx
        div     cx
        jmp     .rd
.rz:    xor     ax, ax
.rd:    add     ax, bx
        PR      "DIRECTION ="
        cwd
        mov     bx, 100
        call    pnumd
        NL
        mov     ax, [absX]
        mul     ax
        mov     [tmp32], ax
        mov     [tmp32+2], dx
        mov     ax, [absA]
        mul     ax
        add     ax, [tmp32]
        adc     dx, [tmp32+2]
        call    isqrt32
        PR      "DISTANCE ="
        xor     dx, dx
        mov     bx, 100
        call    pnumd
        NL
        pop     si
        ret

absw:   test    ax, ax
        jns     .r
        neg     ax
.r:     ret

; ------------------------------------------------------ endings
dead_space:
        PRN     "THE ENTERPRISE IS DEAD IN SPACE.  IF YOU SURVIVE ALL IMPENDING"
        PRN     "ATTACKS YOU WILL BE DEMOTED TO THE RANK OF PRIVATE"
.l:     cmp     word [kn3], 0
        jle     still_left
        mov     ax, [shields]
        push    ax
        call    kfire
        pop     ax
        cmp     ax, [shields]           ; fixed: no endless loop
        je      still_left
        jmp     .l

time_up:
        NL
        PR      "IT IS STARDATE"
        mov     ax, [tnow]
        call    pnum
        NL
        jmp     still_left

destroyed:
        NL
        PRN     "THE ENTERPRISE HAS BEEN DESTROYED.  THE FEDERATION WILL BE CONQUERED"
still_left:
        PR      "THERE ARE STILL "
        mov     ax, [k9]
        call    pnum
        PRN     " GREY BATTLE CRUISERS"
        NL
        NL
        NL
        PRN     "YOU GET ANOTHER CHANCE...."
        jmp     newgame

win:
        NL
        PRN     "THE LAST GREY BATTLE CRUISER IN THE GALAXY HAS BEEN DESTROYED"
        PRN     "THE FEDERATION HAS BEEN SAVED!!!!!"
        NL
        PR      "YOUR EFFICIENCY RATING ="
        mov     cx, [tnow]
        sub     cx, [t0]
        jg      .d
        mov     cx, 1
.d:     mov     ax, 86A0h               ; 100000
        mov     dx, 1
        mov     bx, [kn7]
        call    mul32_16
        call    div32_16
        mov     bx, 100
        call    pnumd
        NL
        PR      "YOUR ACTUAL TIME OF MISSION ="
        xor     ah, ah
        int     1Ah
        mov     ax, dx
        mov     dx, cx
        sub     ax, [t7]
        sbb     dx, [t7+2]
        jns     .t
        add     ax, 00B0h
        adc     dx, 0018h
.t:     mov     cx, 1092
        call    div32_16
        call    pnum
        PRN     " MINUTES"
        NL
        NL
        NL
.ag:    PR      "DO YOU WANT TO TRY AGAIN"
        call    ask_yn
        cmp     al, 1
        JF      e, newgame

quit:
        mov     si, dacsave
        call    load_dac
        int     20h

; ----------------------------------------------------- galaxy setup
gen_galaxy:
.re:    xor     ax, ax
        mov     [k9], ax
        mov     [b9], ax
        xor     di, di
.l:     call    rnd16
        xor     cx, cx
        cmp     ax, 64225
        jbe     .k2
        mov     cx, 3
        jmp     .kd
.k2:    cmp     ax, 62259
        jbe     .k1
        mov     cx, 2
        jmp     .kd
.k1:    cmp     ax, 52429
        jbe     .kd
        mov     cx, 1
.kd:    add     [k9], cx
        mov     ax, cx
        mov     dx, 100
        mul     dx
        mov     cx, ax
        call    rnd16
        cmp     ax, 62915
        jbe     .nb
        add     cx, 10
        inc     word [b9]
.nb:    call    rnd_1_8
        add     cx, ax
        mov     [gal+di], cx
        mov     word [rec+di], 0
        add     di, 2
        cmp     di, 128
        jb      .l
        cmp     word [b9], 0            ; no base: put one at 6,3
        jne     .ok                     ; (fixed: counts kept right)
        mov     ax, [gal+84]
        xor     dx, dx
        mov     cx, 100
        div     cx
        sub     [k9], ax
        inc     word [k9]
        mov     word [b9], 1
        mov     word [gal+84], 114
.ok:    cmp     word [k9], 0
        je      .re
        mov     ax, [k9]
        mov     [kn7], ax
        ret

; AX=row, BX=col (1..8) -> BX = cell index 0..63 (AX kept)
cell_idx:
        push    ax
        dec     ax
        shl     ax, 1
        shl     ax, 1
        shl     ax, 1
        add     ax, bx
        dec     ax
        mov     bx, ax
        pop     ax
        ret

qidx:   push    ax
        mov     ax, [q1]
        mov     bx, [q2]
        call    cell_idx
        shl     bx, 1
        pop     ax
        ret

update_gal:
        push    ax
        push    bx
        push    dx
        mov     ax, [kn3]
        mov     dx, 100
        mul     dx
        mov     bx, ax
        mov     ax, [b3]
        mov     dl, 10
        mul     dl
        add     bx, ax
        add     bx, [s3]
        mov     ax, bx
        call    qidx
        mov     [gal+bx], ax
        pop     dx
        pop     bx
        pop     ax
        ret

; -> AX=row, BX=col, DI=index of an empty sector (CX, SI kept)
find_empty:
        push    cx
.l:     call    rnd_1_8
        push    ax
        call    rnd_1_8
        mov     bx, ax
        pop     ax
        push    bx
        call    cell_idx
        mov     di, bx
        pop     bx
        cmp     byte [sect+di], 0
        jne     .l
        pop     cx
        ret

; --------------------------------------------------------- random
rnd16:  push    bx
        push    cx
        push    dx
        mov     ax, [seed]
        mov     bx, 4E35h
        mul     bx
        mov     cx, ax
        push    dx
        mov     ax, [seed+2]
        mul     bx
        pop     bx
        add     bx, ax
        mov     ax, [seed]
        mov     dx, 015Ah
        mul     dx
        add     bx, ax
        add     cx, 1
        adc     bx, 0
        mov     [seed], cx
        mov     [seed+2], bx
        mov     ax, bx
        pop     dx
        pop     cx
        pop     bx
        ret

rnd_1_8:
        call    rnd16
        push    cx
        mov     cl, 13
        shr     ax, cl
        pop     cx
        inc     ax
        ret

rnd_n:  call    rnd16                   ; BX=n -> AX=0..n-1
        push    dx
        mul     bx
        mov     ax, dx
        pop     dx
        ret

; ----------------------------------------------------- arithmetic
mul32_16:                               ; DX:AX *= BX
        push    cx
        mov     cx, dx
        mul     bx
        push    ax
        push    dx
        mov     ax, cx
        mul     bx
        pop     dx
        add     dx, ax
        pop     ax
        pop     cx
        ret

div32_16:                               ; DX:AX /= CX, BX = remainder
        push    ax
        mov     ax, dx
        xor     dx, dx
        div     cx
        mov     bx, ax
        pop     ax
        div     cx
        xchg    bx, dx
        ret

isqrt32:                                ; DX:AX -> AX = floor(sqrt)
        push    bx
        push    cx
        push    dx
        push    si
        push    di
        mov     si, ax
        mov     di, dx
        xor     bx, bx
        mov     cx, 8000h
.l:     mov     ax, bx
        or      ax, cx
        push    ax
        mul     ax
        cmp     dx, di
        ja      .no
        jb      .yes
        cmp     ax, si
        ja      .no
.yes:   pop     bx
        jmp     .nx
.no:    pop     ax
.nx:    shr     cx, 1
        jnz     .l
        mov     ax, bx
        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        ret

to_h16:                                 ; DX:AX -> AX, saturated
        push    bx
        mov     bx, dx
        cwd
        cmp     dx, bx
        je      .ok
        mov     ax, 7FFFh
        test    bx, bx
        jns     .ok
        mov     ax, 8000h
.ok:    pop     bx
        ret

to_int:                                 ; DX:AX (1/100) -> AX integer
        push    bx
        push    cx
        xor     cl, cl
        test    dx, dx
        jns     .p
        neg     dx
        neg     ax
        sbb     dx, 0
        mov     cl, 1
.p:     push    cx
        mov     cx, 100
        call    div32_16
        pop     cx
        test    dx, dx
        jnz     .sat
        cmp     ax, 7FFFh
        jbe     .ok
.sat:   mov     ax, 7FFFh
.ok:    test    cl, cl
        jz      .r
        neg     ax
.r:     pop     cx
        pop     bx
        ret

; ------------------------------------------------------------ input
; read a line (upper case) -> SI = linebuf
input_line:
        push    ax
        push    bx
        mov     byte [fast], 0
        xor     bx, bx
.k:     xor     ah, ah
        int     16h
        cmp     al, 27
        JF      e, quit
        cmp     al, 13
        je      .d
        cmp     al, 8
        je      .bs
        cmp     al, ' '
        jb      .k
        cmp     al, '~'
        ja      .k
        cmp     al, 'a'
        jb      .u
        cmp     al, 'z'
        ja      .u
        sub     al, 20h
.u:     cmp     bx, LINEMAX
        jae     .k
        cmp     byte [col], PAPERW-1
        jae     .k
        mov     [linebuf+bx], al
        inc     bx
        call    emit
        jmp     .k
.bs:    test    bx, bx
        jz      .k
        dec     bx
        dec     byte [col]
        mov     al, ' '
        call    emit
        dec     byte [col]
        call    setcur
        jmp     .k
.d:     mov     byte [linebuf+bx], 0
        call    newline_raw
        mov     si, linebuf
        pop     bx
        pop     ax
        ret

skip_sp:
        cmp     byte [si], ' '
        jne     .r
        inc     si
        jmp     skip_sp
.r:     ret

qmark:  PR      "? "
        ret

; prompt already printed.  AL = 1 YES, 2 NO, 0 other
ask_yn:
        push    si
        call    qmark
        call    input_line
        call    skip_sp
        xor     al, al                  ; Y / YES, N / NO
        cmp     byte [si], 'Y'
        jne     .no
        mov     al, 1
        inc     si
        cmp     word [si], 'ES'
        jne     .end
        add     si, 2
        jmp     .end
.no:    cmp     byte [si], 'N'
        jne     .x
        mov     al, 2
        inc     si
        cmp     byte [si], 'O'
        jne     .end
        inc     si
.end:   call    skip_sp
        cmp     byte [si], 0
        je      .x
        xor     al, al
.x:     pop     si
        ret

; inline prompt; ask until one number is typed.  -> DX:AX (1/100)
ask_inl:
        push    bp
        mov     bp, sp
        push    si
        mov     si, [bp+2]
        mov     [askp], si
.a:     mov     si, [askp]
        call    puts
        mov     [bp+2], si
        call    qmark
        call    input_line
        call    parse_num
        jc      .a
        call    skip_sp
        cmp     byte [si], 0
        jne     .a
        pop     si
        pop     bp
        ret

; inline prompt; ask until 4 numbers "a,b,c,d" -> nums[] (1/100)
ask4_inl:
        push    bp
        mov     bp, sp
        mov     si, [bp+2]
        mov     [askp], si
.a:     mov     si, [askp]
        call    puts
        mov     [bp+2], si
        call    qmark
        call    input_line
        xor     di, di
.n:     call    parse_num
        jc      .a
        call    to_h16
        cmp     ax, 9999
        jle     .c1
        mov     ax, 9999
.c1:    cmp     ax, -9999
        jge     .c2
        mov     ax, -9999
.c2:    mov     [nums+di], ax
        add     di, 2
        call    skip_sp
        cmp     di, 8
        je      .e
        cmp     byte [si], ','
        jne     .a
        inc     si
        jmp     .n
.e:     cmp     byte [si], 0
        jne     .a
        pop     bp
        ret

; SI -> DX:AX = value * 100, CF on error, SI advanced
parse_num:
        push    bx
        push    cx
        push    di
        call    skip_sp
        xor     di, di
        cmp     byte [si], '-'
        jne     .p1
        or      di, 1
        inc     si
        jmp     .p2
.p1:    cmp     byte [si], '+'
        jne     .p2
        inc     si
.p2:    xor     ax, ax
        mov     [acc], ax
        mov     [acc+2], ax
        xor     cx, cx
.id:    mov     al, [si]
        sub     al, '0'
        jb      .ie
        cmp     al, 9
        ja      .ie
        or      di, 2
        inc     si
        cmp     cx, 7
        jae     .id
        inc     cx
        push    ax
        mov     ax, [acc]
        mov     dx, [acc+2]
        mov     bx, 10
        call    mul32_16
        pop     bx
        xor     bh, bh
        add     ax, bx
        adc     dx, 0
        mov     [acc], ax
        mov     [acc+2], dx
        jmp     .id
.ie:    mov     ax, [acc]
        mov     dx, [acc+2]
        mov     bx, 100
        call    mul32_16
        mov     [acc], ax
        mov     [acc+2], dx
        cmp     byte [si], '.'
        jne     .fe
        inc     si
        mov     al, [si]
        sub     al, '0'
        jb      .fe
        cmp     al, 9
        ja      .fe
        or      di, 2
        inc     si
        mov     bl, 10
        mul     bl
        add     [acc], ax
        adc     word [acc+2], 0
        mov     al, [si]
        sub     al, '0'
        jb      .fe
        cmp     al, 9
        ja      .fe
        inc     si
        xor     ah, ah
        add     [acc], ax
        adc     word [acc+2], 0
.sk:    mov     al, [si]
        sub     al, '0'
        jb      .fe
        cmp     al, 9
        ja      .fe
        inc     si
        jmp     .sk
.fe:    test    di, 2
        jz      .err
        mov     ax, [acc]
        mov     dx, [acc+2]
        test    di, 1
        jz      .ok
        neg     dx
        neg     ax
        sbb     dx, 0
.ok:    clc
        jmp     .r
.err:   stc
.r:     pop     di
        pop     cx
        pop     bx
        ret

; ----------------------------------------------------------- output
pinl:   push    bp
        mov     bp, sp
        push    si
        mov     si, [bp+2]
        call    puts
        mov     [bp+2], si
        pop     si
        pop     bp
        ret

puts:   push    ax
.l:     lodsb
        test    al, al
        jz      .e
        call    putc
        jmp     .l
.e:     pop     ax
        ret

newline:
        push    ax
        mov     al, 10
        call    putc
        pop     ax
        ret

putc:   push    ax
        cmp     al, 10
        je      .nl
        cmp     byte [col], PAPERW
        jb      .ok
        call    newline_raw
.ok:    call    emit
        jmp     .d
.nl:    call    newline_raw
.d:     call    chdelay
        pop     ax
        ret

next_zone:                              ; BASIC "," : tab to next 14-col zone
        push    ax
        push    bx
.l:     mov     al, ' '
        call    putc
        mov     al, [col]
        xor     ah, ah
        mov     bl, 14
        div     bl
        test    ah, ah
        jnz     .l
        pop     bx
        pop     ax
        ret

; AX signed -> BASIC style number " n " / "-n "
pnum:   push    bx
        push    dx
        cwd
        mov     bx, 1
        call    pnumd
        pop     dx
        pop     bx
        ret

; DX:AX signed value in units of 1/BX (BX = 1, 10 or 100), BASIC style
pnumd:  push    ax
        push    bx
        push    cx
        push    dx
        mov     cx, bx
        test    dx, dx
        jns     .p
        neg     dx
        neg     ax
        sbb     dx, 0
        push    ax
        mov     al, '-'
        call    putc
        pop     ax
        jmp     .m
.p:     push    ax
        mov     al, ' '
        call    putc
        pop     ax
.m:     call    div32_16
        push    bx
        mov     bx, ax
        or      bx, dx
        pop     bx
        jnz     .pi
        test    bx, bx
        jnz     .pf
.pi:    call    pu32
.pf:    test    bx, bx
        jz      .e
        mov     al, '.'
        call    putc
        cmp     cx, 10
        jne     .h
        mov     al, bl
        add     al, '0'
        call    putc
        jmp     .e
.h:     mov     ax, bx
        mov     bl, 10
        div     bl
        add     al, '0'
        call    putc
        test    ah, ah
        jz      .e
        mov     al, ah
        add     al, '0'
        call    putc
.e:     mov     al, ' '
        call    putc
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

pu32:   push    ax                      ; DX:AX unsigned decimal
        push    bx
        push    cx
        push    dx
        mov     cx, 0FFFFh
        push    cx
        mov     cx, 10
.l:     call    div32_16
        push    bx
        mov     bx, ax
        or      bx, dx
        jnz     .l
.o:     pop     ax
        cmp     ax, 0FFFFh
        je      .d
        add     al, '0'
        call    putc
        jmp     .o
.d:     pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

pfield:                                 ; AX signed, CX width, right-justified
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di
        mov     di, numend
        xor     si, si
        test    ax, ax
        jns     .p
        neg     ax
        inc     si
.p:     mov     bx, 10
.l:     xor     dx, dx
        div     bx
        add     dl, '0'
        dec     di
        mov     [di], dl
        test    ax, ax
        jnz     .l
        test    si, si
        jz      .n
        dec     di
        mov     byte [di], '-'
.n:     mov     ax, numend
        sub     ax, di
        sub     cx, ax
        jle     .pr
        mov     al, ' '
.sp:    call    putc
        loop    .sp
.pr:    mov     si, di
.o:     cmp     si, numend
        jae     .e
        lodsb
        call    putc
        jmp     .o
.e:     pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

; ---------------------------------------------------- teletype screen
emit:   push    ax                      ; AL at current column, no delay
        push    bx
        push    di
        push    es
        mov     bx, 0B800h
        mov     es, bx
        mov     bl, [col]
        xor     bh, bh
        add     bx, MARGIN
        shl     bx, 1
        lea     di, [bx+24*160]
        mov     ah, ATTR
        mov     [es:di], ax
        inc     byte [col]
        call    setcur
        pop     es
        pop     di
        pop     bx
        pop     ax
        ret

newline_raw:                            ; paper feed: scroll up one line
        push    ax
        push    cx
        push    si
        push    di
        push    ds
        push    es
        mov     ax, 0B800h
        mov     ds, ax
        mov     es, ax
        mov     si, 160
        xor     di, di
        mov     cx, 24*80
        rep     movsw
        mov     ax, (ATTR << 8) | ' '
        mov     cx, 80
        rep     stosw
        pop     es
        pop     ds
        mov     byte [col], 0
        call    setcur
        pop     di
        pop     si
        pop     cx
        pop     ax
        ret

cls:    push    es
        mov     ax, 0B800h
        mov     es, ax
        xor     di, di
        mov     ax, (ATTR << 8) | ' '
        mov     cx, 2000
        rep     stosw
        pop     es
        mov     byte [col], 0
        call    setcur
        ret

setcur: push    ax
        push    bx
        push    dx
        mov     ah, 2
        xor     bh, bh
        mov     dh, 24
        mov     dl, [col]
        add     dl, MARGIN
        int     10h
        pop     dx
        pop     bx
        pop     ax
        ret

; per-character pause.  Esc = quit, any other key = print fast
chdelay:
        push    ax
        push    bx
        push    cx
        mov     ah, 1
        int     16h
        jz      .nk
        xor     ah, ah
        int     16h
        cmp     al, 27
        JF      e, quit
        mov     byte [fast], 1
.nk:    cmp     byte [fast], 0
        jne     .r
        push    dx
        push    es
        xor     ax, ax
        mov     es, ax
        mov     cx, [cdelay]
        mov     dx, [cdelay+2]
.l:     in      al, 61h                 ; same body as the calibration loop
        cmp     [es:046Ch], bx
        sub     cx, 1
        sbb     dx, 0
        jnc     .l
        pop     es
        pop     dx
.r:     pop     cx
        pop     bx
        pop     ax
        ret

; count loop passes in one BIOS timer tick -> cdelay = count / DELAYDIV
calibrate:
        push    es
        xor     ax, ax
        mov     es, ax
        mov     word [cdelay], 2000     ; fallback if the timer does not run
        mov     word [cdelay+2], 0
        mov     bx, [es:046Ch]
        xor     cx, cx
        mov     dx, 40h
.w:     cmp     [es:046Ch], bx          ; wait for a tick edge
        jne     .go
        loop    .w
        dec     dx
        jnz     .w
        jmp     .r
.go:    mov     bx, [es:046Ch]
        xor     cx, cx
        xor     dx, dx
.c:     in      al, 61h
        cmp     [es:046Ch], bx
        jne     .done
        add     cx, 1
        adc     dx, 0
        jmp     .c
.done:  mov     ax, cx
        mov     cx, DELAYDIV
        call    div32_16
        mov     [cdelay], ax
        mov     [cdelay+2], dx
.r:     pop     es
        ret

; ---------------------------------------------------------- palette
save_dac:
        mov     dx, 3C7h
        xor     al, al
        out     dx, al
        mov     dx, 3C9h
        mov     di, dacsave
        mov     cx, 6
.l:     in      al, dx
        stosb
        loop    .l
        ret

load_dac:                               ; SI -> 6 bytes for DAC 0 and 1
        mov     dx, 3C8h
        xor     al, al
        out     dx, al
        inc     dx
        mov     cx, 6
.l:     lodsb
        out     dx, al
        loop    .l
        ret

ink_dac: db     2Fh, 2Ch, 22h           ; DAC 0: paper  #BFB08A
         db     0Eh, 0Ah, 06h           ; DAC 1: ink    #3A2A1A

; ----------------------------------------------------- instructions
instructions:
        PRN     "     INSTRUCTIONS"
        NL
        PRN     "THE GALAXY IS DIVIDED INTO AN 8,8 QUADRANT GRID"
        PRN     "WHICH IS IN TURN DIVIDED INTO AN 8,8 SECTOR GRID."
        NL
        PRN     "THE CAST OF CHARACTERS IS AS FOLLOWS:"
        PRN     "<*> = ENTERPRISE"
        PRN     "+++ = GREY"
        PRN     ">!< = STARBASE"
        PRN     " *  = STAR"
        PRN     "COMMAND 0 = WARP ENGINE CONTROL:"
        PRN     "  COURSE IS IN A CIRCULAR NUMERICAL       4  3  2"
        PRN     "  VECTOR ARRANGEMENT AS SHOWN.             \ ^ /"
        PRN     "  INTEGER AND REAL VALUES MAY BE            \^/"
        PRN     "  USED.  THEREFORE COURSE 1.5 IS         5 ----- 1"
        PRN     "  HALF WAY BETWEEN 1 AND 2.                 /^\"
        PRN     "                                           / ^ \"
        PRN     "  A VECTOR OF 9 IS UNDEFINED, BUT         6  7  8"
        PRN     "  VALUES MAY APPROACH 9."
        PRN     "                                            COURSE"
        PRN     "  ONE WARP FACTOR IS THE SIZE OF"
        PRN     "  ONE QUADRANT.  THEREFORE TO GET"
        PRN     "  FROM QUADRANT 6,5 TO 5,5 YOU WOULD"
        PRN     "  USE COURSE 3. WARP FACTOR 1"
        call    pagebrk
        NL
        PRN     "COMMAND 1 = SHORT RANGE SENSOR SCAN"
        PRN     "  PRINT THE QUADRANT YOU ARE CURRENTLY IN.  INCLUDING"
        PRN     "  STARS, GREYS, STARBASES, AND THE ENTERPRISE, ALONG"
        PRN     "  WITH OTHER PERTINATE INFORMATION."
        NL
        PRN     "COMMAND 2 = LONG RANGE SENSOR SCAN"
        PRN     "  SHOWS CONDITIONS IN SPACE FOR ONE QUADRANT ON EACH SIDE"
        PRN     "  OF THE ENTERPRISE IN THE MIDDLE OF THE SCAN. THE SCAN"
        PRN     "  IS CODED IN THE FORM XXX, WHERE THE UNITS DIGIT IS THE"
        PRN     "  NUMBER OF STARS, THE TENS DIGIT IS THE NUMBER OF STAR-"
        PRN     "  BASES.  THE HUNDREDS DIGIT IS THE NUMBER OF GREYS."
        NL
        PRN     "COMMAND 3 = PHASER CONTROL"
        PRN     "  ALLOWS YOU TO DESTROY THE GREYS BY HITTING HIM WITH"
        PRN     "  SUITABLY LARGE NUMBERS OF ENERGY UNITS TO DEPLETE HIS"
        PRN     "  SHIELD POWER.  KEEP IN MIND THAT WHEN YOU SHOOT AT HIM,"
        PRN     "  HE GONNA SHOOT AT YOU, TOO!"
        NL
        PRN     "COMMAND 4 = PHOTON TORPEDO CONTROL"
        PRN     "  COURSE IS THE SAME AS USED IN WARP ENGINE CONTROL"
        PRN     "  IF YOU HIT THE GREY, HE IS DESTROYED AND CANNOT FIRE"
        PRN     "  BACK AT YOU.  IF YOU MISS, YOU ARE SUBJECT TO HIS"
        PRN     "  PHASER FIRE."
        call    pagebrk
        NL
        PRN     "  NOTE:  THE LIBRARY COMPUTER (COMMAND 7) HAS AN OPTION"
        PRN     "  TO COMPUTE TORPEDO TRAJECTORY FOR YOU (OPTION 2)."
        NL
        PRN     "COMMAND 5 = SHIELD CONTROL"
        PRN     "  DEFINES NUMBER OF ENERGY UNITS TO BE ASSIGNED TO SHIELDS"
        PRN     "  ENERGY IS TAKEN FROM TOTAL SHIP'S ENERGY."
        PRN     "  NOTE THAT TOTAL ENERY INCLUDES SHIELD ENERGY."
        NL
        PRN     "COMMAND 6 = DAMAGE CONTROL REPORT"
        PRN     "  GIVES STATE OF REPAIRS OF ALL DEVICES.  A STATE OF REPAIR"
        PRN     "  LESS THAN ZERO SHOWS THAT THE DEVICE IS TEMPORARALY"
        PRN     "  DAMAGED."
        NL
        PRN     "COMMAND 7 = LIBRARY COMPUTER"
        PRN     "  THE LIBRARY COMPUTER CONTAINS THREE OPTIONS:"
        PRN     "    OPTION 0 = CUMULATIVE GALACTIC RECORD"
        PRN     "        WHICH SHOWS COMPUTER MEMORY OF THE RESULTS"
        PRN     "        OF ALL PREVIOUS LONG RANGE SENSOR SCANS"
        PRN     "    OPTION 1 = STATUS REPORT"
        PRN     "        WHICH SHOWS NUMBER OF GREYS, STARDATES,"
        PRN     "        AND STARBASES LEFT."
        PRN     "    OPTION 2 = PHOTON TORPEDO DATA"
        PRN     "        GIVES TRAJECTORY AND DISTANCE BETWEEN THE"
        PRN     "        ENTERPRISE AND ALL GREYS IN YOUR QUADRANT"
        jmp     pagebrk

; page break: wait for a key, then wipe the prompt line (Esc = quit)
pagebrk:
        PR      "                         (PRESS ANY KEY)"
        xor     ah, ah
        int     16h
        cmp     al, 27
        JF      e, quit
        mov     byte [fast], 0
        mov     byte [col], 0
        mov     cx, PAPERW
.l:     mov     al, ' '
        call    emit
        loop    .l
        mov     byte [col], 0
        call    setcur
        ret

; ================================================================ data
        align   2
bss_start:
        absolute bss_start
col     resb    1
fast    resb    1
cond    resb    1
edge    resb    1
cdelay  resw    2
seed    resw    2
t7      resw    2
askp    resw    1
q1      resw    1
q2      resw    1
s1      resw    1
s2      resw    1
kn3      resw    1
b3      resw    1
s3      resw    1
k9      resw    1
b9      resw    1
kn7      resw    1
tnow    resw    1
t0      resw    1
energy  resw    1
shields resw    1
ptorp   resw    1
c1      resw    1
w1      resw    1
nsteps  resw    1
vdr     resw    1
vdc     resw    1
nq1     resw    1
ns1     resw    1
px      resw    1
pdiv    resw    1
ddx     resw    1
dda     resw    1
absX    resw    1
absA    resw    1
tmp32   resw    2
acc     resw    2
dmg     resw    8
kr      resw    3
kc      resw    3
ke      resw    3
nums    resw    4
gal     resw    64
rec     resw    64
sect    resb    64
linebuf resb    LINEMAX+2
numbuf  resb    8
numend:
dacsave resb    6
bss_end:
