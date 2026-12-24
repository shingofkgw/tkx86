; =====================================================================
;  THE DUNGEON  -  a tribute to pedit5, written for TKx86
;  A tribute to pedit5 "The Dungeon" (PLATO, 1975, Rusty Rutherford).
;  Written from scratch; the dungeon layout is original (dmap.bin).
;
;  8086 only, BIOS only.  nasm -f bin -o tkx86p.bin dungeon.asm
;  Loaded at 5000:0000, CS=DS=SS=5000.  ES = B800 (text VRAM) after init.
; =====================================================================
        cpu     8086
        bits    16
        org     0
        [map symbols dungeon.map]

A_BR    equ     01h             ; bright orange (DAC 1) on black
A_DIM   equ     02h             ; dim orange    (DAC 2) on black
X0      equ     6               ; view: grid origin (col)
Y0      equ     3               ;                   (row)
CELLW      equ     12              ; cell spacing in the view
CELLH      equ     5
MX      equ     19              ; graph paper: left column
NOTES   equ     50
NOTELEN equ     30
ENTR    equ     NSIZE-1         ; entrance cell
ENTC    equ     NSIZE/2
NSIZE   equ     20              ; the dungeon is NSIZE x NSIZE
N1      equ     NSIZE+1
HVN     equ     NSIZE*N1        ; number of horizontal sides
NEDGE   equ     2*HVN
NCELL   equ     NSIZE*NSIZE
WROWS   equ     10              ; graph paper: rows shown at once
LOGW    equ     70

%macro JF 2
        j%-1    %%skip
        jmp     %2
%%skip:
%endmacro

%macro LOG 1+                   ; new message line
        call    log_inl
        db      %1, 0
%endmacro

%macro APP 1+                   ; add to the last message line
        call    sb_inl
        db      %1, 0
%endmacro

%macro AT 3                     ; AT row, col, attr  then string follows
        mov     dx, ((%1) << 8) | (%2)
        mov     ah, %3
        call    vstr_inl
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
        mov     si, new_dac
        call    load_dac
        mov     bp, glyphs              ; our pictures into the text font
        mov     cx, NGLYPH
        mov     dx, 0C6h
        mov     bx, 1000h               ; 16 bytes per char, block 0
        mov     ax, 1100h
        int     10h
        mov     bp, mglyphs+6*64        ; the chest (D8, DB)
        mov     cx, 1
        mov     dx, 0D8h
        call    load_font
        mov     bp, mglyphs+6*64+16
        mov     dx, 0DBh
        call    load_font
        mov     ax, 0B800h
        mov     es, ax
        call    cur_hide
        xor     ah, ah
        int     1Ah
        mov     [seed], dx
        mov     [seed+2], cx

; ------------------------------------------------------- title screen
        call    vclear
        AT      3, 29, A_BR
        db      "T H E   D U N G E O N", 0
        AT      7, 15, A_BR
        db      "A dark dungeon full of monsters and old treasure.", 0
        AT      8, 15, A_BR
        db      "Bring treasure out alive.", 0
        AT      9, 15, A_BR
        db      "At 10000 experience you retire with honor.", 0
        AT      12, 22, A_BR
        db      "Arrows  walk", 0
        AT      13, 22, A_BR
        db      "M       graph paper (your map)", 0
        AT      14, 22, A_BR
        db      "S       cast a spell", 0
        AT      15, 22, A_BR
        db      "B       push on a wall", 0
        AT      16, 22, A_BR
        db      "Esc     quit", 0
        AT      17, 22, A_DIM
        db      "H       these keys again", 0
        AT      20, 15, A_DIM
        db      "A tribute to pedit5 (PLATO, 1975)", 0
        AT      22, 15, A_BR
        db      "Press any key.", 0
        call    getkey
        cmp     al, 27
        JF      e, quit
        call    show_monsters
        call    show_spells
        call    new_char

; ----------------------------------------------------------- one trip
trip:
        mov     di, det
        mov     cx, NEDGE
        call    memclr
        mov     word [pr], ENTR
        mov     word [pc], ENTC
        mov     word [quarters], 0
        mov     word [wand_next], 16
        mov     word [gold], 0
        mov     byte [mon_on], 0
        mov     byte [chest_on], 0
        call    spells_new_trip
        call    log_clear
        LOG     "You climb down the ladder into the dark."

mainloop:
        call    draw_view
        call    log_clear
        call    getkey
        cmp     al, 27
        je      .esc
        cmp     ah, 48h
        je      .up
        cmp     ah, 4Dh
        je      .rt
        cmp     ah, 50h
        je      .dn
        cmp     ah, 4Bh
        je      .lf
        and     al, 0DFh                ; upper case
        cmp     al, 'M'
        je      .map
        cmp     al, 'B'
        je      .brk
        cmp     al, 'S'
        je      .spl
        cmp     al, 'H'
        je      .help
        jmp     mainloop
.help:  LOG     "Arrows = walk          M = graph paper (your map)"
        LOG     "S = cast a spell       B = push on a wall"
        LOG     "Esc = quit"
        jmp     mainloop
.spl:   mov     byte [incombat], 0
        call    cast_menu
        jmp     mainloop
.up:    xor     bx, bx
        jmp     .mv
.rt:    mov     bx, 1
        jmp     .mv
.dn:    mov     bx, 2
        jmp     .mv
.lf:    mov     bx, 3
.mv:    call    try_move
        jmp     mainloop
.map:   call    map_mode
        jmp     mainloop
.brk:   LOG     "Push on which wall?  (arrow key)"
        call    draw_view
        call    log_clear
        call    getkey
        xor     bx, bx
        cmp     ah, 48h
        je      .b2
        inc     bx
        cmp     ah, 4Dh
        je      .b2
        inc     bx
        cmp     ah, 50h
        je      .b2
        inc     bx
        cmp     ah, 4Bh
        je      .b2
        jmp     mainloop
.b2:    call    try_break
        jmp     mainloop
.esc:   LOG     "Quit?  Your graph paper will be lost.  (Y/N)"
        call    draw_view
        call    log_clear
        call    getkey
        and     al, 0DFh
        cmp     al, 'Y'
        JF      e, quit
        jmp     mainloop

; BX = direction (0 N, 1 E, 2 S, 3 W)
try_move:
        call    edge_here
        mov     al, [edges+si]
        cmp     al, 0
        je      .go
        cmp     al, 4
        JF      e, leave
        cmp     al, 2
        je      door_try                ; walking into a door breaks it
        cmp     al, 3
        jne     .wall
        cmp     byte [det+si], 0
        jne     door_try
.wall:  LOG     "A wall."
        ret
.go:    inc     word [quarters]
        call    step
        call    look_secret
        call    wander_check
        ret

; B + arrow: push hard on a wall (a hidden secret door may give way)
try_break:
        call    edge_here
        mov     al, [edges+si]
        cmp     al, 2
        je      door_try
        cmp     al, 3
        jne     .nd
        cmp     byte [det+si], 0
        jne     door_try                ; a secret door you already know
        jmp     .push
.nd:    cmp     al, 1
        je      .push
        LOG     "There is nothing to push there."
        ret
.push:  add     word [quarters], 2      ; every wall gets a roll, so the
        LOG     "You push hard on the wall.  Roll: "    ; die gives nothing away
        push    si
        call    roll_d6
        pop     si
        APP     "  (3 or more)"
        cmp     byte [edges+si], 3
        jne     .no
        cmp     al, 3
        jb      .no
        mov     byte [det+si], 1
        LOG     "It gives way - a secret door!"
        jmp     door_go
.no:    LOG     "Nothing happens."
        call    wander_check
        ret

; SI = edge, BX = dir: open a door and go through (no die)
door_try:
        add     word [quarters], 2
        LOG     "You open the door and go through.  It slams shut behind you."
door_go:
        call    step
        call    look_secret
        mov     ax, [pr]
        mov     cx, [pc]
        call    cell_at
        cmp     byte [ctype+di], 0
        je      room_event              ; a new room
        call    wander_check
        ret

; show the view, roll a die at the end of the last log line.  -> AL = 1..6
roll_d6:
        push    bx
        push    cx
        push    dx
        call    draw_view
        mov     dx, [lp]
        sub     dx, logbuf+3*LOGW
        add     dl, X0
        mov     dh, 22
        mov     cx, 10                  ; ten flickers, one timer tick each
.l:     call    d6
        add     al, '0'
        mov     ah, A_BR
        call    vput
        call    wait_tick
        loop    .l
        call    d6                      ; the real roll
        mov     bl, al
        add     al, '0'
        mov     ah, A_BR
        call    vput
        call    sb_char
        call    wait_tick
        call    wait_tick
        call    wait_tick
        mov     al, bl
        pop     dx
        pop     cx
        pop     bx
        ret

d6:     push    dx                      ; AL = 1..6
        call    rnd16
        mov     dx, 6
        mul     dx
        mov     al, dl
        inc     al
        pop     dx
        ret

rnd_n:  push    dx                      ; BX = n -> AX = 0..n-1
        call    rnd16
        mul     bx
        mov     ax, dx
        pop     dx
        ret

wait_tick:                              ; wait for the next BIOS tick (55 ms)
        push    ax
        push    bx
        push    cx
        push    dx
        xor     ah, ah
        int     1Ah
        mov     bx, dx
        mov     cx, 0FFFFh              ; give up if the clock does not run
.w:     xor     ah, ah
        int     1Ah
        cmp     dx, bx
        jne     .r
        loop    .w
.r:     pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

; move the player one square in direction BX
step:   cmp     bx, 0
        jne     .1
        dec     word [pr]
        ret
.1:     cmp     bx, 1
        jne     .2
        inc     word [pc]
        ret
.2:     cmp     bx, 2
        jne     .3
        inc     word [pr]
        ret
.3:     dec     word [pc]
        ret

; each undetected secret door around the player: 1 in 6 to notice it
look_secret:
        push    bx
        xor     bx, bx
.l:     call    edge_here
        cmp     byte [edges+si], 3
        jne     .n
        cmp     byte [det+si], 0
        jne     .n
        call    d6
        cmp     al, 1
        jne     .n
        mov     byte [det+si], 1
        LOG     "You notice a secret door!"
.n:     inc     bx
        cmp     bx, 4
        jb      .l
        pop     bx
        ret


; ------------------------------------------------- introduction pages
; the five kinds of monsters, with their pictures.  While this page is
; up, the warrior and door characters are lent to the pictures.
show_monsters:
        call    vclear
        xor     si, si                  ; kind 0..4
.ld:    mov     al, [intro_pic+si]      ; which picture
        xor     ah, ah
        mov     cl, 6
        shl     ax, cl
        add     ax, mglyphs
        mov     bp, ax
        mov     al, [intro_code+si]
        xor     ah, ah
        mov     dx, ax
        mov     cx, 4
        call    load_font
        ; draw it: rows 5+3*kind
        mov     ax, si
        mov     bl, 3
        mul     bl
        add     al, 5
        mov     dh, al
        mov     dl, 10
        mov     al, [intro_code+si]
        mov     ah, A_BR
        call    vput
        inc     dl
        inc     al
        call    vput
        dec     dl
        inc     dh
        inc     al
        call    vput
        inc     dl
        inc     al
        call    vput
        inc     si
        cmp     si, 5
        jb      .ld
        AT      2, 33, A_BR
        db      "THE MONSTERS", 0
        AT      3, 25, A_DIM
        db      "Five kinds, six levels each.", 0
        AT      5, 16, A_BR
        db      "MEN          bandits, thugs, knights, warlocks", 0
        AT      8, 16, A_BR
        db      "GOBLIN-KIN   goblins, orcs, ogres, trolls, giants", 0
        AT      11, 16, A_BR
        db      "BEASTS       giant rats, wild dogs, spiders, bears", 0
        AT      14, 16, A_BR
        db      "THE DEAD     skeletons, zombies, ghouls, vampires", 0
        AT      17, 16, A_BR
        db      "LEGENDS      harpies, gargoyles, griffins ... and the DRAGON", 0
        AT      20, 16, A_DIM
        db      "Each kind gets stronger, level by level.", 0
        AT      21, 16, A_DIM
        db      "The deeper you go, the stronger they are.", 0
        AT      23, 16, A_BR
        db      "Press any key.", 0
        call    getkey
        cmp     al, 27
        JF      e, quit
        mov     bp, glyphs              ; give the characters back
        mov     cx, NGLYPH
        mov     dx, 0C6h
        call    load_font
        ret

intro_pic:  db  0, 1, 2, 3, 5           ; men, goblins, beasts, dead, dragon
intro_code: db  0C6h, 0CAh, 0CEh, 0D2h, 0DCh

; fighting and the sixteen spells, one line each
show_spells:
        call    vclear
        AT      2, 6, A_BR
        db      "WHEN A MONSTER APPEARS", 0
        AT      3, 8, A_BR
        db      "F   fight        you swing in turn until one of you falls", 0
        AT      4, 8, A_BR
        db      "R   run away     only in a corridor, not in a room", 0
        AT      5, 8, A_BR
        db      "S   cast a spell", 0
        AT      8, 6, A_BR
        db      "SPELLS", 0
        AT      9, 6, A_DIM
        db      "A few for each trip.  They come back when you leave the dungeon.", 0
        AT      10, 6, A_DIM
        db      "* = only in a fight", 0
        AT      12, 6, A_BR
        db      "MAGIC", 0
        AT      12, 44, A_BR
        db      "CLERICAL", 0
        xor     si, si
.l:     mov     ax, si                  ; left: magic
        add     al, 13
        mov     dh, al
        mov     dl, 5
        mov     bx, si
        call    spell_line
        mov     dl, 43                  ; right: clerical
        add     bx, 8
        call    spell_line
        inc     si
        cmp     si, 8
        jb      .l
        AT      23, 6, A_BR
        db      "Press any key.", 0
        call    getkey
        cmp     al, 27
        JF      e, quit
        ret

; BX = spell 0..15 at DH,DL: "*NAME   what it does"
spell_line:
        push    bx
        push    dx
        push    si
        test    byte [scombat+bx], 1
        jz      .n
        mov     ax, (A_DIM << 8) | '*'
        call    vput
.n:     inc     dl
        shl     bx, 1
        push    bx
        mov     si, [snames+bx]
        mov     ah, A_BR
        call    vstr
        pop     bx
        add     dl, 13
        mov     si, [sdesc+bx]
        mov     ah, A_DIM
        call    vstr
        pop     si
        pop     dx
        pop     bx
        ret

sdesc:  dw      sd0, sd1, sd2, sd3, sd4, sd5, sd6, sd7
        dw      sd8, sd9, sd10, sd11, sd12, sd13, sd14, sd15
sd0:     db      "puts it to sleep", 0
sd1:     db      "it kills itself", 0
sd2:     db      "fewer surprises", 0
sd3:     db      "hurts it", 0
sd4:     db      "no surprises", 0
sd5:     db      "you swing first", 0
sd6:     db      "you escape", 0
sd7:     db      "big damage, uses all", 0
sd8:     db      "heals a little", 0
sd9:     db      "no surprises", 0
sd10:    db      "harder to hit you", 0
sd11:    db      "easier to hit it", 0
sd12:    db      "heals a lot", 0
sd13:    db      "held, then killed", 0
sd14:    db      "light all trip", 0
sd15:    db      "legends go away", 0

; ======================================================== the adventurer
; roll up a new character (3 dice for each ability)
new_char:
.roll:  mov     di, abil
        mov     cx, 4
.a:     call    d6
        mov     bl, al
        call    d6
        add     bl, al
        call    d6
        add     bl, al
        xor     bh, bh
        mov     [di], bx
        add     di, 2
        loop    .a
        mov     word [plev], 1
        mov     word [xp], 0
        mov     word [gold], 0
        mov     word [sword], 0
        call    hit_die                 ; 10 + d8 + constitution
        add     ax, 10
        mov     [hmax], ax
        mov     [hits], ax
        call    vclear
        AT      4, 16, A_BR
        db      "A new adventurer steps up to the dungeon gate.", 0
        AT      7, 22, A_DIM
        db      "Strength", 0
        AT      8, 22, A_DIM
        db      "Intelligence", 0
        AT      9, 22, A_DIM
        db      "Constitution", 0
        AT      10, 22, A_DIM
        db      "Dexterity", 0
        AT      12, 22, A_DIM
        db      "Hits", 0
        mov     ax, [abil]
        mov     dx, (7 << 8) | 38
        call    vnum
        mov     ax, [abil+2]
        mov     dx, (8 << 8) | 38
        call    vnum
        mov     ax, [abil+4]
        mov     dx, (9 << 8) | 38
        call    vnum
        mov     ax, [abil+6]
        mov     dx, (10 << 8) | 38
        call    vnum
        mov     ax, [hmax]
        mov     dx, (12 << 8) | 38
        call    vnum
        AT      18, 16, A_BR
        db      "Enter = go        R = roll again", 0
.k:     call    getkey
        cmp     al, 27
        JF      e, quit
        cmp     al, 13
        je      .go
        and     al, 0DFh
        cmp     al, 'R'
        JF      e, .roll
        jmp     .k
.go:    ; give a name
        mov     dx, (18 << 8) | 16
        mov     ax, (A_BR << 8) | ' '
        mov     cx, 60
.cl:    call    vput
        inc     dl
        loop    .cl
        mov     dx, (19 << 8) | 16
        mov     cx, 60
.cl2:   call    vput
        inc     dl
        loop    .cl2
        mov     dx, (20 << 8) | 16
        mov     cx, 60
.cl3:   call    vput
        inc     dl
        loop    .cl3
        xor     bx, bx
        mov     byte [pname], 0
.nm:    AT      18, 16, A_BR
        db      "Name:                 ", 0
        mov     si, pname
        mov     dx, (18 << 8) | 22
        mov     ah, A_BR
        call    vstr
        mov     dl, bl
        add     dl, 22
        call    cur_show
        call    getkey
        cmp     al, 13
        je      .nd
        cmp     al, 8
        je      .bs
        cmp     al, 27
        JF      e, quit
        cmp     al, ' '
        jb      .nm
        cmp     al, '~'
        ja      .nm
        cmp     bx, 12
        jae     .nm
        mov     [pname+bx], al
        inc     bx
        mov     byte [pname+bx], 0
        jmp     .nm
.bs:    test    bx, bx
        jz      .nm
        dec     bx
        mov     byte [pname+bx], 0
        jmp     .nm
.nd:    test    bx, bx                  ; a name is a must
        JF      z, .nm
        call    cur_hide
        ret

; AX = d8 + constitution bonus (at least 1)

hit_die:
        push    bx
        mov     bx, 8
        call    rnd_n
        inc     ax
        mov     bx, [abil+4]
        cmp     bx, 6
        ja      .1
        dec     ax
.1:     cmp     bx, 15
        jb      .2
        inc     ax
.2:     cmp     bx, 18
        jb      .3
        inc     ax
.3:     cmp     ax, 1
        jge     .r
        mov     ax, 1
.r:     pop     bx
        ret

; strength bonus to damage: AX
str_bonus:
        mov     ax, [abil]
        cmp     ax, 6
        ja      .1
        mov     ax, -1
        ret
.1:     sub     ax, 15
        jg      .r
        xor     ax, ax
.r:     ret

; ============================================================= monsters
; a new room: maybe a monster, maybe a chest
room_event:
        call    rnd16
        cmp     ax, 29491               ; 45 %
        jae     .t
        mov     byte [enc_room], 1
        LOG     "Something is in this room!"
        jmp     encounter
.t:     cmp     ax, 42598               ; +20 %
        jae     .r
        mov     byte [enc_room], 1
        LOG     "There is a chest in this room."
        jmp     chest
.r:     ret

; every 4 turns there is 1 chance in 6 that a monster finds you
wander_check:
        cmp     byte [mon_on], 0
        jne     .r
        mov     ax, [quarters]
        cmp     ax, [wand_next]
        jb      .r
        add     word [wand_next], 16
        call    d6
        cmp     al, 1
        jne     .r
        mov     ax, [pr]
        mov     cx, [pc]
        call    cell_at
        mov     al, [ctype+di]
        xor     al, 1
        mov     [enc_room], al          ; 1 in a room, 0 in a corridor
        LOG     "Something comes out of the dark ..."
        jmp     encounter
.r:     ret

encounter:
        mov     bx, 5                   ; kind: men, goblins, beasts, undead, flyers
        call    rnd_n
        mov     [mcat], ax
        mov     ax, [plev]              ; level 1 .. plev (+1 deep down)
        cmp     word [pr], NSIZE/2
        jge     .sh
        inc     ax
.sh:    cmp     ax, 6
        jbe     .lv
        mov     ax, 6
.lv:    mov     bx, ax
        call    rnd_n
        inc     ax
        mov     [mlev], ax
        ; picture
        mov     ax, [mcat]
        cmp     ax, 4
        jne     .pic
        cmp     word [mlev], 6
        jne     .pic
        mov     ax, 5                   ; the dragon
