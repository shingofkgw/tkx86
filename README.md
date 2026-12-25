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

Download the installer: [tkx86-full.iso](https://github.com/shingofkgw/tkx86/releases/latest/download/tkx86-full.iso)

It has TKx86 and all the programs. (Older versions are in [Releases](https://github.com/shingofkgw/tkx86/releases).)

If you already use TKx86, you do not need to install it again:
installing erases everything in your drawers. Add the [programs](src/programs/README.md) that you like, one by one.

## Documents

- [Manual](docs/manual.md): how to install and use TKx86
- [Programs](src/programs/README.md): what is in the Cabinets
- [Additional programs](additional-programs/additional-programs.md): new programs that are not in the .iso yet
- [Specification](docs/spec.md): for engineers

> TKx86 erases everything on the PC it is installed on.
> Read the Manual before you install it.

## License

TKx86 and its own programs are free. Anyone can use, change and share them. There is no warranty.

Not included in this: the installer (tkx86-full.iso, and the older tkx86.iso) contains three files of **Syslinux 6.04** (isolinux.bin, ldlinux.c32, memdisk) by H. Peter Anvin et al., under the GNU GPL version 2. They are not in this repository. See [SYSLINUX.txt](SYSLINUX.txt) for where they come from and their source code.

The games in Credits below are not included in it either, as far as they use the original programs.

The dictionary of Wa-pro (in [additional programs](additional-programs/additional-programs.md)) is made from SKK-JISYO.S, and is under the GNU GPL version 2 or later. See [its README](additional-programs/wapro/README.md).

The city maps of TK-Map (in [additional programs](additional-programs/additional-programs.md)) are made from OpenStreetMap, and are under the Open Database License (ODbL) 1.0. See [its README](additional-programs/tk-map/README.md).

## Credits

The following sample games are based on programs from Micom BASIC Magazine (Dempa Shimbunsha):

- Space Battle: GIVERS by Bugtarou (March 1989)
- Kungfu: KAKUTOUGI by MORI (July 1985)
- Dash World: PAC-WORLD by Tetsu Matsushima (March 1986)

If an original author asks, the game will be removed.

The following games introduce classic computer games, as small tributes (the code is new):

- OXO: OXO by A. S. Douglas (1952, EDSAC)
- P●ng: Pong by Allan Alcorn (1972, Atari arcade)
- SPACWR: the space war game by Mike Mayfield (1971)
- THE DUNGEON: pedit5 "The Dungeon" by Rusty Rutherford (1975, PLATO)
- PINBALL: Pinball by AAT - DON Productions (1980, Commodore PET)
- TRAC 10: Gran Trak 10 by Atari (1974, arcade); the dots of the track are copied from its screen

The sample pictures for the Picture Viewer are in the public domain:

- Hokusai Wave: The Great Wave off Kanagawa by Katsushika Hokusai (c.1831)
- RunningHorse: The Horse in Motion by Eadweard Muybridge (1878)

Wa-pro uses:

- the Misaki font by Num Kadoma (littlelimit.net): free to use, copy and share
- the SKK dictionary SKK-JISYO.S by Masahiko Sato and others (SKK Development Team): GNU GPL version 2 or later

The sample data of StatSheet (in [additional programs](additional-programs/additional-programs.md)):

- Anscombe: Anscombe's quartet by F. J. Anscombe (1973)
- Sleep Drugs: the sleep data of A. R. Cushny and A. R. Peebles (1905), used by "Student" (W. S. Gosset) in 1908
- Titanic: made in the same proportions as the 2,201 people on board the Titanic (British inquiry, 1912)

TK-Map uses:

- the world: Natural Earth (naturalearthdata.com), public domain
- the city maps: map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0
- the list of cities in the [City Map Data Maker](https://shingofkgw.github.io/tkx86/webtools/map-data-maker.html): Natural Earth, and GeoNames (geonames.org), CC BY 4.0

The sample song of TK-MIDI (in [additional programs](additional-programs/additional-programs.md)):

- Canon in D by Johann Pachelbel (1653-1706), public domain. Arranged by Claude (AI)
