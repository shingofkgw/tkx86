; =============================================================================
; TKx86 ver.1 installer image (tkx86set.img): inst.bin (64 sectors) + tkx86.img (26,112 sectors)
; Build : nasm -f bin tkx86_inst.asm -o inst.bin
;         nasm -f bin tkx86_setup.asm -o tkx86set.img
; It goes into tkx86_setup.iso as TKX86SET.IMG (tkx86_iso.asm); MEMDISK boots it from there.
; =============================================================================
    incbin "inst.bin"
    times 64 * 512 - ($ - $$) db 0      ; (an error here: inst.bin is larger than 64 sectors)
    incbin "tkx86.img"
    times (64 + 512 + 100 * 256) * 512 - ($ - $$) db 0  ; (an error here: tkx86.img is too large)