.pic:   mov     cl, 6
        shl     ax, cl                  ; 64 bytes a picture
        add     ax, mglyphs
        mov     bp, ax
        mov     cx, 4
        mov     dx, 0D4h
        call    load_font
        ; hits: one die per level
        mov     cx, [mlev]
        xor     bx, bx
.h:     call    d6
        xor     ah, ah
        add     bx, ax
        loop    .h
        mov     [mhits], bx
        ; experience: level^2 * 10 * kind factor
        mov     ax, [mlev]
        mul     ax
        mov     bx, 10
        mul     bx
        mov     bx, [mcat]
        mov     bl, [xpmul+bx]
        xor     bh, bh
        mul     bx
        mov     [mxp], ax
        ; name
        mov     ax, [mcat]
        mov     bx, 6
        mul     bx
        add     ax, [mlev]
        dec     ax
        shl     ax, 1
        mov     bx, ax
        mov     ax, [mnames+bx]
        mov     [mname], ax
        mov     byte [mon_on], 1
        mov     byte [pray], 0
        LOG     "It is a level "
        mov     ax, [mlev]
        call    sb_num
        APP     " "
        mov     si, [mname]
        call    sb_str
        APP     "!   Its experience value: "
        mov     ax, [mxp]
        call    sb_num
        call    surprised               ; does it jump you first?
        jnc     .ask
        LOG     "The "
        mov     si, [mname]
        call    sb_str
        APP     " takes you by surprise!"
        call    mon_swing
        cmp     word [hits], 0
        JF      le, death
.ask:   LOG     "F = fight     R = run away     S = cast a spell"
        call    draw_view
        call    log_clear
.k:     call    getkey
        and     al, 0DFh
        cmp     al, 'F'
        je      .fight
        cmp     al, 'S'
        je      .spell
        cmp     al, 'R'
        jne     .k
        cmp     byte [enc_room], 0
        je      .run
        LOG     "You cannot run away inside a room!"
        jmp     .ask
.spell: mov     byte [incombat], 1
        call    cast_menu
        mov     byte [incombat], 0
        jc      .ask                    ; nothing was cast
        cmp     byte [cres], 1
        JF      e, .won
        cmp     byte [cres], 2
        je      .gone
        call    mon_swing               ; it is still there: it swings
        cmp     word [hits], 0
        JF      le, death
        jmp     .ask
.gone:  mov     byte [mon_on], 0
        ret
.run:   mov     ax, [mlev]              ; harder to outrun a strong monster
        inc     ax
        shr     ax, 1
        add     ax, 2
        mov     [need], ax
        LOG     "You turn and run.  Roll: "
        call    roll_d6
        APP     "  (need "
        push    ax
        mov     ax, [need]
        call    sb_num
        pop     ax
        APP     "+)"
        xor     ah, ah
        cmp     ax, [need]
        jb      .caught
        LOG     "You get away!"
        mov     byte [mon_on], 0
        ret
.caught:
        LOG     "It catches up with you!"
        jmp     .mfirst
.fight: mov     ax, [t_speed]           ; speed spell: always the first swing
        cmp     ax, [quarters]
        jbe     .dx
        LOG     "Your speed gives you the first swing."
        jmp     .loop
.dx:    mov     ax, [abil+6]            ; dexterity decides who swings first
        cmp     ax, 11
        jb      .mf
        LOG     "You are quicker.  You swing first."
        jmp     .loop
.mf:    LOG     "The "
        mov     si, [mname]
        call    sb_str
        APP     " is quicker."
.mfirst:
        call    mon_swing
        cmp     word [hits], 0
        JF      le, death
.loop:  call    you_swing
        cmp     word [mhits], 0
        jle     .won
        call    mon_swing
        cmp     word [hits], 0
        JF      le, death
        jmp     .loop
.won:   add     word [quarters], 4
        LOG     "The "
        mov     si, [mname]
        call    sb_str
        APP     " is dead!   +"
        mov     ax, [mxp]
        call    sb_num
        APP     " experience"
        mov     ax, [mxp]
        add     [xp], ax
        jnc     .x
        mov     word [xp], 0FFFFh
.x:     mov     byte [mon_on], 0
        call    rnd16                   ; treasure: 60 % in rooms, 30 % else
        mov     bx, 39321
        cmp     byte [enc_room], 0
        jne     .tc
        mov     bx, 19660
.tc:    cmp     ax, bx
        jae     .nt
        LOG     "It was guarding a chest."
        jmp     chest
.nt:    ret

; you swing once
you_swing:
        mov     ax, [mlev]              ; need = 2 + monster level - your level
        add     ax, 2
        sub     ax, [plev]
        cmp     word [abil], 16
        jb      .s
        dec     ax
.s:     sub     ax, [sword]
        cmp     byte [pray], 0
        je      .p
        dec     ax
.p:     call    clamp26
        mov     [need], ax
        LOG     "You swing.  Roll: "
        call    roll_d6
        xor     ah, ah
        mov     [rollv], ax
        APP     "  (need "
        mov     ax, [need]
        call    sb_num
        APP     "+)  "
        mov     ax, [rollv]
        cmp     ax, [need]
        jae     .hit
        APP     "Miss."
        ret
.hit:   call    d6
        xor     ah, ah
        mov     bx, ax
        call    str_bonus
        add     bx, ax
        add     bx, [sword]
        cmp     bx, 1
        jge     .d
        mov     bx, 1
.d:     sub     [mhits], bx
        APP     "HIT, "
        mov     ax, bx
        call    sb_num
        APP     " damage."
        ret

; the monster swings once
mon_swing:
        mov     ax, [plev]              ; need = 4 + your level - monster level
        add     ax, 4
        sub     ax, [mlev]
        cmp     word [abil+6], 16
        jb      .s
        inc     ax
.s:     mov     bx, [t_prot]            ; ward spell: harder to hit you
        cmp     bx, [quarters]
        jbe     .s2
        inc     ax
.s2:    call    clamp26
        mov     [need], ax
        LOG     "The "
        mov     si, [mname]
        call    sb_str
        APP     " attacks.  Roll: "
        call    roll_d6
        xor     ah, ah
        mov     [rollv], ax
        APP     "  (needs "
        mov     ax, [need]
        call    sb_num
        APP     "+)  "
        mov     ax, [rollv]
        cmp     ax, [need]
        jae     .hit
        APP     "Miss."
        ret
.hit:   mov     bx, [mlev]              ; damage 1 .. level
        call    rnd_n
        inc     ax
        sub     [hits], ax
        APP     "HIT, "
        call    sb_num
        APP     " damage."
        ret

clamp26:
        cmp     ax, 2
        jge     .a
        mov     ax, 2
.a:     cmp     ax, 6
        jle     .b
        mov     ax, 6
.b:     ret

; a chest: decide what is in it, ask to take it
chest:
        mov     byte [chest_on], 1
        call    rnd16
        cmp     ax, 2000                ; 3 %: a magic sword
        jae     .g
        cmp     word [sword], 2
        jae     .g
        inc     word [sword]
        LOG     "Inside: a magic sword +"
        mov     ax, [sword]
        call    sb_num
        APP     "!   You take it at once."
        mov     byte [chest_on], 0
        ret
.g:     mov     bx, ax
        call    d6                      ; value
        xor     ah, ah
        mov     cx, ax
        call    d6
        xor     ah, ah
        add     cx, ax                  ; 2..12
        cmp     bx, 49152               ; 72 %: gold, 2d6 x 10 x depth
        jae     .gem
        mov     ax, 10
        cmp     word [pr], NSIZE*2/3
        jge     .g1
        mov     ax, 20
        cmp     word [pr], NSIZE/3
        jge     .g1
        mov     ax, 40
.g1:    mul     cx
        mov     [tval], ax
        LOG     "Inside: "
        call    sb_num
        APP     " gold pieces."
        jmp     .ask
.gem:   cmp     bx, 62259               ; 20 %: a gem, 2d6 x 50
        jae     .jew
        mov     ax, 50
        mul     cx
        mov     [tval], ax
        LOG     "Inside: a gem worth "
        call    sb_num
        APP     " gold."
        jmp     .ask
.jew:   mov     ax, 250                 ; 5 %: jewelry, 2d6 x 250
        mul     cx
        mov     [tval], ax
        LOG     "Inside: jewelry worth "
        call    sb_num
        APP     " gold!"
.ask:   LOG     "Take it?  (Y/N)"
        call    draw_view
        call    log_clear
.k:     call    getkey
        and     al, 0DFh
        cmp     al, 'N'
        je      .no
        cmp     al, 'Y'
        jne     .k
        add     word [quarters], 2
        mov     ax, [tval]
        add     [gold], ax
        jnc     .y
        mov     word [gold], 0FFFFh
.y:     LOG     "Got it!  It is yours if you get it out alive."
        mov     byte [chest_on], 0
        ret
.no:    LOG     "You leave it."
        mov     byte [chest_on], 0
        ret

; ============================================================= spells
; refill the spells for a new trip (by level), clear lasting effects
spells_new_trip:
        push    bx
        mov     bx, [plev]
        dec     bx
        shl     bx, 1
        shl     bx, 1
        mov     al, [quota+bx]
        mov     [mq1], al
        mov     al, [quota+bx+1]
        mov     [mq2], al
        mov     al, [quota+bx+2]
        mov     [cq1], al
        mov     al, [quota+bx+3]
        mov     [cq2], al
        xor     ax, ax
        mov     [t_light], ax
        mov     [t_esp], ax
        mov     [t_speed], ax
        mov     [t_detect], ax
        mov     [t_prot], ax
        mov     [clight], al
        mov     [pray], al
        pop     bx
        ret

; CF=1 if the monster takes you by surprise (1 in 3, less with light;
; none with ESP unless undead, none with sense evil unless a beast)
surprised:
        mov     cx, 6                   ; chance in 18ths
        cmp     byte [clight], 0
        je      .l
        sub     cx, 4
        jmp     .e
.l:     mov     ax, [t_light]
        cmp     ax, [quarters]
        jbe     .e
        sub     cx, 2
.e:     mov     ax, [t_esp]
        cmp     ax, [quarters]
        jbe     .d
        cmp     word [mcat], 3
        je      .d
        xor     cx, cx
.d:     mov     ax, [t_detect]
        cmp     ax, [quarters]
        jbe     .r
        cmp     word [mcat], 2
        je      .r
        xor     cx, cx
