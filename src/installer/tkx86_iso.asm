; =============================================================================
; TKx86 ver.1 installer CD image (tkx86_setup.iso): ISO 9660 + El Torito (no emulation), not hybrid.
; Build : nasm -f bin tkx86_iso.asm -o tkx86_setup.iso
; Needs : isolinux.bin ldlinux.c32 memdisk (Syslinux 6.04, GPL v2), isolinux.cfg, tkx86set.img
;         in this folder.
; Use   : Rufus, ISO mode (it copies the files to a FAT32 USB and puts Syslinux on it),
;         a CD-R, or QEMU (-cdrom).
; Boot  : isolinux.bin -> isolinux.cfg -> memdisk + tkx86set.img (in memory, as a hard disk) -> installer
; Files :  /ISOLINUX/ISOLINUX.BIN  ISOLINUX.CFG  LDLINUX.C32  MEMDISK
;          /TKX86SET.IMG
; 2048-byte sectors: 16 volume, 17 El Torito, 18 end, 19-20 path tables, 21-22 folders, 23 boot
; catalog, then the files. Every LBA and size below is worked out by nasm from the labels.
; =============================================================================

ISO_CSUM        equ 0xB873658A  ; isolinux.bin: 32-bit sum of the words from byte 64 to the end.
                                ;   (Only for this isolinux.bin: a new one needs a new sum.)

%define LBA(x)  (((x) - $$) / 2048)

%macro B16 1                    ; both-endian 16 bits
    dw %1
    db ((%1) >> 8) & 0xFF, (%1) & 0xFF
%endmacro

%macro B32 1                    ; both-endian 32 bits
    dd %1
    db ((%1) >> 24) & 0xFF, ((%1) >> 16) & 0xFF, ((%1) >> 8) & 0xFF, (%1) & 0xFF
%endmacro

%macro BE32 1                   ; big-endian 32 bits
    db ((%1) >> 24) & 0xFF, ((%1) >> 16) & 0xFF, ((%1) >> 8) & 0xFF, (%1) & 0xFF
%endmacro

%macro SECTOR_END 0             ; fill up to the next 2048-byte sector
    times (2048 - (($ - $$) % 2048)) % 2048 db 0
%endmacro

%macro STR 2                    ; text, length: padded with spaces
%%s: db %1
    times %2 - ($ - %%s) db ' '
%endmacro

%macro DREC 4                   ; a folder entry: start label, end label, flags (2 = folder), name
%%s:
    db %%e - %%s, 0
    B32 LBA(%1)
    B32 %2 - %1
    db 126, 11, 27, 0, 0, 0, 0  ; 2026-11-27 00:00:00 UTC
    db %3, 0, 0
    B16 1
    db %%ne - %%nb
%%nb:
    db %4
%%ne:
    times (%%ne - %%s) & 1 db 0 ; even length
%%e:
%endmacro

; ---- 0-15: system area (unused)
    times 16 * 2048 db 0

; ---- 16: primary volume descriptor
pvd:
    db 1, "CD001", 1, 0
    STR "", 32                  ; system
    STR "TKX86", 32             ; volume name (Rufus uses it for the USB name)
    times 8 db 0
    B32 LBA(iso_end)            ; sectors in all
    times 32 db 0
    B16 1                       ; volume set size
    B16 1                       ; volume number
    B16 2048                    ; sector size
    B32 path_l_end - path_l     ; path table size
    dd LBA(path_l)
    dd 0
    BE32 LBA(path_m)
    dd 0
    DREC root, root_end, 2, 0   ; the top folder
    STR "", 128                 ; volume set
    STR "", 128                 ; publisher
    STR "", 128                 ; preparer
    STR "TKX86", 128            ; application
    STR "", 37
    STR "", 37
    STR "", 37
    db "2026112700000000", 0    ; created
    db "2026112700000000", 0    ; modified
    db "0000000000000000", 0
    db "0000000000000000", 0
    db 1, 0
    SECTOR_END

; ---- 17: El Torito boot record
    db 0, "CD001", 1
et_id: db "EL TORITO SPECIFICATION"
    times 32 - ($ - et_id) db 0
    times 32 db 0
    dd LBA(catalog)
    SECTOR_END

; ---- 18: end of the descriptors
    db 255, "CD001", 1
    SECTOR_END

; ---- 19, 20: path tables (the top folder, ISOLINUX)
path_l:
    db 1, 0
    dd LBA(root)
    dw 1
    db 0, 0
    db 8, 0
    dd LBA(isodir)
    dw 1
    db "ISOLINUX"
path_l_end:
    SECTOR_END
path_m:
    db 1, 0
    BE32 LBA(root)
    db 0, 1
    db 0, 0
    db 8, 0
    BE32 LBA(isodir)
    db 0, 1
    db "ISOLINUX"
    SECTOR_END

; ---- 21: the top folder
root:
    DREC root, root_end, 2, 0
    DREC root, root_end, 2, 1
    DREC isodir, isodir_end, 2, "ISOLINUX"
    DREC f_img, f_img_end, 0, "TKX86SET.IMG;1"
    SECTOR_END
root_end:

; ---- 22: /ISOLINUX
isodir:
    DREC isodir, isodir_end, 2, 0
    DREC root, root_end, 2, 1
    DREC f_isob, f_isob_end, 0, "ISOLINUX.BIN;1"
    DREC f_cfg, f_cfg_end, 0, "ISOLINUX.CFG;1"
    DREC f_ldl, f_ldl_end, 0, "LDLINUX.C32;1"
    DREC f_mem, f_mem_end, 0, "MEMDISK.;1"
    SECTOR_END
isodir_end:

; ---- 23: boot catalog
catalog:
    db 1, 0                     ; validation entry: x86
    dw 0
    times 24 db 0
    dw 0x55AA                   ; (the 16 words add up to 0)
    db 0x55, 0xAA
    db 0x88, 0                  ; default entry: bootable, no emulation
    dw 0                        ; load segment 07C0h
    db 0, 0
    dw 4                        ; 4 x 512 bytes are loaded first
    dd LBA(f_isob)
    times 20 db 0
    SECTOR_END

; ---- the files
f_isob:                         ; isolinux.bin with its boot information table (bytes 8-63)
    incbin "isolinux.bin", 0, 8
    dd 16                       ; the volume descriptor
    dd LBA(f_isob)
    dd f_isob_end - f_isob
    dd ISO_CSUM
    times 40 db 0
    incbin "isolinux.bin", 64
f_isob_end:
    SECTOR_END
f_cfg:
    incbin "isolinux.cfg"
f_cfg_end:
    SECTOR_END
f_ldl:
    incbin "ldlinux.c32"
f_ldl_end:
    SECTOR_END
f_mem:
    incbin "memdisk"
f_mem_end:
    SECTOR_END
f_img:
    incbin "tkx86set.img"
f_img_end:
    SECTOR_END
iso_end:
