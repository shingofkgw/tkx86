# TKx86 ver.1

## About TKx86

In 1976, NEC released the TK-80, an 8080 microcomputer board made as a training kit. It let people learn how a microprocessor works and how to operate it.

TKx86 carries this idea forward. As a real-mode x86 OS, it turns a PC into a hands-on microcomputer board, so people can explore how a computer works.

![TKx86 screen 1](images/screen1.png)

- TKx86 has 10 **Cabinets** with 100 drawers in all. The drawers hold **Punch Cards** (programs and texts).
- On the **Table**, you type machine code, and run it with the **CardReader**.
- The **Display** shows guides and messages.
- The **LEDs** show the last key pressed, a memory address and the data at that address.

A small DOS and BASIC are inside.

![TKx86 screen 2](images/screen2.png)

Sample programs (and games) are ready in the Cabinets.

![TKx86 screen 3](images/screen3.png)

A Picture Viewer is in the Cabinets too: it shows a BMP, JPG or GIF (even a moving GIF) from a USB memory with colored characters, and keeps it in a drawer.

## How it was made

The author is not a programmer. All the code was written by Claude (AI).

## Download

The installers are in [Releases](https://github.com/shingofkgw/tkx86/releases).
There are two, and TKx86 itself is the same in both:

- **TKx86 Full** (tkx86-full.iso): with all the programs. Choose this one if you are new to TKx86.
  It has a number such as 2027-1 (the first Full of 2027).
- **TKx86 ver.1** (tkx86.iso): with the first programs only.
  You can add the [additional programs](additional-programs/additional-programs.md) that you like.

If you already use TKx86, you do not need Full: add the programs one by one.
Installing again erases everything in your drawers.

## Documents

- [Manual](docs/manual.md): how to install and use TKx86
- [Additional programs](additional-programs/additional-programs.md): made after ver.1
- [Specification](docs/spec.md): for engineers

> TKx86 erases everything on the PC it is installed on.
> Read the Manual before you install it.

## License

TKx86 and its own programs are free. Anyone can use, change and share them. There is no warranty.

Not included in this: the installers (tkx86.iso, tkx86-full.iso) contain three files of **Syslinux 6.04** (isolinux.bin, ldlinux.c32, memdisk) by H. Peter Anvin et al., under the GNU GPL version 2. They are not in this repository. See [SYSLINUX.txt](SYSLINUX.txt) for where they come from and their source code.

The games in Credits below are not included in it either, as far as they use the original programs.

## Credits

The following sample games are based on programs from Micom BASIC Magazine (Dempa Shimbunsha):

- Space Battle: GIVERS by Bugtarou (March 1989)
- Kungfu: KAKUTOUGI by MORI (July 1985)
- Dash World: PAC-WORLD by Toru Matsushima (March 1986)

If an original author asks, the game will be removed.

The following games introduce classic computer games, as small tributes (the code is new):

- OXO: OXO by A. S. Douglas (1952, EDSAC)
- P●ng: Pong by Allan Alcorn (1972, Atari arcade)

So do these, which are in Full and in the additional programs:

- SPACWR: the space war game by Mike Mayfield (1971)
- THE DUNGEON: pedit5 "The Dungeon" by Rusty Rutherford (1975, PLATO)
- PINBALL: Pinball by AAT - DON Productions (1980, Commodore PET)

The sample pictures for the Picture Viewer are in the public domain:

- Hokusai Wave: The Great Wave off Kanagawa by Katsushika Hokusai (c.1831)
- RunningHorse: The Horse in Motion by Eadweard Muybridge (1878)