.r:     mov     bx, 18
        call    rnd_n
        cmp     ax, cx                  ; CF=1 when roll < chance
        ret

; choose and cast a spell.  [incombat] = 1 during a fight.
; CF=1 if nothing was cast.  After a combat spell, [cres]:
; 0 = monster still there, 1 = monster killed, 2 = monster gone
cast_menu:
        mov     byte [cres], 0
        LOG     "Magic or clerical spell?   (M / C,  Esc = never mind)"
        call    draw_view
        call    log_clear
.k1:    call    getkey
        cmp     al, 27
        JF      e, .none
        and     al, 0DFh
        mov     byte [skind], 0
        cmp     al, 'M'
        je      .list
        mov     byte [skind], 8
        cmp     al, 'C'
        jne     .k1
.list:  LOG     "Which spell?   (1 - 8,  Esc = never mind)"
        call    draw_view
        call    log_clear
        call    spell_list
.k2:    call    getkey
        cmp     al, 27
        JF      e, .none
        cmp     al, '1'
        jb      .k2
        cmp     al, '8'
        ja      .k2
        sub     al, '1'
        mov     bl, al                  ; 0..7
        ; which quota?
        mov     di, mq1
        cmp     byte [skind], 0
        je      .q
        mov     di, cq1
.q:     cmp     bl, 4
        jb      .q1
        inc     di
.q1:    cmp     byte [di], 0
        jne     .have
        LOG     "You have no spells of that level left for this trip."
        jmp     .none
.have:  add     bl, [skind]
        xor     bh, bh                  ; spell number 0..15
        mov     [snum], bx
        test    byte [scombat+bx], 1
        jz      .ok
        cmp     byte [incombat], 0
        jne     .ok
        LOG     "There is nothing here to cast that at."
        jmp     .none
.ok:    dec     byte [di]               ; use it up
        add     word [quarters], 2
        LOG     "You cast "
        shl     bx, 1
        mov     si, [snames+bx]
        call    sb_str
        APP     "."
        call    [sproc+bx]
        clc
        ret
.none:  stc
        ret

; the spell list over the right-hand panel
spell_list:
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        mov     dx, (3 << 8) | 48       ; clear the panel
.c:     mov     ax, (A_BR << 8) | ' '
        mov     cx, 31
.cl:    call    vput
        inc     dl
        loop    .cl
        mov     dl, 48
        inc     dh
        cmp     dh, 16
        jb      .c
        cmp     byte [skind], 0
        jne     .cle
        AT      3, 48, A_BR
        db      "MAGIC SPELLS", 0
        mov     al, [mq1]
        mov     ah, [mq2]
        jmp     .cnt
.cle:   AT      3, 48, A_BR
        db      "CLERICAL SPELLS", 0
        mov     al, [cq1]
        mov     ah, [cq2]
.cnt:   push    ax
        AT      4, 48, A_DIM
        db      "left this trip:", 0
        AT      6, 48, A_DIM
        db      "1st level", 0
        AT      6, 64, A_DIM
        db      "2nd level", 0
        pop     ax
        push    ax
        xor     ah, ah
        mov     dx, (4 << 8) | 64
        call    vnum
        pop     ax
        mov     al, ah
        xor     ah, ah
        mov     dx, (4 << 8) | 68
        call    vnum
        AT      4, 66, A_DIM
        db      "+", 0
        mov     bl, [skind]             ; eight names in two columns
        xor     bh, bh
        mov     cx, 0
.n:     mov     dh, cl
        and     dh, 3
        add     dh, 8
        mov     dl, 48
        cmp     cl, 4
        jb      .n1
        mov     dl, 64
.n1:    mov     al, cl
        add     al, '1'
        mov     ah, A_BR
        call    vput
        add     dl, 2
        push    bx
        add     bx, cx
        shl     bx, 1
        mov     si, [snames+bx]
        pop     bx
        mov     ah, A_BR
        call    vstr
        inc     cx
        cmp     cx, 8
        jb      .n
        AT      13, 48, A_DIM
        db      "* = only in a fight", 0
        mov     bl, [skind]             ; mark fight-only spells
        xor     bh, bh
        xor     cx, cx
.m:     push    bx
        add     bx, cx
        test    byte [scombat+bx], 1
        pop     bx
        jz      .m2
        mov     dh, cl
        and     dh, 3
        add     dh, 8
        mov     dl, 47
        cmp     cl, 4
        jb      .m1
        mov     dl, 63
.m1:    mov     ax, (A_DIM << 8) | '*'
        call    vput
.m2:    inc     cx
        cmp     cx, 8
        jb      .m
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

; ---- helpers for spells
; roll against [need] on the current log line; CF=0 success, CF=1 failure
roll_need:
        call    clamp26
        mov     [need], ax
        APP     "  Roll: "
        call    roll_d6
        APP     "  (need "
        push    ax
        mov     ax, [need]
        call    sb_num
        pop     ax
        APP     "+)"
        xor     ah, ah
        cmp     ax, [need]              ; CF=1 if roll < need
        ret

int_mod:                                ; AX += intelligence adjustment
        cmp     word [abil+2], 16
        jb      .a
        dec     ax
.a:     cmp     word [abil+2], 6
        ja      .b
        inc     ax
.b:     ret

mon_is:                                 ; LOG "The <monster>" start
        LOG     "The "
        mov     si, [mname]
        call    sb_str
        ret

dmg_mon:                                ; AX damage to the monster
        sub     [mhits], ax
        APP     "  "
        call    sb_num
        APP     " damage."
        cmp     word [mhits], 0
        jg      .r
        mov     byte [cres], 1
.r:     ret

heal:                                   ; AX hits back (not over the max)
        add     [hits], ax
        mov     bx, [hmax]
        cmp     [hits], bx
        jle     .a
        mov     [hits], bx
.a:     LOG     "You feel better: "
        call    sb_num
        APP     " hits healed."
        ret

lasting:                                ; AX = turns -> AX = expiry time
        shl     ax, 1
        shl     ax, 1
        add     ax, [quarters]
        ret

; ---- the sixteen spells
sp_sleep:
        cmp     word [mcat], 3
        jne     .a
        LOG     "The dead do not sleep.  No effect."
        ret
.a:     cmp     word [mlev], 4
        jbe     .b
        LOG     "It is too strong for this spell.  No effect."
        ret
.b:     call    mon_is
        APP     " falls asleep.  You kill it in its sleep."
        add     word [quarters], 4
        mov     byte [cres], 1
        ret

sp_charm:
        mov     ax, [mlev]              ; men and goblin-kind only
        cmp     word [mcat], 1
        ja      sp_noeff
        shr     ax, 1
        add     ax, 2
.go:    call    int_mod
        call    mon_is
        APP     " stares at you."
        call    roll_need
        jc      .f
        LOG     "It is in your power.  It kills itself!"
        mov     byte [cres], 1
        ret
.f:     LOG     "It shakes off the spell."
        ret

sp_hold:
        mov     ax, [mlev]              ; like charm, a little easier
        cmp     word [mcat], 1
        ja      sp_noeff
        shr     ax, 1
        add     ax, 1
        jmp     sp_charm.go

sp_noeff:
        LOG     "It has no effect on this kind of monster."
        ret

sp_light:
        mov     ax, 24
        call    lasting
        mov     [t_light], ax
        LOG     "A soft light glows around you.  (24 turns)"
        ret

sp_arrow:
        mov     ax, [mlev]
        add     ax, 2
        sub     ax, [plev]
        call    int_mod
        LOG     "A magic arrow flies at it."
        call    roll_need
        jc      .m
        call    d6
        xor     ah, ah
        inc     ax                      ; 2..7
        cmp     word [mcat], 3
        jne     .h
        shl     ax, 1                   ; double on the dead
.h:     LOG     "It strikes!"
        jmp     dmg_mon
.m:     LOG     "It misses."
        ret

sp_esp:
        mov     ax, 24
        call    lasting
        mov     [t_esp], ax
        LOG     "Your mind feels every living thing nearby.  (24 turns)"
        ret

sp_speed:
        mov     ax, 24
        call    lasting
        mov     [t_speed], ax
        LOG     "You feel very quick.  (24 turns)"
        ret

sp_invis:
        LOG     "You fade from sight and slip away."
        mov     byte [cres], 2
        ret

sp_blast:
        mov     cx, 5                   ; 5..30, half if it ducks
        xor     bx, bx
.d:     call    d6
        xor     ah, ah
        add     bx, ax
        loop    .d
        LOG     "A great blast of fire!"
        call    rnd16
        test    ah, 80h
        jz      .full
        shr     bx, 1
        APP     "  It ducks part of it."
.full:  mov     byte [mq1], 0           ; all your magic is spent
        mov     byte [mq2], 0
        mov     ax, bx
        call    dmg_mon
        LOG     "Your magic is used up for this trip."
        ret

sp_cure:
        call    d6
        xor     ah, ah
        inc     ax                      ; 2..7
        jmp     heal

sp_bigcure:
        call    d6
        xor     ah, ah
        mov     bx, ax
        call    d6
        xor     ah, ah
        add     ax, bx
        add     ax, 2                   ; 4..14
        jmp     heal

sp_sense:
        mov     ax, 36
        call    lasting
        mov     [t_detect], ax
        LOG     "You sense evil before it comes.  (36 turns)"
        ret

sp_ward:
        mov     ax, 24
        call    lasting
        mov     [t_prot], ax
        LOG     "A ward surrounds you.  Monsters hit you less.  (24 turns)"
        ret

sp_pray:
        mov     byte [pray], 1
        LOG     "You pray.  Your blows land more often in this fight."
        ret

sp_slight:
        mov     byte [clight], 1
        LOG     "A steady light shines for the rest of this trip."
        ret

sp_disbelieve:
        cmp     word [mcat], 4          ; creatures of legend only
        jne     sp_noeff
        mov     ax, 3
        cmp     word [mlev], 6
        jne     .a
        mov     ax, 6                   ; dragons are very sure of themselves
.a:     LOG     "You refuse to believe in it."
        call    roll_need
        jc      .f
        LOG     "It leaves in disgust!"
        mov     byte [cres], 2
        ret
.f:     LOG     "It does not care what you believe."
        ret

; ---- spell tables
snames: dw      s0, s1, s2, s3, s4, s5, s6, s7
        dw      s8, s9, s10, s11, s12, s13, s14, s15
sproc:  dw      sp_sleep, sp_charm, sp_light, sp_arrow
        dw      sp_esp, sp_speed, sp_invis, sp_blast
        dw      sp_cure, sp_sense, sp_ward, sp_pray
        dw      sp_bigcure, sp_hold, sp_slight, sp_disbelieve
