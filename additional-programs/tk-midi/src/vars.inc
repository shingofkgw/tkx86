; vars.inc - variables
MAXTM   equ 200
        align 4
master  dd 140                  ; /256
        section .bss
        alignb 4
bss0:
; ---- windows, drawers, packing
fbuf    resb 48                 ; a file: cluster, size, name
fsel    resb 1
ftop    resb 1
win     resb 1
wback   resb 1
wsrc    resb 1
wi      resb 1
wt      resb 1
wl      resb 1
wb      resb 1
wr_     resb 1
ww      resw 1
wmsg    resw 1
ncol    resw 1
lreq    resb 1
after   resb 1                  ; when it is saved: 1 back to TKx86, 2 open another
qsel    resb 1
odrw    resb 1                  ; the drawer of this song (0FFh: none)
wtick   resw 1
wnote   resw 1
snr     resb 1
snc     resb 1
snold   resb 1
c_ovr   resb 16
; ---- edit mode
edit    resb 1
egrab   resb 1
ekey    resb 1                  ; the + : key on the screen
ekk     resb 1
emod    resb 1                  ; 1 = changed since it was saved
vman    resb 1                  ; 1 = the rows were moved by hand
rlo_    resb 1
rhi_    resb 1
        alignb 4
g0      resd 1
g1      resd 1
go0     resd 1
go1     resd 1
goff    resd 1
u0      resd 4
u4      resd 1
ec_     resd 1
ehov    resw 1
ucount  resw 1
rcount  resw 1
upos    resw 1
hdok    resb 1
song_   resb 1                  ; 1 = there is a song
cab     resb 1
csel    resb 1
dkind   resb 10
dname   resb 130
sname   resb 14
        alignb 4
dlba    resw 1
nsec    resw 1
pt      resd 1
mdst    resd 1
msrc    resd 16
mt      resd 16
mrem    resw 16
nct     resw 16
mtot    resw 1
rp      resw 1
rlen    resw 1
outp    resw 1
ipos    resw 1
flagp   resw 1
best    resw 1
boff    resw 1
lmax    resw 1
pq      resw 1
pvs     resb 1
pk      resb 1
pch     resb 1
rovf    resb 1
fbit    resb 1
chain   resb 1
ptier   resb 1
        alignb 4
mix     resd BLK*2
vox     resb NVOX*VX_size
base_   resd 1
dl_     resd 1
dr_     resd 1
gp      resd 1
flen    resd 1
fpos    resd 1
blocks  resd 1
clips   resd 1
wpos    resw 1
late    resw 1
steal   resw 1
lastt   resw 1
nvoices resb 1
noext   resb 1
song    resb 1
spk     resb 1                  ; 1 = PC speaker
        alignb 4
; ---- all of one song (cleared by import)
sv0:
nn      resw 1                  ; notes, controls, tempos, time signatures, tracks of the file
nc      resw 1
ntm     resw 1
nts     resw 1
ntrk    resw 1
divi    resw 1                  ; ticks of a quarter
nbar    resw 1
trunc   resb 1
        resb 1
itick   resd 1
tend    resd 1
msend   resd 1
tm      resb MAXTM*12           ; tick, microseconds of a quarter, ms up to here
ts      resb 32*12              ; tick, ticks of a bar, number of its first bar, chords in a bar
c_vol   resb 16
c_exp   resb 16
c_pan   resb 16
c_prog  resb 16
c_show  resb 16
c_ped   resb 16
c_brng  resb 16
c_rpn   resb 16
c_seen  resb 16
c_first resb 16
c_lvl   resb 16
m_vol   resb 16
m_on    resb 16
c_isdr  resb 16
c_base  resb 16
c_bend  resw 16
c_gain  resw 16
c_cnt   resw 16
lastv   resw 128
list    resb 16
nlist   resb 1
        alignb 4
