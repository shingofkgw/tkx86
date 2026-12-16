# Drawer to USB ver.1

A P program for TKx86. It writes the Data of one drawer to a USB memory,
so you can take it to Windows or Linux.

- The file is always `tkx86d.txt`, in the top folder of the USB memory.
- If there is an old `tkx86d.txt`, it is written over. If there is none, it is made.
- Only the Data is written, as it is. The Name, the Note and the kind are not written.
- Nothing is written to the TKx86 disk.

> Use a USB memory with no files you need to keep.
> Drawer to USB changes only tkx86d.txt, but a USB memory used for writing is never 100% safe.

## Get it

Download [bin/tkx86p.bin](bin/tkx86p.bin), and load it into an empty drawer
(see "Bring Data in from Windows or Linux" in the [Manual](../../../../docs/manual.md)).

## Use it

You need a USB memory with FAT16 or FAT32 (the same one as for bringing Data in is fine).
Put it into the PC before you turn it on.

1. Run Drawer to USB.
2. Choose a drawer with Data (white), and press [Enter].
   [←] [→] change the Cabinet.
3. The screen shows the drawer, its size, and whether tkx86d.txt is made new or written over.
4. Choose [ Write to USB ]. When it says **Done**, the file is written and checked.

[Esc] goes back one step.

## On Windows or Linux

`tkx86d.txt` holds the Data as it is, so a P or an I looks like broken text in a text editor.
Rename the file for what it is:

- a P: `tkx86p.bin` (it can be loaded into TKx86 again)
- a T: `tkx86t.txt`, or open it as it is

## If something is wrong

- **No USB found**: Is the USB memory FAT16 or FAT32? (exFAT cannot be used.)
  Was it in the PC before you turned it on?
- **Not enough free space on the USB**: nothing was written.
- **The top folder of the USB is full**: delete some files there, or use another USB memory.
- **USB write error / USB check error**: tkx86d.txt may be broken. Write it again.

## For engineers

- 8086 only. Loaded to 5000:0000, ends with INT 20h. The stack is at 6000:FFFE.
- The USB is read and written with BIOS INT 13h (AH=42h/43h, or AH=02h/03h).
- FAT16 / FAT32, 512-byte sectors, with or without an MBR. FAT12 is not used,
  and a FAT32 with fewer than 65,525 clusters is not used either.
- The order of writing: the Data (clusters of the old file first, then free ones),
  the FAT (all copies), the folder entry (size, first cluster, date and time),
  then the free count in FSInfo (FAT32).
  Every sector written is read back and compared.
- Every write must fall inside the FAT volume, and never on the TKx86 disk.
- If the power goes off while writing, other files are safe. At worst a few clusters are lost.

Build:

```
nasm -f bin -i src/ src/dtu.asm -o bin/tkx86p.bin
```

- `src/dtu.asm`: the screens
- `src/usbfat.inc`: the USB (FAT16 / FAT32)
- `src/hdd.inc`: the TKx86 disk (the same as in the Picture Viewer)

All the code was written by Claude (AI). Free to use, change and share. There is no warranty.
