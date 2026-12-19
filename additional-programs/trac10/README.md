# TRAC 10 ver.1

A P program for TKx86. Drive a car around a track of dots.

In 1974, Atari put a new kind of machine in the arcades: *Gran Trak 10*,
one of the first driving video games. The player sat at a real steering wheel,
with a gas pedal, a brake pedal and a gear stick (1, 2, 3 and reverse).
On a black-and-white screen, a tiny car seen from above went around
a single track whose walls were rows of white dots.
If you hit them, the car spun round and stopped.
It was also one of the first arcade games to keep its pictures in ROM.

TRAC 10 brings back that feel, on a text screen.
There is no score and no time limit: just the driving.
In 1st gear you can go all the way round slowly.
2nd and 3rd are for when you get the hang of it.

## Get it

Download [bin/tkx86p.bin](bin/tkx86p.bin), and load it into an empty drawer
(see "Bring Data in from Windows or Linux" in the [Manual](../../docs/manual.md)).

## Drive it

| Key | |
|---|---|
| Space | gas |
| Left Shift | brake |
| Left / Right arrow | steer |
| Up / Down arrow | gear up / down (R, 1, 2, 3) |
| Esc | quit |

The black hole in the car is its front. In reverse, the screen says REVERSE.
Brake while you steer in 3rd gear, and the car skids.

## Where it comes from

A tribute to *Gran Trak 10* (Atari, 1974, arcade).
The dots of the track are copied from the screen of the original.
The code is original to this version. Not affiliated with Atari.

## For engineers

- 8086 only. Loaded to 5000:0000 (CS=DS=ES=SS=5000, SP=0000), ends with INT 20h.
- Text mode 80x25 (mode 03h) with the character height set to 13 dots,
  which gives 80x30 rows: one dot of the track per row, as in the original.
- The car is drawn by rewriting the shapes of the 6 characters under it on every frame,
  so it moves one dot at a time. The characters are in C0h-DFh,
  where the 9th dot joins the next character.
- One frame per vertical retrace. INT 9 (keyboard) is used directly, and put back when it ends.
- The feel of the car (speed of each gear, steering, brake) is set at the top of the source.

Build (in this folder):

```
nasm -f bin -i src/ src/trac10.asm -o bin/tkx86p.bin
```

All the code was written by Claude (AI). Free to use, change and share. There is no warranty.
