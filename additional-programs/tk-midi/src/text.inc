; text.inc
t_title db 'TK-MIDI ver.1',0
t_ok    db 'OK',0
t_kb    db '00000 KB',0
t_snd   db 'Preparing the sound ...',0
t_any   db 'Press any key.',0
t_blank times 70 db ' '
        db 0
t_name  times 44 db 0
t_ch    db '01 ',0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
t_drums db 'Drums',0,0,0,0,0,0,0,0,0
t_now   db '00:00 / 00:00',0,0,0
t_bar   db 'BAR 000 / 000',0
t_num   db 0,0,0,0,0,0,0,0
t_chd   times 12 db 0
t_bpm   db 0Dh,'=000',0
t_key   db 'KEY',0
t_tempo db 'TEMPO',0
t_volume db 'VOLUME',0
t_esc   db '[Esc] Back to TKx86',0
e_cpu   db 'A 386 or later is needed.',0
e_mem   db 'There is not enough memory.',0
e_xms   db 'At least 2 MB of memory is needed.',0
e_usb   db 'No USB memory',0,'Plug it in and restart the PC',0
e_mid   db 'No .mid file',0,'Put it in the top folder of the USB',0
e_drw   db 'Drawer not readable',0,'Try another drawer',0
e_wr    db 'Not saved',0,'Try another drawer',0
e_fit   db 'Song too big for a drawer',0,'Delete some notes and try again',0
e_many  db 'Too many notes',0,'The end of the song was cut off',0
e_big   db 'File too big',0,'Choose one up to 256 KB',0
e_read  db 'USB not readable',0,'Try another USB memory',0
e_bad   db 'Not a good .mid file',0,'Try another file',0
t_pads  db 'Kick SnareRim  Clap HiHatOpen Tom  CrashRide Etc  '
; the panels
t_tk    db '[TK-MIDI ver.1]',0
t_prog  db 'PROGRESS',0
t_rev   db 'REVERSE',0
s_first db 89h,11h,0
s_play  db ' ',10h,0
s_pause db 3,3,0
s_rew   db 11h,11h,0
s_ff    db ' ',10h,10h,0
s_last  db 10h,7Bh,0
s_fwd   db '>>',0
s_back  db '<<',0
k_space db '[Space]',0
k_shift db '[Shift]',0
k_enter db '[Enter]',0
k_left  db '[',1Bh,']',0
k_right db '[',1Ah,']',0
k_alt   db '[Alt]',0
k_tab   db '[Tab]',0
s_tab   db 86h,87h,0Dh,0
k_f1    db '[F1] Main',0
k_f2    db '[F2] Roll',0
k_f3    db '[F3] Score',0
k_f8    db '[F8]',0
s_hd    db 'HD',0
s_pc    db 'PC',0
k_f9    db '[F9] Load',0
k_f10   db '[F10] Save',0
k_trk   db '[Space] On/Off  [Ctrl]+',1Bh,1Ah,' Volume',0
k_lr    db ' [',1Bh,'][',1Ah,'] ',0
k_ent   db '[Enter]',0
k_esc   db '[Esc]',0
