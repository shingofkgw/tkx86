# SPACWR for TKx86 ver.1

A P program for TKx86. A space war game of 1971, played by typing numbers.

In the early 1970s, people played games on a teletype:
the computer printed each answer on paper, line by line.
SPACWR for TKx86 brings back that feel. The screen is the paper,
and the lines are printed one by one and roll up from the bottom.

There are no pictures that move. You read the numbers, imagine the galaxy,
and decide your next command. That is the whole game.

## Get it

Download [bin/tkx86p.bin](bin/tkx86p.bin), and load it into an empty drawer
(see "Bring Data in from Windows or Linux" in the [Manual](../../../../docs/manual.md)).

## Play it

1. Run SPACWR.
2. To "DO YOU WANT INSTRUCTIONS", answer Y to read the rules (3 pages), or N to skip them.
3. Type a number at "COMMAND?" and press [Enter].
   If you type anything else (HELP, ?, or just [Enter]), the list of commands is printed.

You must destroy all the GREYs in the galaxy before the stardates run out.

- Any key while the paper is printing: print fast, up to the next question.
- [Esc]: leave SPACWR at any time.

## Where it comes from

The rules follow SPACWR in *101 BASIC Computer Games* (DEC, 1973),
based on the space war game by Mike Mayfield (1971).
The code was written from scratch for TKx86. No BASIC code was copied.
The enemies are named GREYs in this version.

Some bugs of the original were fixed:
the energy used by the warp engines, leaving the galaxy,
an endless loop when the ship is dead in space,
and the count of GREYs when a starbase is added.

Fixed on 2026-12-24: a torpedo fired in the direction given by the computer
(command 7, option 2) sometimes missed by one sector. Now it always goes to the GREY,
unless something is in the way.

## For engineers

- 8086 only. Loaded to 5000:0000 (CS=DS=ES=SS=5000, SP=0000), ends with INT 20h.
- Text mode 80x25 (mode 03h), written straight to B800. Only the bottom line is printed;
  a new line scrolls the screen up.
- DAC 0 and 1 are changed to the paper and ink colours, and put back when it ends.
- The speed of printing is measured with the BIOS timer at the start,
  so it is about the same on a slow PC and a fast one.

Build:

```
nasm -f bin src/spacwr.asm -o bin/tkx86p.bin
```

All the code was written by Claude (AI). Free to use, change and share. There is no warranty.
