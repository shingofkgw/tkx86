# Building TKx86

This is for people who make `tkx86_setup.iso` from the source.
To use TKx86, the .iso in Releases is enough (see the [Manual](manual.md)).

## The folders in `src/`

- `os/`: TKx86 itself (`tkx86.asm`)
- `installer/`: the installer and the .iso
- `disk/`: the disk image that the installer writes (`tkx86_disk.asm`),
  with what goes into Cabinet 0 (ReadMe, Manual, the 2 sample pictures)
- `programs/`: the programs in the drawers
  - `sample_programs/`: Sample P1-P3 (Cabinet 0)
  - `external/`: OXO, P●ng, Dash World, Kungfu, Space Battle,
    SPACWR, THE DUNGEON, PINBALL (Cabinet 1);
    Picture Viewer (`pv/`), BALUS, Drawer to USB (Cabinet 4)
  - `internal/`: Clock, Calc, Matrix, Block, Pacpac (Cabinet 2)
  - `basic/`: the BASIC programs (Cabinet 3)

`tkx86_disk.asm` decides which program goes into which drawer.
Change it to choose your own programs.

## What you need

- NASM
- Three files of Syslinux 6.04: `isolinux.bin`, `ldlinux.c32`, `memdisk`.
  Put them in `src/syslinux/`. See [SYSLINUX.txt](../SYSLINUX.txt) for where to get them.
  `tkx86_iso.asm` has a checksum (`ISO_CSUM`) for exactly that `isolinux.bin`;
  another one needs a new checksum.

## Build

In `src/`, make a folder `build/`, then run these in this order.

1. The programs:

   ```
   nasm -f bin programs/sample_programs/sp1.asm -o build/sp1.bin
   nasm -f bin programs/sample_programs/sp2.asm -o build/sp2.bin
   nasm -f bin programs/sample_programs/sp3.asm -o build/sp3.bin

   nasm -f bin -i programs/external/oxo/ programs/external/oxo/oxo.asm -o build/oxo.bin
   nasm -f bin -i programs/external/pong/ programs/external/pong/pong.asm -o build/pong.bin
   nasm -f bin -i programs/external/dash/ programs/external/dash/dash.asm -o build/dash.bin
   nasm -f bin -i programs/external/kungfu/ programs/external/kungfu/kungfu.asm -o build/kungfu.bin
   nasm -f bin -i programs/external/spacebattle/ programs/external/spacebattle/spacebattle.asm -o build/spacebattle.bin
   nasm -f bin -i programs/external/pv/ programs/external/pv/tkpic.asm -o build/pv.bin

   nasm -f bin programs/internal/clock.asm -o build/clock.bin
   nasm -f bin programs/internal/calc.asm -o build/calc.bin
   nasm -f bin programs/internal/matrix.asm -o build/matrix.bin
   nasm -f bin programs/internal/block.asm -o build/block.bin
   nasm -f bin programs/internal/pacpac.asm -o build/pacpac.bin
   ```

   SPACWR, THE DUNGEON, PINBALL, BALUS and Drawer to USB are already built:
   their `bin/tkx86p.bin` is used as it is. Each README.md tells how to build it.

2. TKx86 itself:

   ```
   nasm -f bin os/tkx86.asm -o build/tkx86.bin
   ```

3. The disk image (TKx86 and the 100 drawers):

   ```
   nasm -f bin -i build/ -i disk/ -i programs/basic/ -i programs/external/ disk/tkx86_disk.asm -o build/tkx86.img
   ```

4. The installer and the .iso:

   ```
   nasm -f bin installer/tkx86_inst.asm -o build/inst.bin
   nasm -f bin -i build/ installer/tkx86_setup.asm -o build/tkx86set.img
   nasm -f bin -i build/ -i installer/ -i syslinux/ installer/tkx86_iso.asm -o build/tkx86_setup.iso
   ```

`build/tkx86_setup.iso` is the installer. In Releases its name is `tkx86-full.iso`.
`build/tkx86.img` alone can also be started in QEMU as a hard disk.

The Picture Viewer needs a 386 or later.
TKx86 itself and the other programs use only 8086 code.

## The next Full

The number of Full is the year and the count in that year: 2027-1, 2027-2, 2028-1.

1. Move the new programs from `additional-programs/` to `src/programs/external/`.
2. Put them into empty drawers in `src/disk/tkx86_disk.asm`.
3. Change the number in `src/disk/tkx86_readme.txt`.
4. Build.

The source of an older version is kept under its tag (such as `v1.0`).

## Installer

- tkx86_setup.iso = isolinux + MEMDISK + TKX86SET.IMG
  (LBA 0 boot, 1-63 installer, 64- tkx86.img).
- Target: the first hard disk that is not the boot drive and not the installer USB
  (a FAT volume with TKX86SET.IMG or LDLINUX.SYS in its top folder).
- Copies 26,112 sectors, then reads both back and compares.
