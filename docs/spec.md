# TKx86 Specification (ver.1)

- CPU: 8086 only, real mode
- BIOS: INT 10h / 13h / 16h / 1Ah (no DOS, no INT 21h)
- VGA: text mode 03h (80 x 25)
- Boot: the boot sector (LBA 0) loads TKx86 to 1000:0100.
  CS = DS = ES = SS = 1000, SP = FFFE, DL = boot drive

## Memory map

640 KB of RAM (00000-9FFFF) = 10 segments of 64 KB.

- System: 00000-0FFFF (64 KB)
- Kernel: 10000-4FFFF (256 KB)
- Data load: 50000-6FFFF (128 KB)
- Reserved: 70000-9FFFF (192 KB)
- VRAM: A0000-BFFFF (128 KB)
- ROM: C0000-FFFFF (256 KB)

## Disk layout

- Boot sector + partition table: LBA 0 (1 sector, 512 B)
- TKx86: LBA 1-511 (511 sectors, 255.5 KB)
- 100 drawers: LBA 512-26,111 (25,600 sectors, 12.5 MB)
- Drawer d (00-99): LBA 512 + d x 256. Data from +0, label at +255.
- Label: name 12 B, kind 1 B (1 P, 2 T, 3 I, 4 B), size 4 B, note 120 B, then 0.

## Program (P / I)

- Loaded to 5000:0000 and run there: assemble with `org 0`.
  CS = DS = ES = SS = 5000, SP = 0000 (the first push goes to 5000:FFFE).
- Size: up to 65,024 bytes.
- P: mode 03h (standard font). I: the TKx86 screen stays.
- I: the Display is rows 1-10, cols 14-39 (26 x 10) of B800.
- Free for a program: 2000-4000, 6000-7000. 8000 holds the BASIC program.
- End with `INT 20h` (CD 20) to go back to TKx86.
  TKx86 puts back the IVT, timer, PIC, keyboard, speaker and screen.
- Do not write to segment 1000 (TKx86).
  If TKx86 is changed, it restarts the PC.

## USB file tkx86p.txt

- Hex digits in pairs. Space, TAB, CR, LF and "," can be put between them.
- Up to 65,024 bytes after loading.
