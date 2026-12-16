# TKx86 additional programs

Programs made after TKx86 ver.1.

- **TKx86 Full** has them in its Cabinets from the start (games: Cabinet 1, tools: Cabinet 4).
- If you use **TKx86 ver.1**, add the ones you like from here.

All the programs below are in Full 2027-1.
(The programs that came with ver.1 are in `src/programs/`.)

Each program has its own folder in `additional-programs/`: README.md (how to use it),
`bin/tkx86p.bin` (the program) and `src/` (the source code).
To add one, put its `tkx86p.bin` on a USB memory and load it into an empty drawer.
See "Bring Data in from Windows or Linux" in the [Manual](../docs/manual.md).

```
Drawer to USB   additional-programs/drawer-to-usb/
              Writes the Data of a drawer to tkx86d.txt on a USB memory,
              to take it to Windows or Linux.
              (writes to the USB: use one with no files you need to keep)

BALUS           additional-programs/balus/
              A full-scale version of the Hx Mode: look at the code of
              any program, even TKx86 itself, and change it.
              (writes to the TKx86 disk only when you save)

SPACWR          additional-programs/spacwr/
              A space war game of 1971, played by typing numbers.
              The screen is a teletype: lines are printed one by one.

THE DUNGEON     additional-programs/the-dungeon/
              A dungeon game in the spirit of pedit5 (1975), one of the
              first computer RPGs. Draw your map on the graph paper.

PINBALL         additional-programs/pinball/
              A pinball table made only of green characters, inspired by
              a game for the Commodore PET (1980).
```