t_ptr   resd MAXTRK
t_next  resd MAXTRK
t_end   resd MAXTRK
t_run   resd MAXTRK
sv1:
; ---- playing
curt    resd 1                  ; tick made now, fraction
tstep   resd 1
teff    resd 1
usq     resd 1
rlow    resd 1
curf    resw 1
speed   resw 1
keyofs  resw 1
pn      resw 1                  ; next note, next control
pc_     resw 1
nact    resw 1
act     resb MAXACT*8           ; sounding notes: end tick, key, velocity, channel
tlog    resd 256                ; the tick of each block
wclk    resw 1
qr      resw 1
qw      resw 1
ready   resw 1
lastf   resw 1
rbest   resw 1
rare    resw 1
m_fac   resw 16
nsave   resw 1
playing resb 1
rev     resb 1
gvol    resb 1
force   resb 1
leave_  resb 1
dirty   resb 1
pvcnt   resb 1
pvch    resb 1
pvkey   resb 1
shl_    resb 1
pit3    resb 1
spkch   resb 1
spkgap  resb 1
        alignb 4
pita    resd 1
pitl    resw 1
spkdiv  resw 1
rpt     resw 1
rptt    resw 1
rptk    resw 1
rptm    resw 1
; ---- pictures
scr     resb 1                  ; 0 player 1 editor
foc     resb 1
lastl   resb 1
lastr   resb 1
sel     resb 1
top     resb 1
slot    resb 1
isel    resb 1
trow    resb 1
rnow    resb 1
pass    resb 1
grp     resb 16
padlit  resb 10
kcol    resb 62
        alignb 4
kon     resb 2048
; ---- piano roll
vnow    resd 1
vfirst  resd 1
vendt   resd 1
bt0     resd 1
btl     resd 1
bth     resw 1
bcol    resw 1
vbar    resw 1
vfbar   resw 1
ku0     resw 1
kl0     resw 1
ech     resb 1
solo    resb 1
vtop    resb 1
ltr_    resb 1
vr      resb 1
ku      resb 1
tu      resb 1
tlo_    resb 1
ch0     resb 1
ch1     resb 1
chnow   resb 1
item    resb 1
bdir    resb 1
mods    resb 1
ctl_    resb 1
mbg     resb 1
nmel    resb 1
nscr    resb 1
nslot   resb 1
        alignb 4
rowb    resb 4*VW
barcol  resb 76
; ---- score
        alignb 4
pcs     resd 12
kbst    resd 1
sbt     resd 1
sbl     resd 1
bs0     resd 1
bl0     resd 1
pat     resb 16
olen_   resb 0
ocnt    resb 32                 ; per 16th: how many keys, which, how long
opit    resb 256
olen    resd 32
amem    resb 96
evl     resb 41*4               ; time, length, place, ties
stl     resb 41*10
stv     resb 32*8
cstv    resb 8
eys     resw 8
pgno    resw 2
sbar    resw 1
want    resw 1
spage   resw 1
bpage   resw 1
topd    resw 1
bx0     resw 1
n16     resw 1
ex      resw 1
epit    resw 1
ymin    resw 1
ymax    resw 1
elast   resw 1
eq      resw 1
edx_    resw 1
ste     resw 1
bend_   resw 1
bx1     resw 1
bx2     resw 1
cdst    resw 1
fbest   resw 1
nev     resb 2
kalt    resb 7
ksig    resb 1
nsig    resb 1
ktry    resb 1
xbar    resb 1
bw_     resb 1
nstv    resb 1
cur     resb 1
havg    resb 1
hlo     resb 1
hhi     resb 1
stop_   resb 1
shown   resb 1
flipq   resb 1
bbuf    resb 1
bstep   resb 1
bslot   resb 1
bk      resb 1
nn_     resb 1
nstem   resb 1
en      resb 1
et0     resb 1
etie    resb 1
ecnt    resb 1
eup     resb 1
e2nd    resb 1
bup     resb 1
bcnt    resb 1
inkf    resb 1
cr_     resb 1
cc_     resb 1
hx      resb 1
tfull   resb 1
popc    resb 256
dpage   resw 2
tuse    resb 160
tst     resb 160
wide8   resb 1
; ---- chords
        alignb 4
cha     resd 1
chb     resd 1
chmin   resd 1
chsum   resd 1
chlow   resd 1
chbest  resw 1
chbass  resb 1
        alignb 4
chw     resd 12
chk     resd 128
chc     resb 2048
bss1:
        section .text
bssend  equ bss1-bss0