scombat: db     1, 1, 0, 1,  0, 0, 1, 1      ; 1 = only in a fight
        db      0, 0, 0, 1,  0, 1, 0, 1
s0:     db      "SLEEP", 0
s1:     db      "CHARM", 0
s2:     db      "LIGHT", 0
s3:     db      "MAGIC ARROW", 0
s4:     db      "ESP", 0
s5:     db      "SPEED", 0
s6:     db      "INVISIBLE", 0
s7:     db      "FIRE BLAST", 0
s8:     db      "CURE", 0
s9:     db      "SENSE EVIL", 0
s10:    db      "WARD", 0
s11:    db      "PRAY", 0
s12:    db      "BIG CURE", 0
s13:    db      "HOLD", 0
s14:    db      "STEADY LIGHT", 0
s15:    db      "DISBELIEVE", 0
;               magic 1st, 2nd, clerical 1st, 2nd   (per level 1..6)
quota:  db      1, 0, 1, 0
        db      2, 0, 1, 0
        db      2, 1, 2, 0
        db      3, 1, 2, 1
        db      4, 2, 2, 2
        db      4, 2, 3, 2


; ============================================================ endings
death:
        LOG     "You fall to the ground.   (press any key)"
        call    draw_view
        call    getkey
        call    vclear
        call    log_clear
        call    log_new
        mov     si, pname
        call    sb_str
        APP     " has been slain by the "
        mov     si, [mname]
        call    sb_str
        APP     "."
        mov     si, logbuf+3*LOGW
        mov     dx, (7 << 8) | 16
        mov     ah, A_BR
        call    vstr
        AT      9, 16, A_DIM
        db      "The treasure you carried is lost in the dark.", 0
        AT      12, 16, A_BR
        db      "But your graph paper and notes survive.", 0
        AT      13, 16, A_BR
        db      "The next adventurer can use them.", 0
        AT      18, 16, A_DIM
        db      "Press any key.", 0
        call    getkey
        call    new_char
        jmp     trip

leave:
        call    cur_hide
        call    vclear
        mov     byte [mon_on], 0
        AT      4, 14, A_BR
        db      "You climb out of the dungeon into the daylight.", 0
        AT      6, 14, A_DIM
        db      "Turns spent below", 0
        mov     ax, [quarters]
        shr     ax, 1
        shr     ax, 1
        mov     dx, (6 << 8) | 40
        call    vnum
        AT      7, 14, A_DIM
        db      "Treasure brought out", 0
        mov     ax, [gold]
        mov     dx, (7 << 8) | 40
        call    vnum
        mov     ax, [gold]              ; treasure becomes experience
        add     [xp], ax
        jnc     .x
        mov     word [xp], 0FFFFh
.x:     mov     word [gold], 0
        AT      8, 14, A_DIM
        db      "Experience", 0
        mov     ax, [xp]
        mov     dx, (8 << 8) | 40
        call    vnum
        ; level up?
        xor     cx, cx                  ; flag
.lu:    mov     bx, [plev]
        cmp     bx, 6
        jae     .ld
        shl     bx, 1
        mov     ax, [lvtab+bx]          ; experience needed for plev+1
        cmp     [xp], ax
        jb      .ld
        inc     word [plev]
        call    hit_die
        add     [hmax], ax
        inc     cx
        jmp     .lu
.ld:    mov     ax, [hmax]
        mov     [hits], ax
        AT      9, 14, A_DIM
        db      "Level", 0
        mov     ax, [plev]
        mov     dx, (9 << 8) | 40
        call    vnum
        jcxz    .nl
        AT      9, 44, A_BR
        db      "- you have gained a level!", 0
.nl:    AT      11, 14, A_DIM
        db      "Your wounds heal while you rest.  Hits", 0
        mov     ax, [hmax]
        mov     dx, (11 << 8) | 53
        call    vnum
        cmp     word [xp], RETIRE
        jae     .retire
        AT      15, 14, A_BR
        db      "Enter  -  go back down (your graph paper comes along)", 0
        AT      16, 14, A_BR
        db      "Esc    -  quit (your graph paper will be lost)", 0
.k:     call    getkey
        cmp     al, 27
        JF      e, quit
        cmp     al, 13
        jne     .k
        jmp     trip
.retire:
        AT      14, 14, A_BR
        db      "With 10000 experience, you retire from dungeonry", 0
        AT      15, 14, A_BR
        db      "with an established reputation.  Well done!", 0
        AT      18, 14, A_BR
        db      "Enter  -  a new adventurer (the graph paper stays)", 0
        AT      19, 14, A_BR
        db      "Esc    -  quit", 0
.k2:    call    getkey
        cmp     al, 27
        JF      e, quit
        cmp     al, 13
        jne     .k2
        call    new_char
        jmp     trip

quit:
        mov     ax, 1104h               ; back to the ROM 8x16 font
        xor     bl, bl
        int     10h
        mov     si, dac_save
        call    load_dac
        int     20h

; BP = font data, CX = count, DX = first code
load_font:
        push    ax
        push    bx
        push    es
        mov     ax, ds
        mov     es, ax
        mov     bx, 1000h
        mov     ax, 1100h
        int     10h
        pop     es
        pop     bx
        pop     ax
        ret

; =========================================================== the log
; four message lines under the view; the newest at the bottom
log_clear:
        mov     byte [logbuf], 0
        mov     byte [logbuf+LOGW], 0
        mov     byte [logbuf+2*LOGW], 0
        mov     byte [logbuf+3*LOGW], 0
        mov     word [lp], logbuf+3*LOGW
        ret

log_new:                                ; scroll up, start an empty last line
        push    ax
        push    cx
        push    si
        mov     si, logbuf+LOGW
        mov     cx, 3*LOGW
.l:     mov     al, [si]
        mov     [si-LOGW], al
        inc     si
        loop    .l
        mov     byte [logbuf+3*LOGW], 0
        mov     word [lp], logbuf+3*LOGW
        pop     si
        pop     cx
        pop     ax
        ret

sb_char:                                ; append AL to the last line
        push    di
        mov     di, [lp]
        cmp     di, logbuf+4*LOGW-1
        jae     .r
        mov     [di], al
        inc     di
        mov     byte [di], 0
        mov     [lp], di
.r:     pop     di
        ret

sb_str:                                 ; append string SI
        push    ax
        push    si
.l:     lodsb
        test    al, al
        jz      .e
        call    sb_char
        jmp     .l
.e:     pop     si
        pop     ax
        ret

sb_num:                                 ; append AX (unsigned)
        push    ax
        push    bx
        push    cx
        push    dx
        mov     bx, 10
        xor     cx, cx
.l:     xor     dx, dx
        div     bx
        push    dx
        inc     cx
        test    ax, ax
        jnz     .l
.o:     pop     ax
        add     al, '0'
        call    sb_char
        loop    .o
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

log_inl:                                ; new line + inline string
        call    log_new
sb_inl:                                 ; append inline string
        push    bp
        mov     bp, sp
        push    ax
        push    si
        mov     si, [bp+2]
        call    sb_str
.f:     lodsb
        test    al, al
        jnz     .f
        mov     [bp+2], si
        pop     si
        pop     ax
        pop     bp
        ret


; ------------------------------------------------------- edges & cells
; [pr],[pc], BX = dir -> SI = edge index
edge_here:
        mov     ax, [pr]
        mov     cx, [pc]
; AX = row, CX = col, BX = dir -> SI = edge index (AX, CX kept)
edge_at:
        push    ax
        push    dx
        cmp     bx, 1
        je      .e
        cmp     bx, 3
        je      .w
        cmp     bx, 2
        jne     .n
        inc     ax                      ; south = north edge of row+1
.n:     mov     dx, NSIZE
        mul     dx
        add     ax, cx
        mov     si, ax
        jmp     .r
.e:     mov     dx, N1
        mul     dx
        add     ax, cx
        inc     ax
        add     ax, HVN
        mov     si, ax
        jmp     .r
.w:     mov     dx, N1
        mul     dx
        add     ax, cx
        add     ax, HVN
        mov     si, ax
.r:     pop     dx
        pop     ax
        ret

; SI = edge index -> AL = what the player sees (0 open,1 wall,2 door,3 found secret door,4 exit)
seen:   mov     al, [edges+si]              ; 3 = secret door already found
        cmp     al, 3
        jne     .r
        cmp     byte [det+si], 0
        jne     .r
        mov     al, 1
.r:     ret

; AX = row, CX = col -> DI = cell index (AX, CX kept)
cell_at:
        push    ax
        push    dx
        mov     dx, NSIZE
        mul     dx
        add     ax, cx
        mov     di, ax
        pop     dx
        pop     ax
        ret

; ---------------------------------------------------------- the view
draw_view:
        call    cur_hide
        call    vclear
        mov     di, arms
        mov     cx, 16
        call    memclr
        ; centre cell
        mov     ax, [pr]
        mov     cx, [pc]
        mov     bx, 0101h
        call    draw_cell
        ; neighbours seen through open sides
        xor     bx, bx
.nb:    push    bx
        mov     ax, [pr]
        mov     cx, [pc]
        call    edge_at
        call    seen
        test    al, al
        jnz     .nn
        mov     ax, [pr]
        mov     dx, bx
        mov     bx, 0101h               ; bh = gx, bl = gy
        cmp     dx, 0
        jne     .d1
        dec     ax
        dec     bl
        jmp     .dc
.d1:    cmp     dx, 1
        jne     .d2
        inc     cx
        inc     bh
        jmp     .dc
.d2:    cmp     dx, 2
        jne     .d3
        inc     ax
        inc     bl
        jmp     .dc
.d3:    dec     cx
        dec     bh
.dc:    call    draw_cell
.nn:    pop     bx
        inc     bx
        cmp     bx, 4
        jb      .nb
        xor     di, di                  ; diagonals seen through a neighbour
.dg:    mov     ax, [diagtab+di]
        mov     [dgv], ax
        mov     ax, [diagtab+di+2]
        mov     [dgh], ax
        call    diag
        jnc     .dn
        mov     bx, [diagtab+di+4]
        call    draw_cell
.dn:    add     di, 6
        cmp     di, 24
        jb      .dg
        call    draw_corners
        ; the adventurer (stands aside when something else is here)
        mov     dl, X0+CELLW+5
        mov     al, [mon_on]
        or      al, [chest_on]
        jz      .w
        mov     dl, X0+CELLW+7
