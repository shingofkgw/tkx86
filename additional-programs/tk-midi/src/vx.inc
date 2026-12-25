        struc VX
.on     resb 1                  ; 0 free, 1 attack, 2 decay / sustain, 3 release
.ch     resb 1
.key    resb 1
.held   resb 1                  ; key up, but the pedal holds it
.kind   resb 1                  ; 0 wave, 1 / 2 noise
.drum   resb 1
.gain   resw 1                  ; 14 bits: velocity x sound
.base   resd 1                  ; wave: first word, noise: first byte
.phase  resd 1
.inc    resd 1
.floor  resd 1
.sweep  resw 1
.dec    resw 1
.env    resd 1                  ; 0 - 1000000h
.att    resd 1
.sus    resd 1
.rel    resw 1
        resw 1
.curl   resd 1
.curr   resd 1
.age    resd 1
        endstruc

