# BALUS ver.1

BALUS is a full-scale version of the Hx Mode of TKx86.
With it, you can look at the code of any program, even TKx86 itself,
and change it as you like.
It is a program in the spirit of a Training Kit (the TK in TKx86):
it lets you see, up close and raw, how a PC and its programs really work.

Its work is modeled on DEBUG of MS-DOS, but you do not type commands.
The keys you can use are always on the screen, as a guide
for those who are new to machine code.

You may break a program, or even TKx86 itself, along the way.
But you will enjoy how a real computer answers back.

## Saving

Nothing is written to the disk until you press [F9] and answer Y.
A program is saved to a drawer. TKx86 itself is saved over TKx86 on the disk,
and the PC will start with your changes from the next time.

## If something goes wrong

If a program does not stop, or TKx86 stops working, turn the PC off and on.
If TKx86 on the disk is broken, install it again from the .iso.

[F8] undoes only the last change.
To undo everything, leave BALUS without saving, and open the program again.

## For engineers

- 8086 only. TKx86 loads BALUS to 5000:0000; BALUS moves itself to 2000:0000,
  and the program to debug is loaded at 5000.
- While the program runs, the interrupt table is the program's own.
  INT 1 / 3 / 9 / 10h / 1Bh / 20h point at BALUS. Its INT 9 only watches for [F7].
- [F4] runs one instruction with TF. An INT is run through in one go.
- The disassembler and the assembler know the 8086 only (other codes show as DB xx).

Build:

```
nasm -f bin -i src/ src/balus.asm -o bin/tkx86p.bin
```

All the code was written by Claude (AI). Free to use, change and share. There is no warranty.