.w:     mov     dh, Y0+CELLH+2
        mov     ax, (A_BR << 8) | 0C6h
        call    vput
        inc     dl
        inc     al
        call    vput
        dec     dl
        inc     dh
        inc     al
        call    vput
        inc     dl
        inc     al
        call    vput
        cmp     byte [mon_on], 0
        je      .nm
        mov     dx, ((Y0+CELLH+2) << 8) | (X0+CELLW+2)
        mov     ax, (A_BR << 8) | 0D4h
        call    vput
        inc     dl
        inc     al
        call    vput
        dec     dl
        inc     dh
        inc     al
        call    vput
        inc     dl
        inc     al
        call    vput
.nm:    cmp     byte [chest_on], 0
        je      .nc
        mov     dx, ((Y0+CELLH+3) << 8) | (X0+CELLW+2)
        mov     ax, (A_BR << 8) | 0D8h
        call    vput
        inc     dl
        mov     al, 0DBh
        call    vput
.nc:
        ; ROOM or CORRIDOR above the picture
        mov     ax, [pr]
        mov     cx, [pc]
        call    cell_at
        cmp     byte [ctype+di], 0
        jne     .cor
        AT      1, X0+16, A_BR
        db      "ROOM", 0
        jmp     .pan
.cor:   AT      1, X0+14, A_BR
        db      "CORRIDOR", 0
.pan:   ; the adventurer, as on the old terminal
        mov     si, pname
        mov     dx, (1 << 8) | 50
        mov     ah, A_BR
        call    vstr
        AT      3, 50, A_DIM
        db      "Str", 0
        AT      4, 50, A_DIM
        db      "Int", 0
        AT      5, 50, A_DIM
        db      "Con", 0
        AT      6, 50, A_DIM
        db      "Dex", 0
        mov     ax, [abil]
        mov     dx, (3 << 8) | 54
        call    vnum
        mov     ax, [abil+2]
        mov     dx, (4 << 8) | 54
        call    vnum
        mov     ax, [abil+4]
        mov     dx, (5 << 8) | 54
        call    vnum
        mov     ax, [abil+6]
        mov     dx, (6 << 8) | 54
        call    vnum
        cmp     word [sword], 0
        jne     .mg
        AT      8, 50, A_BR
        db      "Normal sword", 0
        jmp     .xp
.mg:    AT      8, 50, A_BR
        db      "Sword +", 0
        mov     ax, [sword]
        mov     dx, (8 << 8) | 57
        call    vnum
.xp:    AT      9, 50, A_DIM
        db      "Experience", 0
        mov     ax, [xp]
        mov     dx, (10 << 8) | 53
        call    vnum
        AT      11, 50, A_DIM
        db      "Treasure this trip", 0
        mov     ax, [gold]
        mov     dx, (12 << 8) | 53
        call    vnum
        mov     ax, [hits]
        test    ax, ax
        jns     .hp
        xor     ax, ax
.hp:    mov     dx, (13 << 8) | 51
        call    vnum
        AT      13, 54, A_DIM
        db      "hits left", 0
        AT      14, 50, A_DIM
        db      "M spells  ,", 0
        AT      15, 50, A_DIM
        db      "C spells  ,", 0
        mov     dx, (14 << 8) | 59
        mov     al, [mq1]
        call    vnum8
        mov     dl, 62
        mov     al, [mq2]
        call    vnum8
        mov     dx, (15 << 8) | 59
        mov     al, [cq1]
        call    vnum8
        mov     dl, 62
        mov     al, [cq2]
        call    vnum8
        call    show_effects            ; fixed: the spells now working
        ; the log
        mov     si, logbuf
        mov     dx, (19 << 8) | X0
        mov     ah, A_BR
        mov     cx, 4
.lg:    call    vstr
        add     si, LOGW
        inc     dh
        loop    .lg
        ret

; AX=row, CX=col of a cell, BH=gx, BL=gy (view grid position)
draw_cell:
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di
        mov     [dc_r], ax
        mov     [dc_gx], bh
        mov     [dc_gy], bl
        push    bx
        xor     bx, bx                  ; N
        call    edge_at
        call    seen
        pop     bx
        call    hedge
        mov     ax, [dc_r]
        push    bx
        mov     bx, 2                   ; S
        call    edge_at
        call    seen
        pop     bx
        inc     bl
        call    hedge
        dec     bl
        mov     ax, [dc_r]
        push    bx
        mov     bx, 3                   ; W
        call    edge_at
        call    seen
        pop     bx
        call    vedge
        mov     ax, [dc_r]
        push    bx
        mov     bx, 1                   ; E
        call    edge_at
        call    seen
        pop     bx
        inc     bh
        call    vedge
        dec     bh
        mov     ax, [dc_r]
.x:     pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

; [dgv] = 0/2 (N/S), [dgh] = 1/3 (E/W).  CF=1 if the diagonal cell can be
; seen through an open neighbour; then AX,CX = that cell.
diag:   push    bx
        push    si
        mov     ax, [pr]                ; via the N/S neighbour
        mov     cx, [pc]
        mov     bx, [dgv]
        call    edge_at
        call    seen
        test    al, al
        jnz     .b
        call    dv_row
        mov     bx, [dgh]
        call    edge_at
        call    seen
        test    al, al
        jz      .yes
.b:     mov     ax, [pr]                ; via the E/W neighbour
        mov     cx, [pc]
        mov     bx, [dgh]
        call    edge_at
        call    seen
        test    al, al
        jnz     .no
        mov     ax, [pr]
        call    dh_col
        mov     bx, [dgv]
        call    edge_at
        call    seen
        test    al, al
        jnz     .no
.yes:   mov     cx, [pc]
        call    dh_col
        call    dv_row
        pop     si
        pop     bx
        stc
        ret
.no:    pop     si
        pop     bx
        clc
        ret

dv_row: mov     ax, [pr]                ; AX = row of the N/S neighbour
        cmp     word [dgv], 0
        jne     .s
        dec     ax
        ret
.s:     inc     ax
        ret
dh_col: cmp     word [dgh], 1            ; CX = col of the E/W neighbour
        jne     .w
        inc     cx
        ret
.w:     dec     cx
        ret

;                 dv, dh, grid (bh=gx, bl=gy)
diagtab: dw      0, 3, 0000h
         dw      0, 1, 0200h
         dw      2, 1, 0202h
         dw      2, 3, 0002h

; grid point (BH=gx, BL=gy) -> DH=row, DL=col, SI = arms index
gpoint: push    ax
        mov     al, bl
        mov     ah, CELLH
        mul     ah
        add     al, Y0
        mov     dh, al
        mov     al, bh
        mov     ah, CELLW
        mul     ah
        add     al, X0
        mov     dl, al
        mov     al, bl
        shl     al, 1
        shl     al, 1
        add     al, bh
        xor     ah, ah
        mov     si, ax
        pop     ax
        ret

; horizontal side from grid point (BH,BL) to the right; AL = seen type
hedge:  push    ax
        push    cx
        push    dx
        push    si
        mov     cl, al
        call    gpoint
        test    cl, cl
        jz      .r
        cmp     cl, 4
        je      .exit
        or      byte [arms+si], 2
        or      byte [arms+si+1], 8
        mov     ah, A_BR
        inc     dl
        cmp     cl, 2
        je      .door
        cmp     cl, 3
        je      .sec
        mov     al, 0C4h
        mov     cx, CELLW-1
.l:     call    vput
        inc     dl
        loop    .l
        jmp     .r
.door:  mov     si, s_hdoor
        call    vstr
        jmp     .r
.sec:   mov     si, s_hsec
        call    vstr
        jmp     .r
.exit:  add     dl, 3
        mov     si, s_exit
        mov     ah, A_BR
        call    vstr
.r:     pop     si
        pop     dx
        pop     cx
        pop     ax
        ret

; vertical side from grid point (BH,BL) downward; AL = seen type
vedge:  push    ax
        push    cx
        push    dx
        push    si
        mov     cl, al
        call    gpoint
        test    cl, cl
        jz      .r
        or      byte [arms+si], 4
        or      byte [arms+si+4], 1
        mov     ah, A_BR
        inc     dh
        cmp     cl, 2
        je      .door
        cmp     cl, 3
        je      .sec
        mov     al, 0B3h
        mov     cx, CELLH-1
.l:     call    vput
        inc     dh
        loop    .l
        jmp     .r
.sec:   mov     al, 0B3h                ; wall, panel, wall
        call    vput
        inc     dh
        mov     al, 0CFh
        call    vput
        inc     dh
        mov     al, 0D0h
        call    vput
        inc     dh
        mov     al, 0B3h
        call    vput
        jmp     .r
.door:  mov     al, 0C1h                ; wall ends, gap, wall again
        call    vput
        add     dh, 3
        mov     al, 0C2h
        call    vput
.r:     pop     si
        pop     dx
        pop     cx
        pop     ax
        ret

draw_corners:
        xor     bx, bx
.l:     call    gpoint
        mov     al, [arms+si]
        test    al, al
        jz      .n
        push    bx
        mov     bl, al
        xor     bh, bh
        mov     al, [boxtab+bx]
        pop     bx
        mov     ah, A_BR
        call    vput
.n:     inc     bh
        cmp     bh, 4
        jb      .l
        xor     bh, bh
        inc     bl
        cmp     bl, 4
        jb      .l
        ret

boxtab: db      ' ', 0B3h, 0C4h, 0C0h, 0B3h, 0B3h, 0DAh, 0C3h
        db      0C4h, 0D9h, 0C4h, 0C1h, 0BFh, 0B4h, 0C2h, 0C5h
s_exit: db      " E X I T ", 0
s_hdoor: db     0C4h, 0C4h, 0C4h, 0B4h, "   ", 0C3h, 0C4h, 0C4h, 0C4h, 0
s_hsec: db      0C4h, 0C4h, 0C4h, 0C4h, 0D1h, 0D2h, 0D3h, 0C4h, 0C4h, 0C4h, 0C4h, 0

; ------------------------------------------------------- graph paper
map_mode:
        call    stamp
        mov     ax, [pr]
        mov     [cr], ax
        mov     ax, [pc]
        mov     [ccol], ax
        mov     ax, [pr]
        sub     ax, 4
        mov     [wr], ax
        call    fix_window
        mov     word [mmsg], 0
.loop:  call    draw_map
        mov     word [mmsg], 0
        call    getkey
        cmp     al, 27
        je      .out
        cmp     ah, 48h
        je      .u
        cmp     ah, 50h
        je      .d
        cmp     ah, 4Bh
        je      .l
        cmp     ah, 4Dh
        je      .r
        and     al, 0DFh
        cmp     al, 'M'
        je      .out
        cmp     al, 'N'
        jne     .loop
        call    note_edit
        jmp     .loop
.u:     cmp     word [cr], 0
        je      .loop
        dec     word [cr]
        jmp     .f
.d:     cmp     word [cr], NSIZE-1
        je      .loop
        inc     word [cr]
        jmp     .f
.l:     cmp     word [ccol], 0
        je      .loop
        dec     word [ccol]
        jmp     .loop
.r:     cmp     word [ccol], NSIZE-1
        je      .loop
        inc     word [ccol]
        jmp     .loop
.f:     call    fix_window
        jmp     .loop
.out:   call    cur_hide
        ret

; keep the cursor row inside the 10-row window
fix_window:
        mov     ax, [wr]
        mov     bx, [cr]
        cmp     bx, ax
        jge     .a
        mov     ax, bx
.a:     mov     cx, ax
        add     cx, 9
        cmp     bx, cx
        jle     .b
        mov     ax, bx
        sub     ax, 9
.b:     cmp     ax, 0
        jge     .c
        xor     ax, ax
.c:     cmp     ax, NSIZE-WROWS
        jle     .d
        mov     ax, NSIZE-WROWS
.d:     mov     [wr], ax
        ret

; copy what the player sees now onto the paper
stamp:
        mov     ax, [pr]
        mov     cx, [pc]
        call    stamp_cell
        xor     bx, bx
.l:     push    bx
        mov     ax, [pr]
        mov     cx, [pc]
        call    edge_at
        call    seen
        test    al, al
        jnz     .n
        mov     ax, [pr]
        cmp     bx, 0
        jne     .1
        dec     ax
        jmp     .s
.1:     cmp     bx, 2
        jne     .2
        inc     ax
        jmp     .s
.2:     cmp     bx, 1
        jne     .3
        inc     cx
        jmp     .s
.3:     dec     cx
.s:     call    stamp_cell
.n:     pop     bx
        inc     bx
        cmp     bx, 4
        jb      .l
        xor     di, di
.dg:    mov     ax, [diagtab+di]
        mov     [dgv], ax
        mov     ax, [diagtab+di+2]
        mov     [dgh], ax
        push    di
        call    diag
        jnc     .dn
        call    stamp_cell
.dn:    pop     di
        add     di, 6
        cmp     di, 24
        jb      .dg
        ret

; AX=row, CX=col: mark cell and its four sides as known
stamp_cell:
        push    bx
        call    cell_at
        mov     dl, [ctype+di]
        inc     dl
        mov     [kcell+di], dl
        xor     bx, bx
.l:     call    edge_at
        push    ax
        call    seen
        inc     al
        mov     [known+si], al
        pop     ax
        inc     bx
        cmp     bx, 4
        jb      .l
        pop     bx
        ret

draw_map:
        call    vclear
        AT      0, MX, A_BR
        db      "GRAPH PAPER", 0
        AT      0, MX+14, A_DIM
        db      "@ you   ", 7, " note", 0
        ; scroll marks
        cmp     word [wr], 0
        je      .s1
        mov     dx, (1 << 8) | (MX+2*NSIZE+2)
        mov     ax, (A_DIM << 8) | 18h
        call    vput
.s1:    cmp     word [wr], NSIZE-WROWS
        je      .s2
        mov     dx, (21 << 8) | (MX+2*NSIZE+2)
        mov     ax, (A_DIM << 8) | 19h
        call    vput
.s2:
        xor     bp, bp                  ; j = 0..10
.gl:    mov     ax, [wr]
        add     ax, bp
        mov     [mR], ax
        ; boundary line: screen row 1 + 2j
        mov     dx, bp
        shl     dl, 1
        inc     dl
        mov     dh, dl
        mov     dl, MX
        xor     cx, cx                  ; C = 0..NSIZE
.bl:    call    corner_char
        call    vput
        inc     dl
        cmp     cx, NSIZE
        je      .be
        ; horizontal side above cell (R,C)
        mov     ax, [mR]
        push    dx
        mov     dx, NSIZE
        mul     dx
        pop     dx
        add     ax, cx
        mov     si, ax
        mov     al, [known+si]
        call    hside_char
        call    vput
        inc     dl
        inc     cx
        jmp     .bl
.be:    cmp     bp, WROWS
        JF      e, .foot
        ; cell row: screen row 2 + 2j
        inc     dh
        mov     dl, MX
        xor     cx, cx
.cl:    ; vertical side left of (R,C)
        mov     ax, [mR]
        push    dx
        mov     dx, N1
        mul     dx
        pop     dx
        add     ax, cx
        add     ax, HVN
        mov     si, ax
        mov     al, [known+si]
        mov     ah, A_BR
        cmp     al, 2
        jne     .v1
        mov     al, 0B3h
        jmp     .v3
.v1:    cmp     al, 3
        jne     .v2
        mov     al, 0CBh
        jmp     .v3
.v2:    cmp     al, 4
        jne     .v2b
        mov     al, 0CEh
        jmp     .v3
.v2b:   mov     al, ' '
.v3:    call    vput
        inc     dl
        cmp     cx, NSIZE
        je      .ce
        call    interior_char
        call    vput
        inc     dl
        inc     cx
        jmp     .cl
.ce:    inc     bp
        jmp     .gl
.foot:
        mov     dx, (22 << 8) | MX
        mov     ax, (A_DIM << 8) | 0C4h
        mov     cx, 2*NSIZE+1
.fl:    call    vput
        inc     dl
        loop    .fl
        mov     si, [mmsg]
        test    si, si
        jnz     .fm
        call    cur_note
        jz      .nn
        AT      23, MX, A_DIM
        db      "Note:", 0
        mov     dx, (23 << 8) | (MX+6)
        mov     ah, A_BR
        call    vstr
        jmp     .help
.nn:    jmp     .help
.fm:    mov     dx, (23 << 8) | MX
        mov     ah, A_BR
        call    vstr
.help:  AT      24, MX, A_DIM
        db      "N = write a note      M = back", 0
        ; hardware cursor on the cell under the cursor
        mov     ax, [cr]
        sub     ax, [wr]
        shl     al, 1
        add     al, 2
        mov     dh, al
        mov     ax, [ccol]
        shl     al, 1
        add     al, MX+1
        mov     dl, al
        call    cur_show
        ret

; DH,DL kept; CX = C, [mR] = R  ->  AX = char+attr for the grid point
corner_char:
        push    bx
        push    si
        xor     bl, bl
        mov     ax, [mR]
        test    ax, ax                  ; up arm: vertical side of (R-1,C)
        jz      .nu
        dec     ax
        call    vidx
        call    is_line
        jz      .nu
        or      bl, 1
.nu:    mov     ax, [mR]
        cmp     ax, NSIZE                  ; down arm: vertical side of (R,C)
        je      .nd
        call    vidx
        call    is_line
        jz      .nd
        or      bl, 4
.nd:    jcxz    .nl                     ; left arm: horizontal side of (R,C-1)
        mov     ax, [mR]
        dec     cx
        call    hidx
        inc     cx
        call    is_line
        jz      .nl
        or      bl, 8
.nl:    cmp     cx, NSIZE                  ; right arm
        je      .nr
        mov     ax, [mR]
        call    hidx
        call    is_line
        jz      .nr
        or      bl, 2
.nr:    test    bl, bl
        jnz     .box
        mov     ax, (A_DIM << 8) | 0FAh ; plain graph paper dot
        jmp     .r
.box:   xor     bh, bh
        mov     al, [boxtab+bx]
        mov     ah, A_BR
.r:     pop     si
        pop     bx
        ret

vidx:   push    dx                      ; AX=row, CX=col -> SI vertical side
        mov     dx, N1
        mul     dx
        add     ax, cx
        add     ax, HVN
        mov     si, ax
        pop     dx
        ret
hidx:   push    dx                      ; AX=row, CX=col -> SI horizontal side
        mov     dx, NSIZE
        mul     dx
        add     ax, cx
        mov     si, ax
        pop     dx
        ret
is_line:                                ; NZ if known side is wall or door
        mov     al, [known+si]
        cmp     al, 2
        jb      .n
        cmp     al, 4
        jbe     .y
.n:     cmp     al, al                  ; ZF=1
        ret
.y:     or      al, al                  ; ZF=0
        ret

; AL = known value of a horizontal side -> AX char+attr
hside_char:
        mov     ah, A_BR
        cmp     al, 2
        jne     .1
        mov     al, 0C4h
        ret
.1:     cmp     al, 3
        jne     .2
        mov     al, 0CAh
        ret
.2:     cmp     al, 4
        jne     .2b
        mov     al, 0CCh
        ret
.2b:    cmp     al, 5
        jne     .3
        mov     al, 'E'
        ret
.3:     mov     al, ' '
        ret

; [mR], CX -> AX char+attr for the inside of a cell
interior_char:
        push    di
        mov     ax, [mR]
        cmp     ax, [pr]
        jne     .np
        cmp     cx, [pc]
        jne     .np
        mov     ax, (A_BR << 8) | '@'
        jmp     .r
.np:    call    cell_at
        cmp     byte [mcell+di], 0
        je      .nm
        mov     ax, (A_BR << 8) | 7
        jmp     .r
.nm:    mov     ax, (A_BR << 8) | ' '
.r:     pop     di
        ret

; note under the cursor -> ZF=0 and SI = text if there is one
cur_note:
        push    ax
        push    cx
        push    di
        mov     ax, [cr]
        mov     cx, [ccol]
        call    cell_at
        mov     al, [mcell+di]
        test    al, al
        jz      .r
        call    note_ptr
        or      al, al
.r:     pop     di
        pop     cx
        pop     ax
        ret

note_ptr:                               ; AL = note number 1..50 -> SI
        push    ax
        push    cx
        dec     al
        mov     cl, NOTELEN+2
        mul     cl
        add     ax, notes
        mov     si, ax
        pop     cx
        pop     ax
        ret

; write / change / erase the note under the cursor
note_edit:
        mov     ax, [cr]
        mov     cx, [ccol]
        call    cell_at
        mov     [ncell], di
        mov     al, [mcell+di]
        test    al, al
        jnz     .have
        mov     al, 1                   ; find a free slot
.f:     call    note_ptr
        cmp     byte [si], 0
        je      .have
        inc     al
        cmp     al, NOTES
        jbe     .f
        mov     word [mmsg], m_full
        ret
.have:  mov     [nslot], al
        call    note_ptr
        mov     di, nbuf                ; edit a copy
        xor     bx, bx
.cp:    mov     al, [si+bx]
        mov     [di+bx], al
        test    al, al
        jz      .cpe
        inc     bx
        jmp     .cp
.cpe:   ; bx = length
.ed:    ; draw the edit line
        mov     dx, (23 << 8) | MX
        mov     ax, (A_BR << 8) | ' '
        mov     cx, 80-MX
.cl:    call    vput
        inc     dl
        loop    .cl
        AT      23, MX, A_DIM
        db      "Note>", 0
        mov     si, nbuf
        mov     dx, (23 << 8) | (MX+6)
        mov     ah, A_BR
        call    vstr
        AT      24, MX, A_DIM
        db      "Enter = save      Esc = cancel                          ", 0
        mov     dl, bl
        add     dl, MX+6
        mov     dh, 23
        call    cur_show
        call    getkey
        cmp     al, 27
        je      .x
        cmp     al, 13
        je      .ok
        cmp     al, 8
        je      .bs
        cmp     al, ' '
        jb      .ed
        cmp     al, '~'
        ja      .ed
        cmp     bx, NOTELEN
        jae     .ed
        mov     [nbuf+bx], al
        inc     bx
        mov     byte [nbuf+bx], 0
        jmp     .ed
.bs:    test    bx, bx
        jz      .ed
        dec     bx
        mov     byte [nbuf+bx], 0
        jmp     .ed
.ok:    mov     al, [nslot]
        call    note_ptr
        mov     di, [ncell]
        test    bx, bx
        jz      .erase
        xor     bx, bx
.sv:    mov     al, [nbuf+bx]
        mov     [si+bx], al
        inc     bx
        test    al, al
        jnz     .sv
        mov     al, [nslot]
        mov     [mcell+di], al
        ret
.erase: mov     byte [si], 0
        mov     byte [mcell+di], 0
.x:     ret

; ------------------------------------------------------------- screen
vnum8:  push    ax                      ; AL unsigned at DH,DL
        xor     ah, ah
        call    vnum
        pop     ax
        ret

; the lasting spells now working, on row 2 of the panel
show_effects:
        mov     dx, (2 << 8) | 48
        mov     ah, A_DIM
        cmp     byte [clight], 0
        je      .l
        mov     si, e_slight
        call    vstr
        add     dl, 7
        jmp     .e
.l:     mov     bx, [t_light]
        cmp     bx, [quarters]
        jbe     .e
        mov     si, e_light
        call    vstr
        add     dl, 6
.e:     mov     bx, [t_esp]
        cmp     bx, [quarters]
        jbe     .s
        mov     si, e_esp
        call    vstr
        add     dl, 4
.s:     mov     bx, [t_speed]
        cmp     bx, [quarters]
        jbe     .d
        mov     si, e_speed
        call    vstr
        add     dl, 6
.d:     mov     bx, [t_detect]
        cmp     bx, [quarters]
        jbe     .w
        mov     si, e_sense
        call    vstr
        add     dl, 6
.w:     mov     bx, [t_prot]
        cmp     bx, [quarters]
        jbe     .r
        mov     si, e_ward
        call    vstr
.r:     ret
e_slight: db    "LIGHT+", 0
e_light:  db    "LIGHT", 0
e_esp:    db    "ESP", 0
e_speed:  db    "SPEED", 0
e_sense:  db    "SENSE", 0
e_ward:   db    "WARD", 0

vclear: push    ax
        push    cx
        push    di
        xor     di, di
        mov     ax, (A_BR << 8) | ' '
        mov     cx, 2000
        rep     stosw
        pop     di
        pop     cx
        pop     ax
        ret

vput:   push    ax                      ; AX = attr:char at DH,DL
        push    di
        push    ax
        mov     al, dh
        mov     ah, 80
        mul     ah
        add     al, dl
        adc     ah, 0
        shl     ax, 1
        mov     di, ax
        pop     ax
        mov     [es:di], ax
        pop     di
        pop     ax
        ret

vstr:   push    ax                      ; SI string, DH,DL, AH attr
        push    dx
        push    si
.l:     lodsb
        test    al, al
        jz      .e
        call    vput
        inc     dl
        jmp     .l
.e:     pop     si
        pop     dx
        pop     ax
        ret

vstr_inl:                               ; string follows the call
        push    bp
        mov     bp, sp
        push    si
        mov     si, [bp+2]
        call    vstr
.f:     lodsb
        test    al, al
        jnz     .f
        mov     [bp+2], si
        pop     si
        pop     bp
        ret

vnum:   push    ax                      ; AX unsigned at DH,DL (bright)
        push    bx
        push    dx
        push    si
        mov     si, numend
        mov     byte [si], 0
        mov     bx, 10
        push    dx
.l:     xor     dx, dx
        div     bx
        add     dl, '0'
        dec     si
        mov     [si], dl
        test    ax, ax
        jnz     .l
        pop     dx
        mov     ah, A_BR
        call    vstr
        pop     si
        pop     dx
        pop     bx
        pop     ax
        ret

cur_hide:
        push    ax
        push    cx
        mov     ah, 1
        mov     cx, 2000h
        int     10h
        pop     cx
        pop     ax
        ret

cur_show:                               ; at DH,DL
        push    ax
        push    bx
        push    cx
        push    dx
        mov     ah, 2
        xor     bh, bh
        int     10h
        mov     ah, 1
        mov     cx, 0607h
        int     10h
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

getkey: xor     ah, ah
        int     16h
        ret

memclr: push    ax                      ; DI, CX (in DS)
        xor     al, al
.l:     mov     [di], al
        inc     di
        loop    .l
        pop     ax
        ret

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

; ---------------------------------------------------------- palette
save_dac:
        mov     dx, 3C7h
        xor     al, al
        out     dx, al
        mov     dx, 3C9h
        mov     di, dac_save
        mov     cx, 9
.l:     in      al, dx
        mov     [di], al
        inc     di
        loop    .l
        ret

load_dac:                               ; SI -> DAC 0, 1, 2
        mov     dx, 3C8h
        xor     al, al
        out     dx, al
        inc     dx
        mov     cx, 9
.l:     lodsb
        out     dx, al
        loop    .l
        ret

new_dac: db     00h, 00h, 00h           ; 0: black
         db     3Fh, 26h, 06h           ; 1: plasma orange
         db     1Eh, 11h, 03h           ; 2: dim orange

; ---------------------------------------------------------- messages
m_full:   db    "Your paper has no room for more notes.", 0

; ------------------------------------------------------- game tables
RETIRE  equ     10000
xpmul:  db      2, 1, 1, 2, 3           ; experience factor per kind
lvtab:  dw      0, 300, 900, 2000, 4000, 7000
mnames: dw      n00, n01, n02, n03, n04, n05
        dw      n10, n11, n12, n13, n14, n15
        dw      n20, n21, n22, n23, n24, n25
        dw      n30, n31, n32, n33, n34, n35
        dw      n40, n41, n42, n43, n44, n45
n00:    db      "BANDIT", 0
n01:    db      "THUG", 0
n02:    db      "SWORDSMAN", 0
n03:    db      "DARK KNIGHT", 0
n04:    db      "WARLOCK", 0
n05:    db      "WARLORD", 0
n10:    db      "GOBLIN", 0
n11:    db      "ORC", 0
n12:    db      "HOBGOBLIN", 0
n13:    db      "OGRE", 0
n14:    db      "TROLL", 0
n15:    db      "HILL GIANT", 0
n20:    db      "GIANT RAT", 0
n21:    db      "WILD DOG", 0
n22:    db      "BOAR", 0
n23:    db      "GIANT SPIDER", 0
n24:    db      "CAVE BEAR", 0
n25:    db      "SCORPION", 0
n30:    db      "SKELETON", 0
n31:    db      "ZOMBIE", 0
n32:    db      "GHOUL", 0
n33:    db      "WIGHT", 0
n34:    db      "WRAITH", 0
n35:    db      "VAMPIRE", 0
n40:    db      "HARPY", 0
n41:    db      "GARGOYLE", 0
n42:    db      "GRIFFIN", 0
n43:    db      "MANTICORE", 0
n44:    db      "WYVERN", 0
n45:    db      "DRAGON", 0

; -------------------------------------------- pictures (original art)
NGLYPH  equ     14
mglyphs:                                ; monster pictures, then the chest
%include "art/monsters.inc"
glyphs:     ; C6..C9 warrior, CA/CB doors on paper, CC/CE secret doors on paper,
            ; CF/D0 secret door (side wall), D1..D3 secret door (top/bottom wall)
%include "art/glyphs.inc"

; ------------------------------------------------------- the dungeon
edges:  incbin  "dmap.bin", 0, NEDGE
ctype:  incbin  "dmap.bin", NEDGE, NCELL

; ============================================================== data
        align   2
bss_start:
        absolute bss_start
seed    resw    2
pr      resw    1
pc      resw    1
quarters resw   1
abil    resw    4               ; str, int, con, dex
plev    resw    1
xp      resw    1
gold    resw    1               ; treasure carried this trip
sword   resw    1
hits    resw    1
hmax    resw    1
mcat    resw    1
mlev    resw    1
mhits   resw    1
mxp     resw    1
mname   resw    1
need    resw    1
rollv   resw    1
tval    resw    1
wand_next resw  1
lp      resw    1
mon_on  resb    1
chest_on resb   1
enc_room resb   1
        resb    1
logbuf  resb    4*LOGW
mq1     resb    1               ; spells left this trip (keep the 4 together)
mq2     resb    1
cq1     resb    1
cq2     resb    1
t_light resw    1               ; lasting spells: end time in quarter turns
t_esp   resw    1
t_speed resw    1
t_detect resw   1
t_prot  resw    1
snum    resw    1
clight  resb    1
pray    resb    1
incombat resb   1
cres    resb    1
skind   resb    1
pname   resb    14
dgv     resw    1
dgh     resw    1
mmsg    resw    1
cr      resw    1
ccol    resw    1
wr      resw    1
mR      resw    1
ncell   resw    1
dc_r    resw    1
dc_gx   resb    1               ; dc_gx,dc_gy read together as a word
dc_gy   resb    1
nslot   resb    1
        resb    1
arms    resb    16
det     resb    NEDGE
known   resb    NEDGE
kcell   resb    NCELL
mcell   resb    NCELL
notes   resb    NOTES*(NOTELEN+2)
nbuf    resb    NOTELEN+2
numbuf  resb    6
numend  resb    1
dac_save resb   9
bss_end:
